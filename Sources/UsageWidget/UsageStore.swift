import Foundation

@MainActor
final class UsageStore: ObservableObject {
    static let shared = UsageStore()

    @Published private(set) var states: [Provider: ProviderState] = Dictionary(uniqueKeysWithValues: Provider.allCases.map { ($0, .loading) })
    @Published private(set) var updatedAt: [Provider: Date] = [:]
    @Published private(set) var refreshErrors: [Provider: String] = [:]
    @Published private(set) var refreshing: Set<Provider> = []

    private var timer: Timer?

    var isRefreshingAny: Bool { !refreshing.isEmpty }

    private init() {
        GrokClient.shared.onSignInClosed = { [weak self] in self?.refresh(.grok) }
        refreshAll()
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshAll() }
        }
    }

    func refreshStale() {
        for provider in Provider.allCases {
            guard let updated = updatedAt[provider], Date().timeIntervalSince(updated) > 60 else { continue }
            refresh(provider)
        }
    }

    func refreshAll() {
        Provider.allCases.forEach(refresh)
    }

    func refresh(_ provider: Provider) {
        guard refreshing.insert(provider).inserted else { return }
        Task {
            await load(provider)
            refreshing.remove(provider)
        }
    }

    func waitUntilIdle() async {
        while isRefreshingAny { try? await Task.sleep(for: .milliseconds(200)) }
    }

    private func load(_ provider: Provider) async {
        do {
            let (note, windows) = switch provider {
            case .claude: try await ClaudeClient.fetch()
            case .codex: try await CodexClient.fetch()
            case .grok: try await GrokClient.shared.fetch()
            }
            states[provider] = .loaded(note: note, windows: windows)
            updatedAt[provider] = Date()
            refreshErrors[provider] = nil
        } catch {
            let usageError = error as? UsageError
            let message = usageError?.message ?? error.localizedDescription
            if case .loaded = states[provider], usageError?.signIn != true {
                refreshErrors[provider] = message
            } else {
                states[provider] = usageError?.signIn == true ? .needsSignIn(message) : .failed(message)
                refreshErrors[provider] = nil
            }
        }
    }

}
