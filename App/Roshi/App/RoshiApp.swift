import RoshiKit
import SwiftUI

@main
struct RoshiApp: App {
    @State private var model = AppModel.launch()

    init() {
        // The web app draws text without macOS font smoothing, which thickens every stroke.
        UserDefaults.standard.set(0, forKey: "AppleFontSmoothing")
    }

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .frame(minWidth: 800, minHeight: 600)
                .preferredColorScheme(model.theme.theme.colorScheme)
                .id(model.language.language)
                .task { await model.bootstrap() }
        }
        .defaultSize(width: 1200, height: 800)
        .windowResizability(.contentMinSize)
        .commands { AppCommands(model: model) }
    }
}

extension AppModel {
    /// Debug builds can open a separate library, so testing never touches the real one or the Keychain.
    static func launch() -> AppModel {
        #if DEBUG
            if let path = ProcessInfo.processInfo.environment["ROSHI_LIBRARY_DIR"], !path.isEmpty {
                let directory = URL(filePath: path, directoryHint: .isDirectory)
                return AppModel(database: AppDatabase(directory: directory), secrets: InMemorySecretStore())
            }
        #endif
        return AppModel()
    }
}
