import AppKit
import RoshiKit
import SwiftUI

/// Window root: the workspace, the overlays above it, and the hooks that save the draft.
struct ContentView: View {
    @Bindable var model: AppModel
    @SwiftUI.Environment(\.scenePhase) private var scenePhase
    @State private var popups = PopupCenter()

    var body: some View {
        Group {
            if model.workspaceReady { WorkspaceView(model: model) } else { restoring }
        }
        .focusEffectDisabled(model.modalPresented)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background)
        .overlay { OverlayStack(model: model) }
        .overlay(alignment: .bottom) { ToastStack(store: model.toasts) }
        .overlay { PopupLayer(popups: popups) }
        .environment(popups)
        .environment(model.toasts)
        .onChange(of: model.modalPresented) { _, _ in popups.closeMenu() }
        .background(WindowChrome(scheme: model.theme.theme.colorScheme))
        .background(GlobalKeyMonitor(model: model, popups: popups))
        .toolbarBackground(Palette.background, for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
        .task { claimCloseTabShortcut() }
        .modifier(DraftPersistence(model: model, scenePhase: scenePhase))
    }

    private var restoring: some View {
        HStack(spacing: 8) {
            Spinner(size: 16)
            Text(L10n.string("navigation.restoringWorkspace")).textStyle(.body)
        }
        .foregroundStyle(Palette.mutedForeground)
        .accessibilityElement(children: .combine)
    }

    /// File > Close owns Command-W by default, which would close the window instead of the request tab.
    private func claimCloseTabShortcut() {
        DispatchQueue.main.async {
            for submenu in NSApp.mainMenu?.items.compactMap(\.submenu) ?? [] {
                guard submenu.items.contains(where: { $0.action == #selector(NSWindow.performClose(_:)) }) else {
                    continue
                }
                for item in submenu.items where item.keyEquivalent.lowercased() == "w" { item.keyEquivalent = "" }
            }
        }
    }
}

/// Saves the open tab after edits and when the window goes to the background.
private struct DraftPersistence: ViewModifier {
    var model: AppModel
    var scenePhase: ScenePhase

    func body(content: Content) -> some View {
        content
            .onChange(of: model.composer.snapshot) { _, _ in model.schedulePersist() }
            .onChange(of: model.currentSelection()) { _, _ in model.schedulePersist() }
            .onChange(of: model.environments.selectedEnvironmentId) { _, _ in model.evalError = nil }
            .onChange(of: scenePhase) { _, phase in if phase != .active { model.persistActiveTab() } }
    }
}
