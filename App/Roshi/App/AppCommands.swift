import RoshiKit
import SwiftUI

struct AppCommands: Commands {
    var model: AppModel

    private var isEval: Bool { model.ui.mainView == .eval }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(L10n.string("navigation.newTab")) { model.addTab() }
                .keyboardShortcut("t", modifiers: .command)
                .disabled(isEval)
            Button(L10n.string("navigation.newRequest")) { model.requestNewRequest() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .importExport) {
            Button("\(L10n.string("common.import")) \(L10n.string("settings.providers"))…") { model.importProviders() }
        }
        CommandMenu(L10n.string("navigation.request")) { requestCommands }
        CommandGroup(replacing: .appSettings) {
            Button(L10n.string("settings.title")) { model.ui.setSettingsOpen(true, page: .general) }
                .keyboardShortcut(",", modifiers: [.command, .shift])
        }
        CommandGroup(after: .toolbar) {
            Button(L10n.string("navigation.shortcutCommandPalette")) { model.ui.setCommandPaletteOpen(true) }
                .keyboardShortcut("k", modifiers: .command)
            Button(L10n.string("navigation.cmdToggleTheme")) { model.toggleTheme() }
                .keyboardShortcut("t", modifiers: .option)
        }
        CommandGroup(replacing: .help) {
            Button(L10n.string("navigation.keyboardShortcuts")) { model.ui.shortcutsOpen = true }
                .keyboardShortcut("?", modifiers: [])
            Button(L10n.string("about.title")) { model.ui.aboutOpen = true }
        }
    }

    @ViewBuilder
    private var requestCommands: some View {
        Button(L10n.string(isEval ? "eval.runEval" : "request.send")) {
            if isEval { model.runEval() } else { model.send() }
        }
        .keyboardShortcut(.return, modifiers: .command)
        .disabled(isEval ? !model.canRunEval : model.response.isLoading || model.sendDisabledReason != nil)
        Button(L10n.string(isEval ? "eval.stopAll" : "request.stop")) {
            if isEval { model.cancelEval() } else { model.cancelSend() }
        }
        .keyboardShortcut(".", modifiers: .command)
        Group {
            Button(L10n.string("navigation.cmdDuplicateTab")) { model.duplicateTab() }
                .keyboardShortcut("d", modifiers: [.command, .shift])
            Button(L10n.string("navigation.cmdCloseTab")) { model.closeActiveTab() }
                .keyboardShortcut("w", modifiers: .command)
            Button(L10n.string("navigation.shortcutNextTab")) { model.selectAdjacentTab(1) }
                .keyboardShortcut(.tab, modifiers: .control)
            Button(L10n.string("navigation.shortcutPreviousTab")) { model.selectAdjacentTab(-1) }
                .keyboardShortcut(.tab, modifiers: [.control, .shift])
            Button(L10n.string("navigation.cmdSearchHistory")) { model.focusHistorySearch() }
                .keyboardShortcut("p", modifiers: .command)
        }
        .disabled(isEval)
        Button(L10n.string("navigation.cmdCopyResponse")) { model.copyActiveResponse() }
            .keyboardShortcut("c", modifiers: .option)
    }
}
