import Foundation

enum ClaudeClient {
    static func fetch() async throws -> (String?, [UsageWindow]) {
        let token = try readToken()
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 {
            throw UsageError(message: "Token expired. Run claude once to refresh it.", signIn: true)
        }
        guard status == 200, let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw UsageError(message: "Claude returned HTTP \(status)")
        }
        return (nil, parse(json))
    }

    static func parse(_ json: [String: Any]) -> [UsageWindow] {
        if let limits = json["limits"] as? [[String: Any]], !limits.isEmpty {
            return limits.compactMap { limit in
                guard let percent = (limit["percent_precise"] ?? limit["percent"]) as? Double else { return nil }
                return UsageWindow(label: label(for: limit), usedPercent: percent, resetsAt: parseISODate(limit["resets_at"]))
            }
        }
        let known: [(String, String)] = [
            ("five_hour", "Session"),
            ("seven_day", "Weekly"),
            ("seven_day_opus", "Weekly · Opus"),
            ("seven_day_sonnet", "Weekly · Sonnet"),
        ]
        return known.compactMap { key, label in
            guard let window = json[key] as? [String: Any],
                  let percent = (window["utilization_precise"] ?? window["utilization"]) as? Double else { return nil }
            return UsageWindow(label: label, usedPercent: percent, resetsAt: parseISODate(window["resets_at"]))
        }
    }

    private static func label(for limit: [String: Any]) -> String {
        let kind = limit["kind"] as? String ?? ""
        let scope = limit["scope"] as? [String: Any]
        let model = (scope?["model"] as? [String: Any])?["display_name"] as? String
        switch kind {
        case "session": return "Session"
        case "weekly_all": return "Weekly"
        case "weekly_scoped": return "Weekly · \(model ?? "scoped")"
        default: return kind.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    private static func readToken() throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["find-generic-password", "-s", "Claude Code-credentials", "-w"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = json["claudeAiOauth"] as? [String: Any],
              let access = oauth["accessToken"] as? String else {
            throw UsageError(message: "No Claude Code login found. Run claude and sign in.", signIn: true)
        }
        if let expires = oauth["expiresAt"] as? Double, Date(timeIntervalSince1970: expires / 1000) < Date() {
            throw UsageError(message: "Token expired. Run claude once to refresh it.", signIn: true)
        }
        return access
    }
}
