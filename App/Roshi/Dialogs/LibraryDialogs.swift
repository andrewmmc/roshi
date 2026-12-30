import RoshiKit
import SwiftUI

/// Names a new folder or renames a folder, request, or run.
struct NameDialog: View {
    @Bindable var model: AppModel
    var prompt: NamePrompt

    var body: some View {
        let label = L10n.string(prompt.placeholderKey)
        DialogCard(title: L10n.string(prompt.titleKey), onClose: close) {
            Field(label: label, isRequired: true) {
                TextInput(
                    placeholder: label, text: $model.nameDraft, autoFocus: true, accessibilityLabel: label,
                    onSubmit: submit)
            }
        } footer: {
            Button(L10n.string("common.cancel"), action: close).buttonStyle(ActionButtonStyle(variant: .outline))
            Button(L10n.string(prompt.submitKey), action: submit)
                .buttonStyle(ActionButtonStyle())
                .disabled(model.nameDraft.isBlank)
        }
    }

    private func close() { model.namePrompt = nil }

    private func submit() {
        guard !model.nameDraft.isBlank else { return }
        let name = model.nameDraft
        Task { await model.applyNamePrompt(prompt, name: name) }
    }
}

struct SaveRequestDialog: View {
    @Bindable var model: AppModel

    var body: some View {
        DialogCard(
            title: L10n.string("collections.saveRequest"),
            description: L10n.string(isEditing ? "collections.editDescription" : "collections.saveDescription"),
            onClose: close
        ) {
            VStack(spacing: 16) {
                Field(label: L10n.string("collections.requestName"), isRequired: true) {
                    TextInput(
                        placeholder: L10n.string("collections.requestNamePlaceholder"), text: $model.saveName,
                        autoFocus: true, accessibilityLabel: L10n.string("collections.requestName"),
                        onSubmit: { save(asNew: false) })
                }
                FolderField(
                    selection: $model.saveCollectionId,
                    folders: model.collections.collections.map { ($0.id, $0.name) })
            }
        } footer: {
            Button(L10n.string("common.cancel"), action: close).buttonStyle(ActionButtonStyle(variant: .outline))
            if isEditing {
                Button(L10n.string("collections.saveAsNew")) { save(asNew: true) }
                    .buttonStyle(ActionButtonStyle(variant: .outline))
                    .disabled(model.saveName.isBlank)
            }
            Button(L10n.string(isEditing ? "common.update" : "collections.saveRequest")) { save(asNew: false) }
                .buttonStyle(ActionButtonStyle())
                .disabled(model.saveName.isBlank)
        }
    }

    /// Templates are never overwritten; saving one always creates a new request.
    private var isEditing: Bool {
        guard let id = model.composer.snapshot.activeSavedRequestId else { return false }
        return model.collections.savedRequests.contains { $0.id == id && $0.isTemplate != true }
    }

    private func close() { model.showSaveDialog = false }

    private func save(asNew: Bool) {
        guard !model.saveName.isBlank else { return }
        Task { await model.saveCurrentRequest(asNew: asNew) }
    }
}

struct SaveEvalRunDialog: View {
    @Bindable var model: AppModel

    var body: some View {
        DialogCard(
            title: L10n.string("eval.saveDialogTitle"), description: L10n.string("eval.saveDialogDescription"),
            onClose: close
        ) {
            VStack(spacing: 16) {
                Field(label: L10n.string("common.name")) {
                    TextInput(
                        placeholder: L10n.string("eval.runNamePlaceholder"), text: $model.evalSaveName,
                        autoFocus: true, accessibilityLabel: L10n.string("eval.runNameAria"), onSubmit: save)
                }
                FolderField(
                    selection: $model.evalSaveCollectionId,
                    folders: model.evalRuns.collections.map { ($0.id, $0.name) })
            }
        } footer: {
            Button(L10n.string("common.cancel"), action: close).buttonStyle(ActionButtonStyle(variant: .outline))
            Button(L10n.string("common.save"), action: save).buttonStyle(ActionButtonStyle())
        }
    }

    private func close() { model.showEvalSaveDialog = false }

    private func save() { Task { await model.saveFinishedEvalRun() } }
}

private struct FolderField: View {
    @Binding var selection: String?
    var folders: [(id: String, name: String)]

    var body: some View {
        Field(label: L10n.string("collections.folder")) {
            SelectField(
                selection: $selection,
                options: [(value: nil, title: L10n.string("collections.ungrouped"))]
                    + folders.map { (value: $0.id, title: $0.name) },
                textStyle: .regular, accessibilityLabel: L10n.string("collections.selectFolder"))
        }
    }
}

extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}
