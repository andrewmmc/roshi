import RoshiKit
import SwiftUI

struct CommandPalette: View {
    var model: AppModel
    @State private var query = ""
    @State private var selectedId: String?
    @State private var listHeight: CGFloat = 0
    @FocusState private var isSearchFocused: Bool

    private static let maxListHeight: CGFloat = 340

    var body: some View {
        let commands = matches
        VStack(spacing: 0) {
            searchField(commands)
            ScrollViewReader { proxy in
                ScrollArea {
                    list(commands).readingFrame { listHeight = $0.height }
                }
                .frame(height: min(listHeight, Self.maxListHeight))
                .onChange(of: selectedId) { _, id in proxy.scrollTo(id) }
            }
        }
        .frame(width: DialogMetrics.width)
        .floatingSurface(Palette.background, radius: Radius.extraLarge)
        .task { isSearchFocused = true }
        .onChange(of: query, initial: true) { _, _ in selectedId = matches.first(where: \.isEnabled)?.id }
    }

    private var matches: [PaletteCommand] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return needle.isEmpty ? model.paletteCommands : model.paletteCommands.filter { $0.matches(needle) }
    }

    private func searchField(_ commands: [PaletteCommand]) -> some View {
        HStack(spacing: 8) {
            IconView(.search, size: 16).foregroundStyle(Palette.mutedForeground)
            TextField(
                "", text: $query,
                prompt: Text(L10n.string("navigation.searchCommands")).foregroundStyle(Palette.mutedForeground)
            )
            .textFieldStyle(.plain)
            .textStyle(.regular, Palette.foreground)
            .focused($isSearchFocused)
            .accessibilityLabel(L10n.string("navigation.searchCommands"))
            .onSubmit { if let command = commands.first(where: { $0.id == selectedId }) { run(command) } }
            .onKeyPress(.downArrow) { move(1, in: commands) }
            .onKeyPress(.upArrow) { move(-1, in: commands) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .hairlineBelow()
    }

    private func list(_ commands: [PaletteCommand]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if commands.isEmpty {
                Text(L10n.string("navigation.noCommands"))
                    .textStyle(.regular, Palette.mutedForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
            }
            ForEach(PaletteCommand.Group.allCases) { group in
                let items = commands.filter { $0.group == group }
                if !items.isEmpty {
                    Text(group.title)
                        .textCase(.uppercase)
                        .textStyle(.label, Palette.mutedForeground)
                        .padding(.horizontal, 12)
                        .padding(.top, group == commands.first?.group ? 4 : 8)
                        .padding(.bottom, 2)
                    ForEach(items) { row($0) }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func row(_ command: PaletteCommand) -> some View {
        Button {
            run(command)
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(command.label).textStyle(.regular, Palette.foreground)
                    if let reason = command.disabledReason {
                        Text(reason).textStyle(.caption.lineHeight(13.75), Palette.mutedForeground)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                if let shortcut = command.shortcut {
                    ShortcutKeys(shortcut).foregroundStyle(Palette.foreground)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(minHeight: 40)
            .background(
                command.id == selectedId ? Palette.accent : .clear, in: RoundedRectangle(cornerRadius: Radius.medium)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(BareButtonStyle())
        .opacity(command.isEnabled ? 1 : 0.5)
        .disabled(!command.isEnabled)
        .padding(.horizontal, 4)
        .onHover { if $0, command.isEnabled { selectedId = command.id } }
        .id(command.id)
    }

    private func move(_ delta: Int, in commands: [PaletteCommand]) -> KeyPress.Result {
        let enabled = commands.filter(\.isEnabled)
        guard !enabled.isEmpty else { return .handled }
        let current = enabled.firstIndex { $0.id == selectedId } ?? 0
        selectedId = enabled[(current + delta + enabled.count) % enabled.count].id
        return .handled
    }

    private func run(_ command: PaletteCommand) {
        guard command.isEnabled else { return }
        model.ui.setCommandPaletteOpen(false)
        command.action()
    }
}
