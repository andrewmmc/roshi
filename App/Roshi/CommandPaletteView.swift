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
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                TextField(L10n.string("navigation.searchCommands"), text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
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
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            RoshiHairline()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if visibleCommands.isEmpty {
                            Text(L10n.string("navigation.noCommands"))
                                .font(.system(size: 13))
                                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 28)
                        }
                        ForEach(commandGroups, id: \.label) { group in
                            Text(group.label)
                                .font(.system(size: 11, weight: .medium))
                                .tracking(0.4)
                                .textCase(.uppercase)
                                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                                .padding(.horizontal, 12)
                                .padding(.top, 8)
                                .padding(.bottom, 2)
                            ForEach(group.items, id: \.command.id) { item in
                                Button {
                                    run(item.command)
                                } label: {
                                    HStack(spacing: 8) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.command.label)
                                                .font(.system(size: 13))
                                                .foregroundStyle(RoshiTheme.foreground(colorScheme))
                                            if let reason = item.command.disabledReason {
                                                Text(reason)
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                                            }
                                        }
                                        Spacer(minLength: 8)
                                        if let shortcut = item.command.shortcut {
                                            RoshiShortcutKeys(shortcut: shortcut)
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .frame(minHeight: 36)
                                    .background(
                                        item.index == effectiveIndex
                                            ? RoshiTheme.sidebarAccent(colorScheme) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    )
                                    .padding(.horizontal, 4)
                                    .opacity(item.command.disabledReason == nil ? 1 : 0.5)
                                }
                                .buttonStyle(.plain)
                                .disabled(item.command.disabledReason != nil)
                                .id(item.command.id)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.never)
                .onChange(of: effectiveIndex) { _, index in
                    if visibleCommands.indices.contains(index) {
                        proxy.scrollTo(visibleCommands[index].id, anchor: .center)
                    }
                }
            }
        }
        .frame(width: 512, height: 420)
        .roshiCanvas()
        .background(RoshiHideScrollers())
        .onAppear {
            query = ""
            selectedIndex = 0
            searchFocused = true
        }
        .onExitCommand {
            model.ui.setCommandPaletteOpen(false)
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

    /// Keep keyboard order aligned with the grouped list the original palette shows.
    private var visibleCommands: [PaletteCommand] {
        commandGroups.flatMap { $0.items.map(\.command) }
    }

    private var commandGroups: [(label: String, items: [(index: Int, command: PaletteCommand)])] {
        var order: [String] = []
        var grouped: [String: [PaletteCommand]] = [:]
        for command in filtered {
            if grouped[command.group] == nil { order.append(command.group) }
            grouped[command.group, default: []].append(command)
        }
        var index = 0
        return order.map { label in
            let items = (grouped[label] ?? []).map { command -> (index: Int, command: PaletteCommand) in
                let current = index
                index += 1
                return (current, command)
            }
            return (label, items)
        }
    }

    private var firstEnabledIndex: Int {
        visibleCommands.firstIndex { $0.disabledReason == nil } ?? 0
    }

    private var effectiveIndex: Int {
        guard !visibleCommands.isEmpty else { return 0 }
        let clamped = min(selectedIndex, visibleCommands.count - 1)
        if visibleCommands[clamped].disabledReason != nil { return firstEnabledIndex }
        return clamped
    }

    private func move(_ delta: Int) {
        guard !visibleCommands.isEmpty else { return }
        var index = effectiveIndex
        for _ in 0..<visibleCommands.count {
            index = (index + delta + visibleCommands.count) % visibleCommands.count
            if visibleCommands[index].disabledReason == nil {
                selectedIndex = index
                return
            }
        }
    }

    private func runSelected() {
        guard visibleCommands.indices.contains(effectiveIndex) else { return }
        run(visibleCommands[effectiveIndex])
    }

    private func run(_ command: PaletteCommand) {
        guard command.disabledReason == nil else { return }
        command.action()
        model.ui.commandPaletteOpen = false
    }
}

struct ShortcutsDialog: View {
    @Bindable var model: AppModel
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L10n.string("navigation.keyboardShortcuts"))
                .font(.system(size: 15, weight: .medium))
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
                    .buttonStyle(RoshiQuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(width: 384)
        .roshiCanvas()
    }

    private func shortcutSection(_ title: String, _ rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .tracking(0.4)
                .textCase(.uppercase)
                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
            ForEach(rows, id: \.1) { keys, description in
                HStack {
                    Text(L10n.string(description))
                        .font(.system(size: 12))
                    Spacer()
                    RoshiShortcutKeys(shortcut: keys)
                }
            }
        }
    }
}

struct AboutDialog: View {
    @Bindable var model: AppModel
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L10n.string("about.title"))
                .font(.system(size: 15, weight: .medium))
            VStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)
                VStack(spacing: 2) {
                    Text(L10n.string("about.appName"))
                        .font(.system(size: 13, weight: .semibold))
                    Text(versionLine)
                        .font(.system(size: 11))
                        .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                }
            }
            .frame(maxWidth: .infinity)
            RoshiHairline()
            Text(L10n.string("about.tagline"))
                .font(.system(size: 13))
                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            RoshiHairline()
            VStack(alignment: .leading, spacing: 8) {
                aboutAction(L10n.string("about.gettingStarted"), icon: "paperplane") {
                    model.ui.checklistOpen = true
                    model.ui.aboutOpen = false
                }
                aboutLink(
                    L10n.string("about.website"), url: URL(string: "https://roshi.mmc.dev")!)
                aboutLink(
                    L10n.string("about.privacyPolicy"),
                    url: URL(string: "https://roshi.mmc.dev/privacy")!)
            }
            Text("© 2026 Andrew Mok")
                .font(.system(size: 11))
                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
            HStack {
                Spacer()
                Button(L10n.string("common.close")) { model.ui.aboutOpen = false }
                    .buttonStyle(RoshiQuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(width: 384)
        .roshiCanvas()
    }

    private func aboutAction(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            aboutRow(title, icon: icon)
        }
        .buttonStyle(.plain)
    }

    private func aboutLink(_ title: String, url: URL) -> some View {
        Button {
            NSWorkspace.shared.open(url)
        } label: {
            aboutRow(title, icon: "arrow.up.right")
        }
        .buttonStyle(.plain)
    }

    private func aboutRow(_ title: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                .frame(width: 14)
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(RoshiTheme.foreground(colorScheme))
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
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
