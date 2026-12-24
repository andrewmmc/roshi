import RoshiKit
import SwiftUI

struct SaveRequestSheet: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.string("collections.saveRequest")).font(.title2)
            Text(L10n.string("collections.saveDescription")).foregroundStyle(.secondary)
            TextField(L10n.string("collections.requestName"), text: $model.saveName)
            Picker(L10n.string("collections.folder"), selection: $model.saveCollectionId) {
                Text(L10n.string("collections.ungrouped")).tag(Optional<String>.none)
                ForEach(model.collections.collections) { collection in
                    Text(collection.name).tag(Optional(collection.id))
                }
            }
            HStack {
                Spacer()
                Button(L10n.string("common.cancel")) { model.showSaveDialog = false }
                    .keyboardShortcut(.cancelAction)
                if let activeId = model.composer.snapshot.activeSavedRequestId,
                    model.collections.savedRequests.contains(where: { $0.id == activeId && $0.isTemplate != true })
                {
                    Button(L10n.string("collections.saveAsNew")) {
                        Task { await model.saveCurrentRequest(asNew: true) }
                    }
                    .disabled(model.saveName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button(L10n.string("common.update")) { Task { await model.saveCurrentRequest() } }
                        .keyboardShortcut(.defaultAction)
                        .disabled(model.saveName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } else {
                    Button(L10n.string("common.save")) { Task { await model.saveCurrentRequest() } }
                        .keyboardShortcut(.defaultAction)
                        .disabled(model.saveName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}

struct SaveEvalRunSheet: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.string("eval.saveDialogTitle")).font(.title2)
            Text(L10n.string("eval.saveDialogDescription")).foregroundStyle(.secondary)
            TextField(L10n.string("common.name"), text: $model.evalSaveName)
            Picker(L10n.string("collections.folder"), selection: $model.evalSaveCollectionId) {
                Text(L10n.string("collections.ungrouped")).tag(Optional<String>.none)
                ForEach(model.evalRuns.collections) { collection in
                    Text(collection.name).tag(Optional(collection.id))
                }
            }
            HStack {
                Spacer()
                Button(L10n.string("common.cancel")) { model.showEvalSaveDialog = false }
                    .keyboardShortcut(.cancelAction)
                Button(L10n.string("common.save")) { Task { await model.saveFinishedEvalRun() } }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}

struct EnvironmentPreviewSheet: View {
    @Bindable var model: AppModel

    var body: some View {
        let preview = buildEnvironmentPreview(
            messages: model.workspaceComposer.messages, systemPrompt: model.workspaceComposer.snapshot.systemPrompt,
            customHeaders: model.workspaceComposer.snapshot.customHeaders,
            environment: model.environments.selectedEnvironment)
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.string("environments.previewTitle")).font(.title2)
            Text(
                L10n.string(
                    "environments.previewDescription",
                    ["name": preview.environmentName ?? L10n.string("environments.environment")])
            )
            .foregroundStyle(.secondary)
            if preview.variables.isEmpty {
                Text(L10n.string("environments.previewTooltip")).foregroundStyle(.secondary)
            } else {
                List(preview.variables) { variable in
                    HStack {
                        Text(variable.key).font(.headline)
                        Spacer()
                        Text(previewValue(variable)).foregroundStyle(.secondary)
                        Text(variable.status.rawValue).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            HStack {
                Spacer()
                Button(L10n.string("common.close")) { model.environmentPreviewOpen = false }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 460, height: 360)
    }

    private func previewValue(_ variable: EnvironmentVariablePreview) -> String {
        guard let value = variable.resolvedValue else { return "—" }
        if variable.masked { return maskSecretValue(value) }
        return value.isEmpty ? "—" : value
    }
}
