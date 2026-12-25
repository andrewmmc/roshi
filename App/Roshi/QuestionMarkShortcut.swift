import AppKit
import RoshiKit
import SwiftUI

struct QuestionMarkShortcut: NSViewRepresentable {
    var model: AppModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> NSView {
        context.coordinator.start()
        return NSView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.model = model
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.stop()
    }

    @MainActor
    final class Coordinator {
        var model: AppModel
        private var monitor: Any?

        init(model: AppModel) {
            self.model = model
        }

        func start() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else { return event }
                let characters = event.characters ?? ""
                let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                let opened = MainActor.assumeIsolated {
                    self.openShortcutsIfNeeded(characters: characters, flags: flags)
                }
                return opened ? nil : event
            }
        }

        func stop() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        private func openShortcutsIfNeeded(characters: String, flags: NSEvent.ModifierFlags) -> Bool {
            if flags.contains(.command) || flags.contains(.option) || flags.contains(.control) {
                return false
            }
            guard characters == "?" else { return false }
            if dialogOpen || isEditingText { return false }
            model.ui.shortcutsOpen = true
            return true
        }

        private var dialogOpen: Bool {
            model.ui.settingsOpen || model.ui.commandPaletteOpen || model.ui.shortcutsOpen || model.ui.aboutOpen
                || model.historyFiltersOpen || model.showSaveDialog || model.environmentPreviewOpen
                || model.namePrompt != nil || model.discardAction != nil || model.windowConfirm != nil
                || model.showEvalSaveDialog
        }

        private var isEditingText: Bool {
            guard let responder = NSApp.keyWindow?.firstResponder else { return false }
            return responder is NSTextView || responder is NSTextField
        }
    }
}
