import AppKit
import RoshiKit
import SwiftUI

struct PaletteCommand: Identifiable {
    var id: String
    var label: String
    var group: String
    var keywords: [String]
    var shortcut: String?
    var disabledReason: String?
    var action: () -> Void
}

struct CommandPaletteView: View {
    @Bindable var model: AppModel
    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            TextField(L10n.string("navigation.searchCommands"), text: $query)
                .textFieldStyle(.plain)
                .font(.title3)
                .padding(12)
                .focused($searchFocused)
                .onSubmit { runSelected() }
                .onKeyPress(.downArrow) {
                    move(1)
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    move(-1)
                    return .handled
                }
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if filtered.isEmpty {
                            Text(L10n.string("navigation.noCommands"))
                                .foregroundStyle(.secondary)
                                .padding(12)
                        }
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { index, command in
                            Button {
                                run(command)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(command.label)
                                        if let reason = command.disabledReason {
                                            Text(reason).font(.caption).foregroundStyle(.secondary)
                                        } else {
                                            Text(command.group).font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    if let shortcut = command.shortcut {
                                        Text(shortcut).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(index == effectiveIndex ? Color.accentColor.opacity(0.15) : Color.clear)
                            }
                            .buttonStyle(.plain)
                            .disabled(command.disabledReason != nil)
                            .id(command.id)
                        }
                    }
                }
                .onChange(of: effectiveIndex) { _, index in
                    if filtered.indices.contains(index) {
                        proxy.scrollTo(filtered[index].id, anchor: .center)
                    }
                }
            }
        }
        .frame(width: 520, height: 420)
        .onAppear {
            query = ""
            selectedIndex = 0
            searchFocused = true
        }
        .onChange(of: query) { _, _ in selectedIndex = firstEnabledIndex }
    }

    private var filtered: [PaletteCommand] {
        let commands = model.paletteCommands()
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return commands }
        return commands.filter { command in
            command.label.lowercased().contains(needle) || command.group.lowercased().contains(needle)
                || command.keywords.contains { $0.lowercased().contains(needle) }
        }
    }

    private var firstEnabledIndex: Int {
        filtered.firstIndex { $0.disabledReason == nil } ?? 0
    }

    private var effectiveIndex: Int {
        guard !filtered.isEmpty else { return 0 }
        let clamped = min(selectedIndex, filtered.count - 1)
        if filtered[clamped].disabledReason != nil { return firstEnabledIndex }
        return clamped
    }

    private func move(_ delta: Int) {
        guard !filtered.isEmpty else { return }
        var index = effectiveIndex
        for _ in 0..<filtered.count {
            index = (index + delta + filtered.count) % filtered.count
            if filtered[index].disabledReason == nil {
                selectedIndex = index
                return
            }
        }
    }

    private func runSelected() {
        guard filtered.indices.contains(effectiveIndex) else { return }
        run(filtered[effectiveIndex])
    }

    private func run(_ command: PaletteCommand) {
        guard command.disabledReason == nil else { return }
        command.action()
        model.ui.commandPaletteOpen = false
    }
}

struct ShortcutsDialog: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.string("navigation.keyboardShortcuts")).font(.title2)
            shortcutSection(
                L10n.string("navigation.shortcutRequests"),
                [
                    ("⌘↵", "navigation.shortcutSend"),
                    ("Esc", "navigation.shortcutCancel"),
                    ("⌘⇧N", "navigation.shortcutNewRequest"),
                ])
            shortcutSection(
                L10n.string("navigation.shortcutComposer"),
                model.ui.mainView == .eval
                    ? [
                        ("⌘K", "navigation.shortcutCommandPalette"),
                        ("⌘⇧,", "navigation.shortcutSettings"),
                    ]
                    : [
                        ("⌘K", "navigation.shortcutCommandPalette"),
                        ("⌘P", "navigation.shortcutSearchHistory"),
                        ("⌘⇧,", "navigation.shortcutSettings"),
                    ])
            if model.ui.mainView != .eval {
                shortcutSection(
                    L10n.string("navigation.shortcutTabs"),
                    [
                        ("⌘T", "navigation.shortcutNewTab"),
                        ("⌘W", "navigation.shortcutCloseTab"),
                        ("⌘⇧D", "navigation.shortcutDuplicateTab"),
                        ("⌃⇥", "navigation.shortcutNextTab"),
                        ("⌃⇧⇥", "navigation.shortcutPreviousTab"),
                    ])
            }
            shortcutSection(
                L10n.string("navigation.shortcutView"),
                [
                    ("⌥T", "navigation.shortcutToggleTheme"),
                    ("⌥C", "navigation.shortcutCopyResponse"),
                    ("?", "navigation.shortcutShowDialog"),
                ])
            HStack {
                Spacer()
                Button(L10n.string("common.close")) { model.ui.shortcutsOpen = false }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private func shortcutSection(_ title: String, _ rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            ForEach(rows, id: \.1) { keys, description in
                HStack {
                    Text(L10n.string(description))
                    Spacer()
                    Text(keys).font(.system(.body, design: .monospaced)).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct AboutDialog: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.string("about.title")).font(.title2)
            Text(L10n.string("about.tagline")).foregroundStyle(.secondary)
            Text(versionLine).font(.caption).foregroundStyle(.secondary)
            Text("© 2026 Andrew Mok").font(.caption).foregroundStyle(.secondary)
            Link(L10n.string("about.website"), destination: URL(string: "https://roshi.mmc.dev")!)
            Link(L10n.string("about.privacyPolicy"), destination: URL(string: "https://roshi.mmc.dev/privacy")!)
            Button(L10n.string("about.gettingStarted")) {
                model.ui.checklistOpen = true
                model.ui.aboutOpen = false
            }
            HStack {
                Spacer()
                Button(L10n.string("common.close")) { model.ui.aboutOpen = false }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 380)
    }

    private var versionLine: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let name = L10n.string("about.appName")
        guard !version.isEmpty else { return name }
        let commit =
            Bundle.main.url(forResource: "RoshiGitCommit", withExtension: "txt")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if commit.isEmpty { return "\(name) v\(version)" }
        return "\(name) v\(version) (\(commit))"
    }
}
