import Foundation

struct UsageWindow: Identifiable, Hashable {
    let id = UUID()
    let label: String
    let usedPercent: Double
    let resetsAt: Date?
    var detail: String? = nil

    var leftPercent: Double { max(0, 100 - usedPercent) }
}

enum ProviderState {
    case loading
    case loaded(note: String?, windows: [UsageWindow])
    case needsSignIn(String)
    case failed(String)
}

enum Provider: String, CaseIterable, Identifiable {
    case claude, codex, grok
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .claude: "Claude"
        case .codex: "ChatGPT Codex"
        case .grok: "Grok"
        }
    }

    var dashboardURL: URL {
        switch self {
        case .claude: URL(string: "https://claude.ai/settings/usage")!
        case .codex: URL(string: "https://chatgpt.com/codex/settings/usage")!
        case .grok: URL(string: "https://grok.com/dashboard")!
        }
    }
}

struct UsageError: LocalizedError {
    let message: String
    var signIn = false
    var errorDescription: String? { message }
}

func windowLabel(seconds: Double) -> String {
    switch seconds {
    case ..<1: "Window"
    case 18_000: "5-hour"
    case 86_400: "Daily"
    case 604_800: "Weekly"
    default:
        seconds < 86_400 ? "\(Int((seconds / 3600).rounded()))-hour" : "\(Int((seconds / 86_400).rounded()))-day"
    }
}

func parseISODate(_ value: Any?) -> Date? {
    guard let string = value as? String else { return nil }
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return fractional.date(from: string) ?? ISO8601DateFormatter().date(from: string)
}
