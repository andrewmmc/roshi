import RoshiKit
import SwiftUI

@main
struct RoshiApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .frame(minWidth: 980, minHeight: 640)
                .preferredColorScheme(colorScheme)
                .task { await model.bootstrap() }
        }
        .defaultSize(width: 1280, height: 840)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(L10n.string("navigation.newTab")) { model.addTab() }
                    .keyboardShortcut("t", modifiers: .command)
                Button(L10n.string("navigation.newRequest")) { model.newRequest() }
                    .keyboardShortcut("n", modifiers: .command)
            }
            CommandMenu(L10n.string("navigation.request")) {
                Button(L10n.string("request.send")) { model.send() }
                    .keyboardShortcut(.return, modifiers: .command)
                Button(L10n.string("common.cancel")) { model.cancelSend() }
                    .keyboardShortcut(".", modifiers: .command)
            }
        }

        Settings {
            SettingsView(model: model)
                .frame(width: 720, height: 520)
        }
    }

    private var colorScheme: ColorScheme? {
        switch model.theme.theme {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
