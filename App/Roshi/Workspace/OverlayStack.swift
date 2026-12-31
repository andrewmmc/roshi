import RoshiKit
import SwiftUI

/// Dialogs and sheets above the workspace, listed from back to front.
struct OverlayStack: View {
    @Bindable var model: AppModel

    var body: some View {
        ZStack {
            if model.ui.settingsOpen { SettingsDialog(model: model) }
            if model.historyFiltersOpen {
                ModalOverlay(alignment: .leading, onDismiss: dismiss) { HistoryFiltersSheet(model: model) }
            }
            if model.environmentPreviewOpen {
                ModalOverlay(alignment: .leading, onDismiss: dismiss) { EnvironmentPreviewSheet(model: model) }
            }
            if model.showSaveDialog {
                ModalOverlay(onDismiss: dismiss) { SaveRequestDialog(model: model) }
            }
            if model.showEvalSaveDialog {
                ModalOverlay(onDismiss: dismiss) { SaveEvalRunDialog(model: model) }
            }
            if model.ui.aboutOpen {
                ModalOverlay(onDismiss: dismiss) { AboutDialog(model: model) }
            }
            if model.ui.shortcutsOpen {
                ModalOverlay(onDismiss: dismiss) { ShortcutsDialog(model: model) }
            }
            if model.ui.commandPaletteOpen { palette }
            if let prompt = model.namePrompt {
                ModalOverlay(onDismiss: dismiss) { NameDialog(model: model, prompt: prompt) }
            } else if model.discardAction != nil {
                ModalOverlay(onDismiss: dismiss) { discardDialog }
            } else if let confirm = model.windowConfirm {
                ModalOverlay(onDismiss: dismiss) { confirmDialog(confirm) }
            }
        }
    }

    private var palette: some View {
        GeometryReader { geometry in
            ModalOverlay(alignment: .top, onDismiss: dismiss) {
                CommandPalette(model: model).padding(.top, geometry.size.height * 0.15)
            }
        }
    }

    private var discardDialog: some View {
        ConfirmDialog(
            title: model.discardTitle, message: model.discardDescription,
            confirmTitle: L10n.string("common.discard"), onCancel: dismiss, onConfirm: model.confirmDiscard)
    }

    private func confirmDialog(_ confirm: WindowConfirm) -> some View {
        ConfirmDialog(
            title: confirm.title, message: confirm.message, confirmTitle: confirm.confirmTitle,
            isAlert: confirm.isAlert, onCancel: dismiss
        ) {
            model.windowConfirm = nil
            confirm.onConfirm()
        }
    }

    private func dismiss() { model.dismissTopOverlay() }
}

extension AppModel {
    /// Closes the front overlay, in the reverse of the order `OverlayStack` draws them.
    @discardableResult
    func dismissTopOverlay() -> Bool {
        if namePrompt != nil {
            namePrompt = nil
        } else if discardAction != nil {
            discardAction = nil
        } else if let confirm = windowConfirm {
            windowConfirm = nil
            confirm.onCancel()
        } else if ui.commandPaletteOpen {
            ui.setCommandPaletteOpen(false)
        } else if ui.shortcutsOpen {
            ui.shortcutsOpen = false
        } else if ui.aboutOpen {
            ui.aboutOpen = false
        } else if showEvalSaveDialog {
            showEvalSaveDialog = false
        } else if showSaveDialog {
            showSaveDialog = false
        } else if environmentPreviewOpen {
            environmentPreviewOpen = false
        } else if historyFiltersOpen {
            historyFiltersOpen = false
        } else if ui.settingsOpen {
            requestCloseSettings()
        } else {
            return false
        }
        return true
    }
}
