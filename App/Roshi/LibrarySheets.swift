import RoshiKit
import SwiftUI

struct SaveRequestSheet: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.string("collections.saveRequest")).font(.title2)
            Text(
                L10n.string(
                    model.composer.snapshot.activeSavedRequestId == nil
                        ? "collections.saveDescription" : "collections.editDescription")
            )
            .foregroundStyle(.secondary)
            Text(L10n.string("collections.requestName")).font(.caption).foregroundStyle(.secondary)
            TextField(
                L10n.string("collections.requestName"), text: $model.saveName,
                prompt: Text(L10n.string("collections.requestNamePlaceholder"))
            )
            .accessibilityLabel(L10n.string("collections.requestName"))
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
                    Button(L10n.string("collections.saveRequest")) { Task { await model.saveCurrentRequest() } }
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
            Text(L10n.string("common.name")).font(.caption).foregroundStyle(.secondary)
            TextField(
                L10n.string("common.name"), text: $model.evalSaveName,
                prompt: Text(L10n.string("eval.runNamePlaceholder"))
            )
            .accessibilityLabel(L10n.string("eval.runNameAria"))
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
                    [
                        "name": preview.environmentName
                            ?? L10n.string("environments.noEnvironmentSelected")
                    ])
            )
            .foregroundStyle(.secondary)
            if !preview.hasPlaceholders {
                Text(L10n.string("environments.noPlaceholders")).foregroundStyle(.secondary)
            } else if preview.variables.isEmpty {
                Text(L10n.string("environments.noVariablesDefined")).foregroundStyle(.secondary)
            } else {
                List(preview.variables) { variable in
                    HStack {
                        Text(variable.key).font(.headline)
                        Spacer()
                        Text(previewValue(variable)).foregroundStyle(.secondary)
                        Text(environmentStatusLabel(variable.status))
                            .font(.caption)
                            .foregroundStyle(variable.status == .missing ? Color.orange : Color.secondary)
                    }
                }
            }
            if !preview.missingVariables.isEmpty {
                Text(
                    L10n.string(
                        "environments.missingVariables",
                        ["list": preview.missingVariables.joined(separator: ", ")])
                )
                .font(.caption)
                .foregroundStyle(.orange)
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

    private func environmentStatusLabel(_ status: EnvironmentVariableStatus) -> String {
        switch status {
        case .resolved: L10n.string("environments.statusResolved")
        case .missing: L10n.string("environments.statusMissing")
        case .unused: L10n.string("environments.statusUnused")
        }
    }
}
