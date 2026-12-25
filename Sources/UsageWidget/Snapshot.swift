import AppKit
import SwiftUI

@MainActor
enum Snapshot {
    static func render(to directory: URL) async {
        try? await Task.sleep(for: .milliseconds(300))
        await UsageStore.shared.waitUntilIdle()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let host = NSHostingView(rootView: UsagePanel(store: .shared).background(Color(nsColor: .windowBackgroundColor)))
            let size = host.fittingSize
            host.frame = NSRect(origin: .zero, size: size)
            let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearance)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            try? await Task.sleep(for: .milliseconds(300))
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: directory.appending(path: "panel-\(name).png"))
        }
        NSApp.terminate(nil)
    }
}
