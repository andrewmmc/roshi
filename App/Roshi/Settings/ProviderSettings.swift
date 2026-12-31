import RoshiKit
import SwiftUI

/// The provider list, which gives way to a form while one is added or edited.
struct ProviderSettings: View {
    var model: AppModel
    @State private var draft: ProviderDraft?
    @State private var isResetting = false

    var body: some View {
        SettingsPageLayout(title: title, description: description) {
            accessory
        } content: {
            ScrollArea {
                if draft == nil {
                    ProviderList(model: model) { edit($0) }
                } else {
                    ProviderForm(
                        draft: Binding {
                            draft ?? ProviderDraft()
                        } set: {
                            draft = $0
                        }
                    ).id(draft?.formId)
                }
            }
            .id(draft?.formId)
        } footer: {
            footer
        }
        .onAppear(perform: openRequestedProvider)
        .onChange(of: model.ui.settingsProviderId) { _, _ in openRequestedProvider() }
    }

    private var title: String {
        guard let draft else { return L10n.string("settings.providers") }
        return L10n.string(draft.isNew ? "providers.addCustom" : "providers.editTitle")
    }

    private var description: String {
        guard let draft else { return L10n.string("providers.listDescription") }
        return L10n.string(draft.isNew ? "providers.addDescription" : "providers.editDescription")
    }

    @ViewBuilder
    private var accessory: some View {
        if draft == nil {
            let isFull = model.providers.providers.count { !$0.isBuiltIn } >= maxCustomProviders
            Button {
                draft = ProviderDraft()
            } label: {
                ActionLabel(L10n.string("common.add"), icon: .plus, spacing: 4)
            }
            .buttonStyle(ActionButtonStyle(size: .small))
            .disabled(isFull)
            .help(isFull ? Self.limitMessage : "")
        } else {
            IconButton(icon: .close, tint: Palette.foreground, tooltip: L10n.string("providers.backToList")) {
                draft = nil
            }
        }
    }

    @ViewBuilder
    private var footer: some View {
        if let draft {
            if draft.isBuiltIn {
                Button {
                    Task { await reset(draft.provider) }
                } label: {
                    ActionLabel(
                        L10n.string(isResetting ? "providers.resetting" : "providers.resetToDefault"), icon: .reset,
                        spacing: 8)
                }
                .buttonStyle(.quiet(Palette.destructive))
                .disabled(isResetting)
            }
            Spacer(minLength: 0)
            Button(L10n.string("common.cancel")) { self.draft = nil }
                .buttonStyle(ActionButtonStyle(variant: .outline))
            Button(L10n.string(draft.isNew ? "request.addProvider" : "common.update")) {
                Task { await save(draft) }
            }
            .buttonStyle(ActionButtonStyle())
            .disabled(!draft.isValid)
        } else {
            Button {
                if let file = try? providersExportFile(model.providers.providers) { model.export(file) }
            } label: {
                ActionLabel(L10n.string("common.exportJson"), icon: .download, spacing: 8)
            }
            .buttonStyle(.quiet())
            Spacer(minLength: 0)
            SettingsCloseButton(model: model)
        }
    }

    private static var limitMessage: String {
        L10n.string("providers.customLimit", ["count": String(maxCustomProviders)])
    }

    /// Opens the provider another part of the app asked for, then clears the request.
    private func openRequestedProvider() {
        guard let id = model.ui.settingsProviderId else { return }
        if let provider = model.providers.providers.first(where: { $0.id == id }) {
            edit(provider, focusesAPIKey: model.ui.settingsProviderFocusApiKey)
        }
        model.ui.settingsProviderId = nil
        model.ui.settingsProviderFocusApiKey = false
    }

    private func edit(_ provider: ProviderConfig, focusesAPIKey: Bool = false) {
        draft = ProviderDraft(provider, focusesAPIKey: focusesAPIKey)
    }

    private func save(_ draft: ProviderDraft) async {
        do {
            if draft.isNew {
                let created = try await model.providers.addProvider(draft.applied(to: draft.provider))
                try await model.providers.selectProvider(created.id)
            } else {
                try await model.providers.updateProvider(draft.provider.id) { $0 = draft.applied(to: $0) }
            }
            self.draft = nil
        } catch {
            let isLimit = error.localizedDescription == "MAX_CUSTOM_PROVIDERS"
            model.toasts.show(isLimit ? Self.limitMessage : error.localizedDescription)
        }
    }

    private func reset(_ provider: ProviderConfig) async {
        isResetting = true
        defer { isResetting = false }
        do {
            try await model.providers.resetProvider(provider.id)
            if let updated = model.providers.providers.first(where: { $0.id == provider.id }) { edit(updated) }
        } catch {
            model.toasts.show(error.localizedDescription)
        }
    }
}

private struct ProviderList: View {
    var model: AppModel
    var onEdit: (ProviderConfig) -> Void

    var body: some View {
        VStack(spacing: 8) {
            ForEach(sortProvidersByName(model.providers.providers)) { row($0) }
        }
        .padding(12)
    }

    private func row(_ provider: ProviderConfig) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(provider.name).textStyle(.regular.medium.tracking(em: -0.025), Palette.foreground)
                    if !provider.isBuiltIn {
                        Text(L10n.string("providers.custom"))
                            .font(TextStyle.caption.font)
                            .foregroundStyle(Palette.mutedForeground)
                    }
                }
                Text(providerConfigurationSummary(provider)).textStyle(.small, Palette.mutedForeground)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                IconButton(
                    icon: .boxes, tooltip: L10n.string("providers.manageModels"),
                    accessibilityLabel: L10n.string("providers.manageModelsNamed", ["name": provider.name])
                ) { model.ui.openModelMarket(providerId: provider.id) }
                IconButton(
                    icon: .pencil, tooltip: L10n.string("providers.edit"),
                    accessibilityLabel: L10n.string("providers.editProviderNamed", ["name": provider.name])
                ) { onEdit(provider) }
                if !provider.isBuiltIn {
                    IconButton(
                        icon: .trash, hoverTint: Palette.destructive, tooltip: L10n.string("providers.remove"),
                        accessibilityLabel: L10n.string(
                            "providers.removeCustomProviderNamed", ["name": provider.name])
                    ) { confirmRemoval(of: provider) }
                }
            }
        }
        .padding(9)
        .surface(
            Palette.background.opacity(0.8), border: Palette.border.opacity(0.7), radius: Radius.extraLarge)
    }

    private func confirmRemoval(of provider: ProviderConfig) {
        model.windowConfirm = WindowConfirm(
            title: L10n.string("providers.removeQuestion"),
            message: L10n.string("providers.removeWarning", ["name": provider.name]),
            confirmTitle: L10n.string("common.remove")
        ) {
            Task {
                do {
                    try await model.providers.deleteProvider(provider.id)
                } catch {
                    model.toasts.show(error.localizedDescription)
                }
            }
        }
    }
}
