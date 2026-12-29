import AppKit
import WebKit

@MainActor
final class GrokClient: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    static let shared = GrokClient()
    static let safariUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
    static let dashboard = Provider.grok.dashboardURL
    private static let planUsagePath = "/get-sand-usage-status"

    private var navigationContinuation: CheckedContinuation<Void, Never>?
    private var captures: [(url: String, body: String)] = []
    private var signInWindow: NSWindow?
    var onSignInClosed: (() -> Void)?

    private static let interceptor = """
    (() => {
      if (location.origin !== 'https://grok.com') return;
      const isUsage = url => {
        const target = new URL(url, location.href);
        return target.origin === location.origin &&
          (target.pathname.endsWith('\(planUsagePath)') || target.pathname === '/rest/rate-limits');
      };
      const send = (url, body) => { try { window.webkit.messageHandlers.capture.postMessage({ url: String(url), body: String(body).slice(0, 200000) }); } catch (_) {} };
      const originalFetch = window.fetch;
      window.fetch = async function (...args) {
        const response = await originalFetch.apply(this, args);
        try {
          const url = (args[0] && args[0].url) || args[0];
          if (response.ok && isUsage(url)) response.clone().text().then((text) => send(url, text));
        } catch (_) {}
        return response;
      };
      const open = XMLHttpRequest.prototype.open;
      XMLHttpRequest.prototype.open = function (method, url, ...rest) { this.__usageURL = url; return open.call(this, method, url, ...rest); };
      const sendXHR = XMLHttpRequest.prototype.send;
      XMLHttpRequest.prototype.send = function (...args) {
        this.addEventListener('load', () => { if (this.status >= 200 && this.status < 300 && isUsage(this.__usageURL)) send(this.__usageURL, this.responseText); });
        return sendXHR.apply(this, args);
      };
    })();
    """

    private static let directProbe = """
    if (location.origin !== 'https://grok.com') return '{}';
    const results = [];
    for (const modelName of ['grok-4', 'grok-3']) {
      for (const requestKind of ['DEFAULT', 'REASONING', 'DEEPSEARCH']) {
        try {
          const response = await fetch('/rest/rate-limits', {
            method: 'POST',
            headers: { 'content-type': 'application/json' },
            body: JSON.stringify({ requestKind, modelName }),
            credentials: 'include'
          });
          if (response.ok) results.push({ modelName, requestKind, body: await response.text() });
        } catch (_) {}
      }
      if (results.length) break;
    }
    return JSON.stringify({ results, needsSignIn: /sign in to continue/i.test(document.body?.innerText ?? '') });
    """

    func fetch() async throws -> (String?, [UsageWindow]) {
        captures = []
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.userContentController.addUserScript(WKUserScript(source: Self.interceptor, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        configuration.userContentController.add(self, name: "capture")
        let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 1280, height: 900), configuration: configuration)
        view.customUserAgent = Self.safariUserAgent
        view.navigationDelegate = self
        defer {
            view.configuration.userContentController.removeAllScriptMessageHandlers()
            view.navigationDelegate = nil
            captures.removeAll()
        }

        await withCheckedContinuation { continuation in
            navigationContinuation = continuation
            view.load(URLRequest(url: Self.dashboard))
            Task { @MainActor [weak view] in
                try? await Task.sleep(for: .seconds(25))
                guard let view, view.navigationDelegate === self else { return }
                self.finishNavigation()
            }
        }

        if isSignInPage(view.url) {
            throw UsageError(message: "Sign in to grok.com to see usage.", signIn: true)
        }
        let planUsage = await waitForPlanUsage(in: view)
        if let planUsage, let window = GrokParser.planWindow(in: planUsage) {
            return (nil, [window])
        }

        let probe = (try? await view.callAsyncJavaScript(Self.directProbe, contentWorld: .page)) as? String ?? "{}"
        let probeJSON = (try? JSONSerialization.jsonObject(with: Data(probe.utf8))) as? [String: Any] ?? [:]

        if isSignInPage(view.url) || probeJSON["needsSignIn"] as? Bool == true {
            throw UsageError(message: "Sign in to grok.com to see usage.", signIn: true)
        }

        guard planUsage != nil else {
            throw UsageError(message: "Couldn't read plan usage from the Grok dashboard.")
        }

        var windows: [UsageWindow] = []
        var subtitle: String?
        for result in probeJSON["results"] as? [[String: Any]] ?? [] {
            guard let body = result["body"] as? String,
                  let json = try? JSONSerialization.jsonObject(with: Data(body.utf8)) else { continue }
            if subtitle == nil, let seconds = (json as? [String: Any])?["windowSizeSeconds"] as? Double {
                subtitle = "\(windowLabel(seconds: seconds)) window"
            }
            windows += GrokParser.windows(in: json, prefix: GrokParser.modeName(result["requestKind"] as? String))
        }
        for capture in captures where windows.isEmpty {
            guard let json = try? JSONSerialization.jsonObject(with: Data(capture.body.utf8)) else { continue }
            windows += GrokParser.windows(in: json, prefix: nil)
        }
        windows = GrokParser.deduplicated(windows)
        guard !windows.isEmpty else {
            throw UsageError(message: "Signed in, but no usage numbers found on the dashboard.")
        }
        return (subtitle, windows)
    }

    func showSignIn() {
        if let window = signInWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 520, height: 720), configuration: configuration)
        view.customUserAgent = Self.safariUserAgent
        view.load(URLRequest(url: Self.dashboard))
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "Sign in to Grok"
        window.contentView = view
        window.isReleasedWhenClosed = false
        window.center()
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.signInWindow = nil
                self?.onSignInClosed?()
            }
        }
        signInWindow = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func waitForPlanUsage(in view: WKWebView) async -> [String: Any]? {
        for _ in 0..<60 {
            if let capture = captures.last(where: { $0.url.contains(Self.planUsagePath) }),
               let json = try? JSONSerialization.jsonObject(with: Data(capture.body.utf8)) as? [String: Any] {
                return json
            }
            if isSignInPage(view.url) { return nil }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return nil
    }

    private func isSignInPage(_ url: URL?) -> Bool {
        guard let url else { return true }
        let host = url.host() ?? ""
        return host.contains("accounts.x.ai") || url.path().contains("sign-in") || url.path().contains("login")
    }

    private func finishNavigation() {
        navigationContinuation?.resume()
        navigationContinuation = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finishNavigation() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finishNavigation() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finishNavigation() }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.securityOrigin.host == Self.dashboard.host(),
              let payload = message.body as? [String: Any],
              let url = payload["url"] as? String,
              let body = payload["body"] as? String else { return }
        captures.append((url, body))
    }
}

enum GrokParser {
    static func planWindow(in json: [String: Any]) -> UsageWindow? {
        guard json["hasNonZeroIncludedLimit"] as? Bool == true,
              let reset = parseISODate(json["nextResetTimestampUtc"]) else { return nil }
        let label = parseISODate(json["currentPeriodStart"]).map { windowLabel(seconds: reset.timeIntervalSince($0).rounded()) } ?? "Included usage"
        return UsageWindow(label: label, usedPercent: number(json["usagePercent"]) ?? 0, resetsAt: reset)
    }

    static func windows(in json: Any, prefix: String?, path: String = "") -> [UsageWindow] {
        if let array = json as? [Any] {
            return array.flatMap { windows(in: $0, prefix: prefix, path: path) }
        }
        guard let object = json as? [String: Any] else { return [] }
        var found: [UsageWindow] = []
        let windowSeconds = number(object["windowSizeSeconds"] ?? object["window_size_seconds"] ?? object["windowSeconds"])
        let reset = resetDate(object)
        let base = windowSeconds.map { windowLabel(seconds: $0) } ?? (path.isEmpty ? "Usage" : path)
        let pairs: [(String, String, String?)] = [
            ("remainingQueries", "totalQueries", nil),
            ("remainingTokens", "totalTokens", "tokens"),
            ("remaining", "limit", nil),
            ("remaining", "total", nil),
        ]
        for (remainingKey, totalKey, suffix) in pairs {
            guard let remaining = number(object[remainingKey]), let total = number(object[totalKey]), total > 0 else { continue }
            let label = [prefix ?? base, suffix].compactMap { $0 }.joined(separator: ", ")
            found.append(UsageWindow(label: label, usedPercent: (total - remaining) / total * 100, resetsAt: reset,
                                     detail: "\(format(remaining)) of \(format(total)) left"))
            break
        }
        if found.isEmpty, let used = number(object["used"] ?? object["usage"]), let limit = number(object["limit"] ?? object["total"]), limit > 0 {
            found.append(UsageWindow(label: [prefix, base].compactMap { $0 }.joined(separator: ", "), usedPercent: used / limit * 100, resetsAt: reset,
                                     detail: "\(format(used)) of \(format(limit)) used"))
        }
        if found.isEmpty, let percent = number(object["usedPercent"] ?? object["used_percent"] ?? object["utilization"]) {
            found.append(UsageWindow(label: [prefix, base].compactMap { $0 }.joined(separator: ", "), usedPercent: percent, resetsAt: reset))
        }
        for (key, value) in object where value is [String: Any] || value is [Any] {
            found += windows(in: value, prefix: prefix, path: key.prefix(1).uppercased() + key.dropFirst())
        }
        return found
    }

    static func modeName(_ requestKind: String?) -> String? {
        switch requestKind {
        case "DEFAULT": "Standard"
        case "REASONING": "Reasoning"
        case "DEEPSEARCH": "DeepSearch"
        case nil: nil
        default: requestKind!.capitalized
        }
    }

    static func deduplicated(_ windows: [UsageWindow]) -> [UsageWindow] {
        var seen = Set<String>()
        return windows.filter { seen.insert("\($0.label)|\(Int($0.usedPercent))").inserted }
    }

    private static func resetDate(_ object: [String: Any]) -> Date? {
        for key in ["resetsAt", "resetAt", "reset_at", "resets_at"] {
            if let date = parseISODate(object[key]) { return date }
            if let seconds = number(object[key]) { return Date(timeIntervalSince1970: seconds > 10_000_000_000 ? seconds / 1000 : seconds) }
        }
        if let after = number(object["waitTimeSeconds"] ?? object["resetAfterSeconds"]) { return Date().addingTimeInterval(after) }
        return nil
    }

    private static func number(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? Int { return Double(value) }
        if let value = value as? String { return Double(value) }
        return nil
    }

    private static func format(_ value: Double) -> String {
        value.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)))
    }
}
