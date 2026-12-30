import RoshiKit
import SwiftUI

struct EnvironmentSettings: View {
    var model: AppModel

    var body: some View {
        SettingsPageLayout(
            title: L10n.string("settings.environments"), description: L10n.string("environments.description")
        ) {
            Button {
                Task { await add() }
            } label: {
                ActionLabel(L10n.string("common.add"), icon: .plus, spacing: 4)
            }
            .buttonStyle(ActionButtonStyle(size: .small))
        } content: {
            ScrollArea {
                Group {
                    if model.environments.environments.isEmpty {
                        EmptyState(
                            title: L10n.string("environments.empty"),
                            description: L10n.string("environments.createHint"), isCompact: true)
                    } else {
                        VStack(spacing: 8) { ForEach(model.environments.environments) { row($0) } }
                    }
                }
                .padding(12)
            }
        } footer: {
            Spacer(minLength: 0)
            SettingsCloseButton(model: model)
        }
    }

    @ViewBuilder
    private func row(_ environment: RoshiKit.Environment) -> some View {
        if let draft = model.environmentDraft, draft.original.id == environment.id {
            EnvironmentEditor(
                draft: Binding {
                    model.environmentDraft ?? draft
                } set: {
                    model.environmentDraft = $0
                },
                onCancel: cancel
            ) { Task { await save() } }
        } else {
            EnvironmentCard(environment: environment) {
                edit(environment)
            } onDelete: {
                confirmDelete(environment.id)
            }
        }
    }

    private func edit(_ environment: RoshiKit.Environment) {
        guard model.environmentDraft?.isDirty == true else {
            model.environmentDraft = EnvironmentDraft(environment)
            return
        }
        model.confirmDiscardEnvironmentDraft { model.environmentDraft = EnvironmentDraft(environment) }
    }

    private func cancel() {
        guard model.environmentDraft?.isDirty == true else {
            model.environmentDraft = nil
            return
        }
        model.confirmDiscardEnvironmentDraft {}
    }

    private func add() async {
        do {
            let environment = try await model.environments.addEnvironment(name: L10n.string("environments.new"))
            model.environments.selectEnvironment(environment.id)
            edit(environment)
        } catch {
            model.toasts.show(error.localizedDescription)
        }
    }

    private func save() async {
        guard let draft = model.environmentDraft else { return }
        do {
            try await model.environments.updateEnvironment(
                draft.original.id, name: draft.name, variables: draft.variables)
            model.environmentDraft = nil
            model.toasts.show(L10n.string("environments.saved"))
        } catch {
            model.toasts.show(error.localizedDescription)
        }
    }

    private func confirmDelete(_ id: String) {
        model.windowConfirm = WindowConfirm(
            title: L10n.string("environments.deleteQuestion"), message: L10n.string("environments.deleteWarning"),
            confirmTitle: L10n.string("common.delete")
        ) {
            Task {
                do {
                    try await model.environments.deleteEnvironment(id)
                    if model.environmentDraft?.original.id == id { model.environmentDraft = nil }
                    model.toasts.show(L10n.string("environments.deleted"))
                } catch {
                    model.toasts.show(error.localizedDescription)
                }
            }
        }
    }
}

private struct EnvironmentCard: View {
    var environment: RoshiKit.Environment
    var onEdit: () -> Void
    var onDelete: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 0) {
                Text(environment.name).textStyle(.regular.medium, Palette.foreground).lineLimit(1)
                Text(variableCount).textStyle(.small, Palette.mutedForeground)
            }
            Spacer(minLength: 0)
            IconButton(icon: .pencil, tooltip: L10n.string("environments.edit"), action: onEdit)
            IconButton(
                icon: .trash, hoverTint: Palette.destructive, tooltip: L10n.string("environments.delete"),
                action: onDelete)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .surface(Palette.muted.opacity(0.2), border: Palette.border)
    }

    private var variableCount: String {
        let count = environment.variables.count { !$0.key.isEmpty }
        if count == 0 { return L10n.string("environments.noVariables") }
        return L10n.string(
            count == 1 ? "environments.variableCountSingular" : "environments.variableCount",
            ["count": String(count)])
    }
}

private struct EnvironmentEditor: View {
    @Binding var draft: EnvironmentDraft
    var onCancel: () -> Void
    var onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Field(label: L10n.string("common.name")) {
                TextInput(placeholder: "", text: $draft.name, accessibilityLabel: L10n.string("common.name"))
            }
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    columnTitle("environments.key")
                    columnTitle("common.value")
                    Color.clear.frame(width: 28, height: 0)
                }
                ForEach($draft.variables) { variableRow($0) }
            }
            HStack(spacing: 8) {
                Button {
                    draft.variables.append(EnvironmentVariable(key: "", value: ""))
                } label: {
                    ActionLabel(L10n.string("environments.variable"), icon: .plus, spacing: 4)
                }
                .buttonStyle(ActionButtonStyle(variant: .outline, size: .small))
                Spacer(minLength: 0)
                Button(L10n.string("common.cancel"), action: onCancel)
                    .buttonStyle(ActionButtonStyle(variant: .outline, size: .small))
                Button(L10n.string("common.save"), action: onSave)
                    .buttonStyle(ActionButtonStyle(size: .small))
                    .disabled(draft.name.isBlank)
            }
        }
        .padding(13)
        .surface(Palette.muted.opacity(0.2), border: Palette.border, radius: Radius.extraLarge)
    }

    private func columnTitle(_ key: String) -> some View {
        Text(L10n.string(key))
            .textStyle(.small.medium, Palette.mutedForeground)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func variableRow(_ variable: Binding<EnvironmentVariable>) -> some View {
        HStack(alignment: .top, spacing: 8) {
            TextInput(
                placeholder: L10n.string("common.name"), text: variable.key, style: .regular.mono,
                accessibilityLabel: L10n.string("environments.variableKey"))
            TextInput(
                placeholder: L10n.string("common.value"), text: variable.value, style: .regular.mono,
                accessibilityLabel: L10n.string("environments.variableValue"))
            IconButton(
                icon: .trash, hoverTint: Palette.destructive, tooltip: L10n.string("environments.removeVariable")
            ) { draft.removeVariable(variable.wrappedValue.id) }
        }
    }
}
