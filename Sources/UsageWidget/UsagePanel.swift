import AppKit
import SwiftUI

struct UsagePanel: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 0) {
                ForEach(store.enabledProviders) { provider in
                    ProviderSection(provider: provider, store: store, now: context.date)
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                        .padding(.bottom, 12)
                    Separator()
                }
                VStack(spacing: 0) {
                    Menu(store.enabledProviders.isEmpty ? "Choose Providers" : "Providers") {
                        ForEach(Provider.allCases) { provider in
                            Toggle(provider.displayName, isOn: Binding(
                                get: { store.enabledProviders.contains(provider) },
                                set: { store.setEnabled($0, for: provider) }
                            ))
                        }
                    }
                    .padding(6)
                    MenuRow(title: "Refresh All", shortcut: "⌘R", isEnabled: !store.enabledProviders.isEmpty && !store.isRefreshingAny) { store.refreshAll() }
                        .keyboardShortcut("r")
                    MenuRow(title: "Quit Usage", shortcut: "⌘Q") { NSApp.terminate(nil) }
                        .keyboardShortcut("q")
                }
                .padding(5)
            }
        }
        .frame(width: 272)
        .onAppear { store.refreshStale() }
    }
}

struct Separator: View {
    var body: some View {
        Rectangle()
            .fill(.separator)
            .frame(height: 1)
            .padding(.horizontal, 14)
    }
}

struct ProviderSection: View {
    let provider: Provider
    @ObservedObject var store: UsageStore
    let now: Date

    private var state: ProviderState { store.states[provider] ?? .loading }
    private var isRefreshing: Bool { store.refreshing.contains(provider) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            content
            if let error = store.refreshErrors[provider] {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .symbolRenderingMode(.multicolor)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 4) {
            Text(provider.displayName)
                .font(.system(size: 13, weight: .semibold))
            if case let .loaded(note?, _) = state {
                Text(note)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 2)
            }
            if let stale = staleText {
                Text(stale)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 2)
            }
            Spacer(minLength: 6)
            HoverIconButton(systemName: "arrow.clockwise", help: refreshHelp, isBusy: isRefreshing) {
                store.refresh(provider)
            }
            HoverIconButton(systemName: "arrow.up.forward.app", help: "Open \(provider.displayName) usage page") {
                NSWorkspace.shared.open(provider.dashboardURL)
            }
        }
        .frame(height: 22)
    }

    private var staleText: String? {
        guard let updated = store.updatedAt[provider] else { return nil }
        let minutes = Int(now.timeIntervalSince(updated) / 60)
        return minutes >= 10 ? "· \(minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h") ago" : nil
    }

    private var refreshHelp: String {
        guard let updated = store.updatedAt[provider] else { return "Refresh" }
        let minutes = Int(now.timeIntervalSince(updated) / 60)
        return minutes < 1 ? "Updated just now. Click to refresh." : "Updated \(minutes)m ago. Click to refresh."
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Loading").font(.system(size: 12)).foregroundStyle(.secondary)
            }
        case let .loaded(_, windows) where windows.isEmpty:
            Text("No active limits").font(.system(size: 12)).foregroundStyle(.secondary)
        case let .loaded(_, windows):
            VStack(alignment: .leading, spacing: 11) {
                ForEach(windows) { WindowRow(window: $0, now: now) }
            }
            .opacity(isRefreshing ? 0.55 : 1)
            .animation(.easeOut(duration: 0.15), value: isRefreshing)
        case let .needsSignIn(message):
            notice(message) {
                if provider == .grok {
                    Button("Sign In…") { GrokClient.shared.showSignIn() }
                }
            }
        case let .failed(text):
            notice(text) {
                Button("Try Again") { store.refresh(provider) }.disabled(isRefreshing)
            }
        }
    }

    private func notice(_ text: String, @ViewBuilder action: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            action().controlSize(.small)
        }
    }
}

struct HoverIconButton: View {
    let systemName: String
    let help: String
    var isBusy = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ZStack {
                if isBusy {
                    ProgressView().controlSize(.mini).scaleEffect(0.8)
                } else {
                    Image(systemName: systemName).font(.system(size: 11, weight: .medium))
                }
            }
            .frame(width: 22, height: 22)
            .background(RoundedRectangle(cornerRadius: 5).fill(isHovered && !isBusy ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(isHovered ? .primary : .secondary)
        .disabled(isBusy)
        .onHover { isHovered = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

struct MenuRow: View {
    let title: String
    let shortcut: String
    var isEnabled = true
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Text(shortcut).foregroundStyle(.secondary)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 5).fill(isHovered && isEnabled ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .onHover { isHovered = $0 }
    }
}

struct WindowRow: View {
    let window: UsageWindow
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(window.label)
                    .font(.system(size: 12))
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text(valueText)
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(level ?? .primary)
            }
            CapacityBar(fraction: window.leftPercent / 100, tint: level ?? .accentColor)
                .padding(.vertical, 2)
            if let caption {
                Text(caption)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var valueText: String {
        window.leftPercent < 0.5 ? "Used up" : window.detail ?? "\(Int(window.leftPercent.rounded()))% left"
    }

    private var level: Color? {
        switch window.leftPercent {
        case ..<10: .red
        case ..<30: .orange
        default: nil
        }
    }

    private var caption: String? {
        window.resetsAt.map(resetText)
    }

    private func resetText(_ date: Date) -> String {
        let seconds = date.timeIntervalSince(now)
        guard seconds > 0 else { return "Resetting now" }
        if seconds >= 86_400 * 2 {
            return "Resets \(date.formatted(.dateTime.weekday(.wide))) \(date.formatted(date: .omitted, time: .shortened))"
        }
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = seconds >= 3600 ? [.day, .hour, .minute] : [.minute]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        return "Resets in \(formatter.string(from: max(seconds, 60)) ?? "")"
    }
}

struct CapacityBar: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2).fill(.quaternary)
                RoundedRectangle(cornerRadius: 2)
                    .fill(tint)
                    .frame(width: proxy.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}
