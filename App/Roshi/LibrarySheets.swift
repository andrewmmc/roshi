import RoshiKit
import SwiftUI

struct SaveRequestSheet: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.string("collections.saveRequest")).font(.system(size: 15, weight: .medium))
            Text(
                L10n.string(
                    model.composer.snapshot.activeSavedRequestId == nil
                        ? "collections.saveDescription" : "collections.editDescription")
            )
            .roshiMuted()
            Text(L10n.string("collections.requestName")).font(.caption).roshiMuted()
            TextField(
                L10n.string("collections.requestName"), text: $model.saveName,
                prompt: Text(L10n.string("collections.requestNamePlaceholder"))
            )
            .roshiInput()
            .accessibilityLabel(L10n.string("collections.requestName"))
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.string("collections.folder")).font(.system(size: 12, weight: .medium))
                RoshiMenuSelect(
                    title: model.collections.collections.first { $0.id == model.saveCollectionId }?.name
                        ?? L10n.string("collections.ungrouped"),
                    accessibilityLabel: L10n.string("collections.folder")
                ) {
                    Button(L10n.string("collections.ungrouped")) { model.saveCollectionId = nil }
                    ForEach(model.collections.collections) { collection in
                        Button(collection.name) { model.saveCollectionId = collection.id }
                    }
                }
            }
            HStack {
                Spacer()
                Button(L10n.string("common.cancel")) { model.showSaveDialog = false }
                    .buttonStyle(RoshiQuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
                if let activeId = model.composer.snapshot.activeSavedRequestId,
                    model.collections.savedRequests.contains(where: { $0.id == activeId && $0.isTemplate != true })
                {
                    Button(L10n.string("collections.saveAsNew")) {
                        Task { await model.saveCurrentRequest(asNew: true) }
                    }
                    .buttonStyle(RoshiQuietButtonStyle())
                    .disabled(model.saveName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button(L10n.string("common.update")) { Task { await model.saveCurrentRequest() } }
                        .buttonStyle(RoshiPrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                        .disabled(model.saveName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } else {
                    Button(L10n.string("collections.saveRequest")) { Task { await model.saveCurrentRequest() } }
                        .buttonStyle(RoshiPrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                        .disabled(model.saveName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .padding(16)
        .frame(width: 384)
        .roshiCanvas()
    }
}

struct SaveEvalRunSheet: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.string("eval.saveDialogTitle")).font(.system(size: 15, weight: .medium))
            Text(L10n.string("eval.saveDialogDescription")).roshiMuted()
            Text(L10n.string("common.name")).font(.caption).roshiMuted()
            TextField(
                L10n.string("common.name"), text: $model.evalSaveName,
                prompt: Text(L10n.string("eval.runNamePlaceholder"))
            )
            .roshiInput()
            .accessibilityLabel(L10n.string("eval.runNameAria"))
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.string("collections.folder")).font(.system(size: 12, weight: .medium))
                RoshiMenuSelect(
                    title: model.evalRuns.collections.first { $0.id == model.evalSaveCollectionId }?.name
                        ?? L10n.string("collections.ungrouped"),
                    accessibilityLabel: L10n.string("collections.folder")
                ) {
                    Button(L10n.string("collections.ungrouped")) { model.evalSaveCollectionId = nil }
                    ForEach(model.evalRuns.collections) { collection in
                        Button(collection.name) { model.evalSaveCollectionId = collection.id }
                    }
                }
            }
            HStack {
                Spacer()
                Button(L10n.string("common.cancel")) { model.showEvalSaveDialog = false }
                    .buttonStyle(RoshiQuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(L10n.string("common.save")) { Task { await model.saveFinishedEvalRun() } }
                    .buttonStyle(RoshiPrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 384)
        .roshiCanvas()
    }
}

struct EnvironmentPreviewSheet: View {
    @Bindable var model: AppModel
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let preview = buildEnvironmentPreview(
            messages: model.workspaceComposer.messages, systemPrompt: model.workspaceComposer.snapshot.systemPrompt,
            customHeaders: model.workspaceComposer.snapshot.customHeaders,
            environment: model.environments.selectedEnvironment)
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.string("environments.previewTitle")).font(.system(size: 15, weight: .medium))
            Text(
                L10n.string(
                    "environments.previewDescription",
                    [
                        "name": preview.environmentName
                            ?? L10n.string("environments.noEnvironmentSelected")
                    ])
            )
            .roshiMuted()
            if !preview.hasPlaceholders {
                Text(L10n.string("environments.noPlaceholders")).roshiMuted()
            } else if preview.variables.isEmpty {
                Text(L10n.string("environments.noVariablesDefined")).roshiMuted()
            } else {
                List(preview.variables) { variable in
                    HStack {
                        Text(variable.key).font(.headline)
                        Spacer()
                        Text(previewValue(variable)).roshiMuted()
                        Text(environmentStatusLabel(variable.status))
                            .font(.caption)
                            .foregroundStyle(
                                variable.status == .missing
                                    ? RoshiTheme.warning(colorScheme) : RoshiTheme.mutedForeground(colorScheme)
                            )
                    }
                }
                .roshiPlainList()
            }
            if !preview.missingVariables.isEmpty {
                Text(
                    L10n.string(
                        "environments.missingVariables",
                        ["list": preview.missingVariables.joined(separator: ", ")])
                )
                .font(.caption)
                .foregroundStyle(RoshiTheme.warning(colorScheme))
            }
            HStack {
                Spacer()
                Button(L10n.string("common.close")) { model.environmentPreviewOpen = false }
                    .buttonStyle(RoshiQuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoshiTheme.sidebar(colorScheme))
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
