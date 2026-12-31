import RoshiKit
import SwiftUI

struct ShortcutsDialog: View {
    var model: AppModel

    private struct Section: Identifiable {
        var id: String
        var rows: [Row]
    }

    private struct Row: Identifiable {
        var keys: [String]
        var id: String
    }

    var body: some View {
        DialogCard(title: L10n.string("navigation.keyboardShortcuts"), showsClose: false, onClose: close) {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.string(section.id))
                            .textCase(.uppercase)
                            .textStyle(.label, Palette.mutedForeground)
                        VStack(spacing: 4) { ForEach(section.rows, content: row) }
                    }
                }
            }
        } footer: {
            Button(L10n.string("common.close"), action: close)
                .buttonStyle(ActionButtonStyle(variant: .outline))
        }
    }

    private func close() { model.ui.shortcutsOpen = false }

    private func row(_ row: Row) -> some View {
        HStack(spacing: 0) {
            Text(L10n.string(row.id)).textStyle(.small)
            Spacer(minLength: 8)
            ShortcutKeys(keys: row.keys, separator: "+")
        }
        .foregroundStyle(Palette.foreground)
    }

    private var sections: [Section] {
        let isEval = model.ui.mainView == .eval
        let searchHistory = Row(keys: ["⌘", "P"], id: "navigation.shortcutSearchHistory")
        let tabs = Section(
            id: "navigation.shortcutTabs",
            rows: [
                Row(keys: ["⌘", "T"], id: "navigation.shortcutNewTab"),
                Row(keys: ["⌘", "W"], id: "navigation.shortcutCloseTab"),
                Row(keys: ["⌘", "⇧", "D"], id: "navigation.shortcutDuplicateTab"),
                Row(keys: ["⌃", "Tab"], id: "navigation.shortcutNextTab"),
                Row(keys: ["⌃", "⇧", "Tab"], id: "navigation.shortcutPreviousTab"),
            ])
        return [
            Section(
                id: "navigation.shortcutRequests",
                rows: [
                    Row(keys: ["⌘", "↵"], id: "navigation.shortcutSend"),
                    Row(keys: ["Esc"], id: "navigation.shortcutCancel"),
                    Row(keys: ["⌘", "⇧", "N"], id: "navigation.shortcutNewRequest"),
                ]),
            Section(
                id: "navigation.shortcutComposer",
                rows: [Row(keys: ["⌘", "K"], id: "navigation.shortcutCommandPalette")]
                    + (isEval ? [] : [searchHistory])
                    + [Row(keys: ["⌘", "⇧", ","], id: "navigation.shortcutSettings")]),
        ] + (isEval ? [] : [tabs]) + [
            Section(
                id: "navigation.shortcutView",
                rows: [
                    Row(keys: ["⌥", "T"], id: "navigation.shortcutToggleTheme"),
                    Row(keys: ["⌥", "C"], id: "navigation.shortcutCopyResponse"),
                    Row(keys: ["?"], id: "navigation.shortcutShowDialog"),
                ])
        ]
    }
}
