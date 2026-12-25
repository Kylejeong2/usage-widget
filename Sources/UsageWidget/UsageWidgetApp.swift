import SwiftUI

@main
struct UsageWidgetApp: App {
    @StateObject private var store = UsageStore.shared

    init() {
        if let index = CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.indices.contains(index + 1) {
            let directory = URL(fileURLWithPath: CommandLine.arguments[index + 1])
            Task { @MainActor in await Snapshot.render(to: directory) }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            UsagePanel(store: store)
        } label: {
            Image(systemName: "gauge.with.needle")
        }
        .menuBarExtraStyle(.window)
    }
}
