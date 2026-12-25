import RoshiKit
import SwiftUI

@main
struct RoshiApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .frame(minWidth: 1120, minHeight: 640)
                .preferredColorScheme(colorScheme)
                .id(model.language.language)
                .task { await model.bootstrap() }
        }
        .defaultSize(width: 1280, height: 840)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(L10n.string("navigation.newTab")) { model.addTab() }
                    .keyboardShortcut("t", modifiers: .command)
                    .disabled(model.ui.mainView == .eval)
                Button(L10n.string("navigation.newRequest")) { model.requestNewRequest() }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
            }
            CommandMenu(L10n.string("navigation.request")) {
                Button(
                    L10n.string(model.ui.mainView == .eval ? "eval.runEval" : "request.send")
                ) {
                    if model.ui.mainView == .eval { model.runEval() } else { model.send() }
                }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(
                    model.ui.mainView == .eval
                        ? model.evalRunning || model.evalJudging || model.evalRunners.isEmpty
                        : model.response.isLoading || model.sendDisabledReason != nil)
                Button(
                    L10n.string(model.ui.mainView == .eval ? "eval.stopAll" : "request.stop")
                ) {
                    if model.ui.mainView == .eval { model.cancelEval() } else { model.cancelSend() }
                }
                .keyboardShortcut(".", modifiers: .command)
                Button(L10n.string("navigation.cmdDuplicateTab")) { model.duplicateTab() }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                    .disabled(model.ui.mainView == .eval)
                Button(L10n.string("navigation.cmdCloseTab")) { model.closeActiveTab() }
                    .keyboardShortcut("w", modifiers: .command)
                    .disabled(model.ui.mainView == .eval)
                Button(L10n.string("navigation.shortcutNextTab")) { model.selectAdjacentTab(1) }
                    .keyboardShortcut(.tab, modifiers: .control)
                    .disabled(model.ui.mainView == .eval)
                Button(L10n.string("navigation.shortcutPreviousTab")) { model.selectAdjacentTab(-1) }
                    .keyboardShortcut(.tab, modifiers: [.control, .shift])
                    .disabled(model.ui.mainView == .eval)
                Button(L10n.string("navigation.cmdSearchHistory")) {
                    guard model.ui.mainView != .eval else { return }
                    model.ui.openSidebarSection(.history)
                    model.ui.historySearchFocusGen += 1
                }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(model.ui.mainView == .eval)
                Button(L10n.string("navigation.cmdCopyResponse")) { model.copyActiveResponse() }
                    .keyboardShortcut("c", modifiers: .option)
            }
            CommandGroup(after: .toolbar) {
                Button(L10n.string("navigation.shortcutCommandPalette")) { model.ui.setCommandPaletteOpen(true) }
                    .keyboardShortcut("k", modifiers: .command)
                Button(L10n.string("navigation.cmdToggleTheme")) { model.toggleTheme() }
                    .keyboardShortcut("t", modifiers: .option)
                Button(L10n.string("settings.title")) { model.ui.setSettingsOpen(true, page: .general) }
                    .keyboardShortcut(",", modifiers: [.command, .shift])
            }
            CommandGroup(replacing: .help) {
                Button(L10n.string("navigation.keyboardShortcuts")) { model.ui.shortcutsOpen = true }
                    .keyboardShortcut("?", modifiers: [])
                Button(L10n.string("about.title")) { model.ui.aboutOpen = true }
            }
        }

        Settings {
            SettingsView(model: model)
                .frame(minWidth: 900, idealWidth: 1040, minHeight: 560, idealHeight: 640)
        }
    }

    private var colorScheme: ColorScheme? {
        switch model.theme.theme {
        case .system, .light: .light
        case .dark: .dark
        }
    }
}
