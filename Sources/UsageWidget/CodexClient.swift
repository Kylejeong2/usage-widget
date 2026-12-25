import Foundation

enum CodexClient {
    static func fetch() async throws -> (String?, [UsageWindow]) {
        let authURL = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".codex/auth.json")
        guard let data = try? Data(contentsOf: authURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tokens = json["tokens"] as? [String: Any],
              let access = tokens["access_token"] as? String else {
            throw UsageError(message: "No Codex login found. Run codex login.", signIn: true)
        }
        var request = URLRequest(url: URL(string: "https://chatgpt.com/backend-api/wham/usage")!)
        request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        if let account = tokens["account_id"] as? String {
            request.setValue(account, forHTTPHeaderField: "ChatGPT-Account-Id")
        }
        request.setValue("codex-cli", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15
        let (body, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 {
            throw UsageError(message: "Token expired. Run codex once to refresh it.", signIn: true)
        }
        guard status == 200, let usage = try JSONSerialization.jsonObject(with: body) as? [String: Any] else {
            throw UsageError(message: "ChatGPT returned HTTP \(status)")
        }
        return (nil, parse(usage))
    }

    static func parse(_ usage: [String: Any]) -> [UsageWindow] {
        var windows: [UsageWindow] = []
        func add(_ limit: [String: Any]?, prefix: String?) {
            for key in ["primary_window", "secondary_window"] {
                guard let window = limit?[key] as? [String: Any],
                      let used = window["used_percent"] as? Double else { continue }
                let base = windowLabel(seconds: window["limit_window_seconds"] as? Double ?? 0)
                let reset = (window["reset_at"] as? Double).map { Date(timeIntervalSince1970: $0) }
                windows.append(UsageWindow(label: prefix.map { "\($0), \(base.lowercased())" } ?? base, usedPercent: used, resetsAt: reset))
            }
        }
        add(usage["rate_limit"] as? [String: Any], prefix: nil)
        add(usage["code_review_rate_limit"] as? [String: Any], prefix: "Code review")
        if let extra = usage["additional_rate_limits"] as? [[String: Any]] {
            for item in extra {
                add(item["rate_limit"] as? [String: Any], prefix: item["limit_name"] as? String ?? item["metered_feature"] as? String)
            }
        }
        return windows
    }
}
