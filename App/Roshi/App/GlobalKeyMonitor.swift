import AppKit
import SwiftUI

/// Shortcuts without the Command key. A focused editor would type them before the menu bar sees them.
struct GlobalKeyMonitor: NSViewRepresentable {
    var model: AppModel
    var popups: PopupCenter

    func makeCoordinator() -> Coordinator { Coordinator(model: model, popups: popups) }

    func makeNSView(context: Context) -> NSView {
        context.coordinator.install()
        return NSView()
    }

    func updateNSView(_ view: NSView, context: Context) { context.coordinator.model = model }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.remove() }

    @MainActor
    final class Coordinator {
        var model: AppModel
        private let popups: PopupCenter
        private var monitor: Any?

        init(model: AppModel, popups: PopupCenter) {
            self.model = model
            self.popups = popups
        }

        func install() {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let characters = event.characters
                let keyCode = event.keyCode
                let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
                let handled = MainActor.assumeIsolated {
                    self?.handle(characters: characters, keyCode: keyCode, modifiers: modifiers) ?? false
                }
                return handled ? nil : event
            }
        }

        func remove() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        private func handle(characters: String?, keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> Bool {
            if keyCode == 53, modifiers.isEmpty { return handleEscape() }
            // Option changes the typed character, so these two match the physical key.
            if modifiers == .option {
                switch keyCode {
                case 17: model.toggleTheme()
                case 8: model.copyActiveResponse()
                default: return false
                }
                return true
            }
            guard characters == "?", modifiers.subtracting(.shift).isEmpty else { return false }
            guard !model.modalPresented, !isEditingText else { return false }
            model.ui.shortcutsOpen = true
            return true
        }

        /// Open menus and input methods use Escape first. Any other focused editor would swallow it.
        private func handleEscape() -> Bool {
            let isComposing = (NSApp.keyWindow?.firstResponder as? NSTextView)?.hasMarkedText() ?? false
            guard popups.menu == nil, !isComposing else { return false }
            return model.dismissTopOverlay() || model.cancelActiveWork()
        }

        private var isEditingText: Bool {
            let responder = NSApp.keyWindow?.firstResponder
            return responder is NSTextView || responder is NSTextField
        }
    }
}
