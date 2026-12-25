import RoshiKit
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @State private var confirmReset: ResetKind?
    @State private var resetPrompt: ResetKind = .providers
    @State private var proxyDraft = ProxyConfig()
    @State private var proxyError: String?
    @State private var proxySaved = false
    @State private var proxySaving = false
    @State private var editingEnvironmentId: String?
    @State private var environmentName = ""
    @State private var environmentVariables: [EnvironmentVariable] = []
    @State private var confirmEnvironmentDiscard = false
    @State private var closeSettingsAfterDiscard = false
    @State private var pendingEnvironmentEditId: String?
    @State private var newProvider: ProviderConfig?
    @State private var providerFormEpoch = 0
    @State private var confirmProviderDelete = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Original settings used a centered dialog with no dimmed scrim.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { requestCloseSettings() }
                settingsCard
                    .frame(
                        width: min(768, max(geo.size.width - 32, 320)),
                        height: min(720, max(geo.size.height * 0.82, 420))
                    )
                    .background(RoshiTheme.background(colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(RoshiTheme.border(colorScheme), lineWidth: 1)
                    }
                if settingsDialogPresented {
                    settingsDialogOverlay
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay(alignment: .bottom) {
            ToastBanner(store: model.toasts)
        }
        .onAppear { applyRoshiWindowChrome(roshiColorScheme(for: model.theme.theme)) }
        .background(RoshiHideScrollers())
        .onChange(of: model.theme.theme) { _, theme in
            applyRoshiWindowChrome(roshiColorScheme(for: theme))
        }
        .onAppear { proxyDraft = model.proxy.config }
        .onExitCommand {
            if dismissSettingsDialog() { return }
            requestCloseSettings()
        }
        .onReceive(NotificationCenter.default.publisher(for: .roshiCloseSettings)) { _ in
            if dismissSettingsDialog() { return }
            requestCloseSettings()
        }
    }

    private var settingsCard: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L10n.string("settings.title"))
                    .font(.system(size: 15, weight: .medium))
                Spacer()
                Button {
                    requestCloseSettings()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                }
                .buttonStyle(RoshiGhostIconButtonStyle())
                .keyboardShortcut(settingsDialogPresented ? nil : .cancelAction)
                .accessibilityLabel(L10n.string("common.close"))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            RoshiHairline()
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    settingsNavItem(.general, title: L10n.string("settings.general"), icon: "gearshape")
                    settingsNavItem(.proxy, title: L10n.string("settings.proxy"), icon: "network")
                    settingsNavItem(.providers, title: L10n.string("settings.providers"), icon: "server.rack")
                    settingsNavItem(.models, title: L10n.string("settings.models"), icon: "square.grid.2x2")
                    settingsNavItem(
                        .environments, title: L10n.string("settings.environments"), icon: "curlybraces")
                    Spacer(minLength: 0)
                }
                .padding(6)
                .frame(width: 156, alignment: .topLeading)
                ZStack {
                    mountedSettingsPage(.general) { general }
                    mountedSettingsPage(.proxy) { proxy }
                    mountedSettingsPage(.providers) { providers }
                    mountedSettingsPage(.environments) { environments }
                    mountedSettingsPage(.models) { models }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .overlay(alignment: .leading) {
                    RoshiHairline(axis: .vertical)
                }
            }
            if model.ui.settingsPage == .environments {
                RoshiHairline()
                HStack {
                    Spacer()
                    Button(L10n.string("common.close")) { requestCloseSettings() }
                        .buttonStyle(RoshiQuietButtonStyle())
                        .keyboardShortcut(settingsDialogPresented ? nil : .cancelAction)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .background(RoshiTheme.muted(colorScheme).opacity(0.15))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var settingsDialogPresented: Bool {
        confirmEnvironmentDiscard || confirmReset != nil || confirmEnvironmentDelete || confirmProviderDelete
    }

    @discardableResult
    private func dismissSettingsDialog() -> Bool {
        if confirmEnvironmentDiscard {
            cancelEnvironmentDiscard()
            return true
        }
        if confirmReset != nil {
            confirmReset = nil
            return true
        }
        if confirmEnvironmentDelete {
            confirmEnvironmentDelete = false
            pendingEnvironmentDeleteId = nil
            return true
        }
        if confirmProviderDelete {
            confirmProviderDelete = false
            return true
        }
        return false
    }

    @ViewBuilder
    private var settingsDialogOverlay: some View {
        if confirmEnvironmentDiscard {
            RoshiDialogScrim(onDismiss: cancelEnvironmentDiscard) {
                RoshiConfirmDialog(
                    title: L10n.string("environments.discardChanges"),
                    message: L10n.string("environments.unsavedChanges"),
                    confirmTitle: L10n.string("common.discard"),
                    onCancel: cancelEnvironmentDiscard,
                    onConfirm: finishEnvironmentDiscard
                )
            }
        } else if confirmReset != nil {
            RoshiDialogScrim(onDismiss: { confirmReset = nil }) {
                RoshiConfirmDialog(
                    title: resetPrompt == .all
                        ? L10n.string("settings.resetEntireApplicationQuestion")
                        : L10n.string("settings.resetProvidersQuestion"),
                    message: resetPrompt == .all
                        ? L10n.string("settings.resetEntireApplicationWarning")
                        : L10n.string("settings.resetProvidersWarning"),
                    confirmTitle: L10n.string("common.reset"),
                    onCancel: { confirmReset = nil },
                    onConfirm: {
                        let kind = resetPrompt
                        confirmReset = nil
                        Task {
                            if kind == .all {
                                await model.resetEntireApplication()
                            } else {
                                await model.resetProvidersOnly()
                            }
                        }
                    }
                )
            }
        } else if confirmEnvironmentDelete {
            RoshiDialogScrim(onDismiss: {
                confirmEnvironmentDelete = false
                pendingEnvironmentDeleteId = nil
            }) {
                RoshiConfirmDialog(
                    title: L10n.string("environments.deleteQuestion"),
                    message: L10n.string("environments.deleteWarning"),
                    confirmTitle: L10n.string("common.delete"),
                    onCancel: {
                        confirmEnvironmentDelete = false
                        pendingEnvironmentDeleteId = nil
                    },
                    onConfirm: {
                        confirmEnvironmentDelete = false
                        Task { await deleteEditingEnvironment() }
                    }
                )
            }
        } else if confirmProviderDelete, let provider = editingProvider {
            RoshiDialogScrim(onDismiss: { confirmProviderDelete = false }) {
                RoshiConfirmDialog(
                    title: L10n.string("providers.removeQuestion"),
                    message: L10n.string("providers.removeWarning", ["name": provider.name]),
                    confirmTitle: L10n.string("common.remove"),
                    onCancel: { confirmProviderDelete = false },
                    onConfirm: {
                        confirmProviderDelete = false
                        Task {
                            do {
                                try await model.providers.deleteProvider(provider.id)
                            } catch {
                                model.toasts.show(error.localizedDescription)
                            }
                        }
                    }
                )
            }
        }
    }

    private var editingProvider: ProviderConfig? {
        if newProvider != nil { return nil }
        let id = model.ui.settingsProviderId ?? model.providers.selectedProviderId
        return model.providers.providers.first { $0.id == id }
    }

    private func cancelEnvironmentDiscard() {
        confirmEnvironmentDiscard = false
        closeSettingsAfterDiscard = false
        pendingEnvironmentEditId = nil
    }

    private var general: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.string("settings.general")).font(.system(size: 15, weight: .medium))
                    Text(L10n.string("settings.configurePreferences"))
                        .font(.caption)
                        .roshiMuted()
                }
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.string("settings.darkMode")).font(.system(size: 13, weight: .medium))
                        Text(L10n.string("settings.darkModeDescription"))
                            .font(.caption)
                            .roshiMuted()
                    }
                    Spacer(minLength: 8)
                    Toggle(L10n.string("settings.darkMode"), isOn: darkModeBinding)
                        .labelsHidden()
                        .toggleStyle(RoshiSwitchToggleStyle())
                        .accessibilityLabel(L10n.string("settings.darkMode"))
                }
                .roshiCard()
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.string("settings.language")).font(.system(size: 13, weight: .medium))
                        Text(L10n.string("settings.languageDescription"))
                            .font(.caption)
                            .roshiMuted()
                    }
                    Spacer(minLength: 8)
                    RoshiSelect(
                        selection: languageBinding,
                        options: AppLanguage.allCases.map { ($0, $0.displayName) },
                        accessibilityLabel: L10n.string("settings.language")
                    )
                    .frame(width: 176)
                }
                .roshiCard()
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.string("settings.resetApplication")).font(.system(size: 13, weight: .medium))
                        Text(L10n.string("settings.resetApplicationDescription"))
                            .font(.caption)
                            .roshiMuted()
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 6) {
                        Button(L10n.string("common.reset"), role: .destructive) { presentReset(.all) }
                            .buttonStyle(RoshiQuietButtonStyle())
                        RoshiIconMenu(
                            systemName: "chevron.down",
                            accessibilityLabel: L10n.string("settings.moreResetOptions")
                        ) {
                            Button(L10n.string("settings.resetEntireApplication")) {
                                presentReset(.all)
                            }
                            Button(L10n.string("settings.resetProvidersOnly")) {
                                presentReset(.providers)
                            }
                        }
                        .help(L10n.string("settings.moreResetOptions"))
                    }
                }
                .roshiCard()
            }
            .padding(16)
        }
        .roshiScroll()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var proxy: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.string("settings.proxy")).font(.system(size: 15, weight: .medium))
                    Text(L10n.string("settings.proxyDescription"))
                        .font(.caption)
                        .roshiMuted()
                }
                proxyField(
                    "HTTP_PROXY", text: $proxyDraft.httpProxy, prompt: "http://proxy.example:8080",
                    help: L10n.string("settings.httpProxyDescription"))
                proxyField(
                    "HTTPS_PROXY", text: $proxyDraft.httpsProxy, prompt: "http://proxy.example:8080",
                    help: L10n.string("settings.httpsProxyDescription"))
                proxyField(
                    "NO_PROXY", text: $proxyDraft.noProxy, prompt: "localhost,127.0.0.1,.internal.example",
                    help: L10n.string("settings.noProxyDescription"))
                if let proxyError {
                    Text(proxyError).font(.caption).foregroundStyle(RoshiTheme.destructive(colorScheme))
                } else if proxySaved {
                    Text(L10n.string("settings.proxySaved")).font(.caption).roshiMuted()
                }
                Button(L10n.string(proxySaving ? "common.saving" : "settings.saveProxySettings")) { saveProxy() }
                    .buttonStyle(RoshiPrimaryButtonStyle())
                    .disabled(proxySaving)
            }
            .padding(16)
        }
        .roshiScroll()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: proxyDraft) { _, newValue in
            proxyError = nil
            if newValue != model.proxy.config { proxySaved = false }
        }
    }

    private func saveProxy() {
        if !ProxyConfig.isValidProxyURL(proxyDraft.httpProxy) {
            proxyError = L10n.string("settings.invalidProxyUrl", ["name": "HTTP_PROXY"])
            return
        }
        if !ProxyConfig.isValidProxyURL(proxyDraft.httpsProxy) {
            proxyError = L10n.string("settings.invalidProxyUrl", ["name": "HTTPS_PROXY"])
            return
        }
        proxySaving = true
        Task {
            do {
                try await model.proxy.save(proxyDraft)
                proxyDraft = model.proxy.config
                model.reloadCatalogSession()
                proxyError = nil
                proxySaved = true
            } catch {
                proxyError = L10n.string("settings.proxySaveFailed")
            }
            proxySaving = false
        }
    }

    private var providers: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.string(providerSettingsTitleKey)).font(.system(size: 15, weight: .medium))
                Text(L10n.string(providerSettingsDescriptionKey)).font(.caption).roshiMuted()
            }
            HStack {
                Button(L10n.string("common.exportJson")) {
                    if let file = try? providersExportFile(model.providers.providers) { model.export(file) }
                }
                .buttonStyle(RoshiQuietButtonStyle())
                Button(L10n.string("common.import")) { model.importProviders() }
                    .buttonStyle(RoshiQuietButtonStyle())
                Button(L10n.string("common.add")) {
                    if model.providers.providers.filter({ !$0.isBuiltIn }).count >= maxCustomProviders {
                        model.toasts.show(
                            L10n.string("providers.customLimit", ["count": String(maxCustomProviders)]))
                        return
                    }
                    newProvider = createCustomProviderTemplate()
                    providerFormEpoch += 1
                }
                .buttonStyle(RoshiPrimaryButtonStyle())
                .disabled(model.providers.providers.filter { !$0.isBuiltIn }.count >= maxCustomProviders)
                Spacer()
            }
            RoshiHSplitView(defaultLeading: 200, minLeading: 160, minTrailing: 240) {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(sortProvidersByName(model.providers.providers)) { provider in
                            let selected =
                                newProvider == nil
                                && provider.id
                                    == (model.ui.settingsProviderId ?? model.providers.selectedProviderId)
                            Button {
                                newProvider = nil
                                model.ui.settingsProviderId = provider.id
                                providerFormEpoch += 1
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(provider.name).font(.system(size: 13, weight: .medium))
                                        if !provider.isBuiltIn {
                                            Text(L10n.string("providers.custom"))
                                                .font(.caption)
                                                .roshiMuted()
                                        }
                                    }
                                    Text(providerConfigurationSummary(provider))
                                        .font(.caption)
                                        .roshiMuted()
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    selected
                                        ? RoshiTheme.sidebarAccent(colorScheme) : RoshiTheme.card(colorScheme),
                                    in: RoundedRectangle(cornerRadius: RoshiTheme.radius, style: .continuous)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: RoshiTheme.radius, style: .continuous)
                                        .stroke(RoshiTheme.border(colorScheme), lineWidth: 1)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                    .padding(.trailing, 8)
                }
                .roshiScroll()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } trailing: {
                if let draft = newProvider {
                    ProviderEditor(
                        model: model, provider: draft, isNew: true,
                        onCancel: {
                            newProvider = nil
                            providerFormEpoch += 1
                        },
                        onSaved: { id in
                            newProvider = nil
                            model.ui.settingsProviderId = id
                            providerFormEpoch += 1
                        },
                        onReset: { providerFormEpoch += 1 },
                        onRemove: { confirmProviderDelete = true }
                    )
                    .id("new-\(providerFormEpoch)")
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                } else if let id = model.ui.settingsProviderId ?? model.providers.selectedProviderId,
                    let provider = model.providers.providers.first(where: { $0.id == id })
                {
                    ProviderEditor(
                        model: model, provider: provider,
                        onCancel: { providerFormEpoch += 1 },
                        onSaved: { _ in providerFormEpoch += 1 },
                        onReset: { providerFormEpoch += 1 },
                        onRemove: { confirmProviderDelete = true }
                    )
                    .id("\(provider.id)-\(providerFormEpoch)")
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var providerSettingsTitleKey: String {
        if newProvider != nil { return "providers.addCustom" }
        if model.providers.providers.isEmpty { return "settings.providers" }
        return "providers.editTitle"
    }

    private var providerSettingsDescriptionKey: String {
        if newProvider != nil { return "providers.addDescription" }
        if model.providers.providers.isEmpty { return "providers.listDescription" }
        return "providers.editDescription"
    }

    private var environments: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.string("settings.environments")).font(.system(size: 15, weight: .medium))
                    Text(L10n.string("environments.description")).font(.caption).roshiMuted()
                }
                Spacer()
                Button(L10n.string("common.add")) {
                    Task { await addEnvironment() }
                }
                .buttonStyle(RoshiPrimaryButtonStyle())
            }
            if model.environments.environments.isEmpty {
                Text(L10n.string("environments.empty")).font(.system(size: 15, weight: .medium))
                Text(L10n.string("environments.createHint")).roshiMuted()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(model.environments.environments) { environment in
                            if editingEnvironmentId == environment.id {
                                EnvironmentEditor(
                                    name: $environmentName, variables: $environmentVariables,
                                    onAddVariable: {
                                        environmentVariables.append(EnvironmentVariable(key: "", value: ""))
                                    },
                                    onRemoveVariable: { id in
                                        environmentVariables.removeAll { $0.id == id }
                                        if environmentVariables.isEmpty {
                                            environmentVariables = [EnvironmentVariable(key: "", value: "")]
                                        }
                                    },
                                    onSave: { Task { await saveEnvironment(environment.id) } },
                                    onCancel: { requestEnvironmentCancel() },
                                    onDelete: { confirmDeleteEnvironment(environment.id) }
                                )
                            } else {
                                environmentCard(environment)
                            }
                        }
                    }
                }
                .roshiScroll()
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @State private var confirmEnvironmentDelete = false
    @State private var pendingEnvironmentDeleteId: String?

    private var models: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.string("settings.models")).font(.system(size: 15, weight: .medium))
                Text(L10n.string("models.description")).font(.caption).roshiMuted()
            }
            HStack {
                ClearableSearchField(title: L10n.string("models.search"), text: $model.modelMarketSearch)
                Toggle(L10n.string("models.addedOnly"), isOn: $model.modelMarketAddedOnly)
                    .toggleStyle(RoshiCheckboxToggleStyle())
                Button(
                    model.catalog.status == .loading
                        ? L10n.string("models.refreshing") : L10n.string("models.refreshCatalog")
                ) { Task { await model.refreshCatalog() } }
                .buttonStyle(RoshiQuietButtonStyle())
                .disabled(model.catalog.status == .loading)
                if model.catalog.status == .loading { ProgressView() }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    providerChip(id: nil, title: L10n.string("common.all"))
                    ForEach(sortProvidersByName(model.providers.providers)) { provider in
                        providerChip(id: provider.id, title: provider.name)
                    }
                }
            }
            if model.catalog.status == .loading, model.catalog.models.isEmpty, !model.modelMarketAddedOnly {
                Text(L10n.string("models.loadingCatalog")).font(.caption).roshiMuted()
            }
            if model.catalog.status == .error, !model.modelMarketAddedOnly {
                HStack {
                    Text(
                        L10n.string(
                            "models.loadFailed",
                            ["error": model.catalog.error.map { ": \($0)" } ?? "."])
                    )
                    .font(.caption)
                    .foregroundStyle(RoshiTheme.destructive(colorScheme))
                    Spacer()
                    Button(L10n.string("common.retry")) { Task { await model.refreshCatalog() } }
                        .buttonStyle(RoshiQuietButtonStyle())
                }
            }
            if marketProviders.isEmpty {
                Text(L10n.string("models.noProvidersConfigured")).roshiMuted()
            }
            List {
                ForEach(marketProviders) { provider in
                    Section {
                        let items = marketModels(for: provider)
                        if items.isEmpty {
                            Text(marketEmptyLabel(for: provider))
                                .roshiMuted()
                        }
                        ForEach(items) { item in
                            marketRow(provider: provider, item: item)
                        }
                    } header: {
                        HStack {
                            Text(provider.name)
                            if !provider.isBuiltIn {
                                Text(L10n.string("providers.custom")).roshiMuted()
                            }
                            Spacer()
                            Text(
                                L10n.string(
                                    "models.addedCount",
                                    [
                                        "picked": String(provider.models.count),
                                        "total": String(
                                            provider.isBuiltIn
                                                ? model.catalog.models(forProvider: provider.name).count
                                                : provider.models.count),
                                    ])
                            )
                            .font(.caption)
                            .roshiMuted()
                            if !provider.isBuiltIn {
                                Button(L10n.string("providers.edit")) {
                                    model.ui.openProviderSettings(providerId: provider.id)
                                }
                                .buttonStyle(RoshiQuietButtonStyle())
                            }
                        }
                    }
                }
            }
            .roshiPlainList()
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func providerChip(id: String?, title: String) -> some View {
        let selected = model.ui.settingsModelsProviderId == id
        return Button(title) { model.ui.settingsModelsProviderId = id }
            .buttonStyle(RoshiQuietButtonStyle())
            .opacity(selected ? 1 : 0.7)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func marketRow(provider: ProviderConfig, item: ProviderModel) -> some View {
        let capabilities = marketModelCapabilities(provider: provider, model: item)
        let added = provider.models.contains(where: { $0.id == item.id })
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName.isEmpty ? item.id : item.displayName)
                Text(item.id).font(.caption).roshiMuted()
                HStack(spacing: 4) {
                    if let context = formatContextTokens(capabilities.tokenLimits?.context) {
                        Text(L10n.string("models.contextTokens", ["value": context]))
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(RoshiTheme.muted(colorScheme), in: Capsule())
                    }
                    ForEach(capabilities.inputModalities, id: \.self) { modality in
                        if let key = marketModalityLabelKey(modality) {
                            Text(L10n.string(key)).font(.caption2).roshiMuted()
                        }
                    }
                }
            }
            Spacer()
            if added, !provider.isBuiltIn {
                Button {
                    Task {
                        try? await model.providers.removeModel(providerId: provider.id, modelId: item.id)
                    }
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.plain)
                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                .help(L10n.string("providers.removeModel"))
                .accessibilityLabel(
                    L10n.string(
                        "models.removeModelNamed",
                        ["name": item.displayName.isEmpty ? item.id : item.displayName])
                )
            } else if added {
                Button(L10n.string("models.added")) {
                    Task {
                        try? await model.providers.removeModel(providerId: provider.id, modelId: item.id)
                    }
                }
                .buttonStyle(RoshiQuietButtonStyle())
                .accessibilityLabel(
                    L10n.string(
                        "models.removeModelNamed",
                        ["name": item.displayName.isEmpty ? item.id : item.displayName])
                )
            } else if provider.isBuiltIn {
                Button(L10n.string("common.add")) {
                    Task { try? await model.providers.addModel(providerId: provider.id, model: item) }
                }
                .buttonStyle(RoshiQuietButtonStyle())
                .accessibilityLabel(
                    L10n.string(
                        "models.addModelNamed", ["name": item.displayName.isEmpty ? item.id : item.displayName]))
            }
        }
    }

    private var marketProviders: [ProviderConfig] {
        let sorted = sortProvidersByName(model.providers.providers)
        guard let id = model.ui.settingsModelsProviderId else { return sorted }
        return sorted.filter { $0.id == id }
    }

    private func marketModels(for provider: ProviderConfig) -> [ProviderModel] {
        RoshiKit.marketModels(
            provider: provider, catalog: model.catalog.models(forProvider: provider.name),
            addedOnly: model.modelMarketAddedOnly, query: model.modelMarketSearch)
    }

    private func marketEmptyLabel(for provider: ProviderConfig) -> String {
        if model.modelMarketAddedOnly, provider.isBuiltIn {
            return provider.models.isEmpty
                ? L10n.string("models.noModelsAdded") : L10n.string("models.noAddedModelsMatch")
        }
        if provider.isBuiltIn, model.catalog.models(forProvider: provider.name).isEmpty {
            return L10n.string("models.noCatalogModels")
        }
        if !provider.isBuiltIn, provider.models.isEmpty { return L10n.string("models.noModelsDefined") }
        return L10n.string("models.noModelsMatch")
    }

    private var environmentEditorDirty: Bool {
        guard let id = editingEnvironmentId,
            let environment = model.environments.environments.first(where: { $0.id == id })
        else { return false }
        return environmentDraftIsDirty(
            original: environment, name: environmentName, variables: environmentVariables)
    }

    private func proxyField(_ title: String, text: Binding<String>, prompt: String, help: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12, weight: .medium))
            TextField(title, text: text, prompt: Text(prompt))
                .textFieldStyle(.plain)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .roshiField()
            Text(help)
                .font(.caption)
                .roshiMuted()
        }
    }

    private func settingsNavItem(_ page: SettingsPage, title: String, icon: String) -> some View {
        let selected = model.ui.settingsPage == page
        return Button {
            model.ui.settingsPage = page
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .foregroundStyle(
                selected ? RoshiTheme.foreground(colorScheme) : RoshiTheme.mutedForeground(colorScheme)
            )
            .background(
                selected ? RoshiTheme.muted(colorScheme).opacity(0.5) : Color.clear,
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func mountedSettingsPage<Content: View>(
        _ page: SettingsPage, @ViewBuilder content: () -> Content
    ) -> some View {
        let selected = model.ui.settingsPage == page
        return content()
            .opacity(selected ? 1 : 0)
            .allowsHitTesting(selected)
            .accessibilityHidden(!selected)
            .disabled(!selected)
    }

    private func requestCloseSettings() {
        if dismissSettingsDialog() { return }
        if environmentEditorDirty {
            closeSettingsAfterDiscard = true
            confirmEnvironmentDiscard = true
            return
        }
        closeSettings()
    }

    private func closeSettings() {
        model.ui.setSettingsOpen(false)
    }

    private func finishEnvironmentDiscard() {
        confirmEnvironmentDiscard = false
        if let pendingEnvironmentEditId,
            let environment = model.environments.environments.first(where: { $0.id == pendingEnvironmentEditId })
        {
            self.pendingEnvironmentEditId = nil
            beginEnvironmentEdit(environment)
        } else {
            pendingEnvironmentEditId = nil
            editingEnvironmentId = nil
        }
        if closeSettingsAfterDiscard {
            closeSettingsAfterDiscard = false
            closeSettings()
        }
    }

    private func beginEnvironmentEdit(_ environment: RoshiKit.Environment) {
        editingEnvironmentId = environment.id
        environmentName = environment.name
        environmentVariables =
            environment.variables.isEmpty
            ? [EnvironmentVariable(key: "", value: "")] : environment.variables
    }

    private func requestEnvironmentEdit(_ environment: RoshiKit.Environment) {
        if environmentEditorDirty, editingEnvironmentId != environment.id {
            pendingEnvironmentEditId = environment.id
            confirmEnvironmentDiscard = true
            return
        }
        beginEnvironmentEdit(environment)
    }

    private func requestEnvironmentCancel() {
        if environmentEditorDirty {
            closeSettingsAfterDiscard = false
            pendingEnvironmentEditId = nil
            confirmEnvironmentDiscard = true
            return
        }
        editingEnvironmentId = nil
    }

    private func addEnvironment() async {
        do {
            let environment = try await model.environments.addEnvironment(name: L10n.string("environments.new"))
            model.environments.selectEnvironment(environment.id)
            beginEnvironmentEdit(environment)
        } catch {
            model.toasts.show(error.localizedDescription)
        }
    }

    private func saveEnvironment(_ id: String) async {
        do {
            try await model.environments.updateEnvironment(
                id, name: environmentName, variables: environmentVariables)
            editingEnvironmentId = nil
            model.toasts.show(L10n.string("environments.saved"))
        } catch {
            model.toasts.show(error.localizedDescription)
        }
    }

    private func confirmDeleteEnvironment(_ id: String) {
        pendingEnvironmentDeleteId = id
        confirmEnvironmentDelete = true
    }

    private func deleteEditingEnvironment() async {
        guard let id = pendingEnvironmentDeleteId else { return }
        pendingEnvironmentDeleteId = nil
        do {
            try await model.environments.deleteEnvironment(id)
            if editingEnvironmentId == id { editingEnvironmentId = nil }
            model.toasts.show(L10n.string("environments.deleted"))
        } catch {
            model.toasts.show(error.localizedDescription)
        }
    }

    private func environmentCard(_ environment: RoshiKit.Environment) -> some View {
        let count = environment.variables.filter { !$0.key.isEmpty }.count
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(environment.name).font(.system(size: 13, weight: .medium))
                Text(
                    count == 0
                        ? L10n.string("environments.noVariables")
                        : L10n.string(
                            count == 1
                                ? "environments.variableCountSingular" : "environments.variableCount",
                            ["count": String(count)])
                )
                .font(.caption)
                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
            }
            Spacer()
            Button {
                requestEnvironmentEdit(environment)
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)
            .help(L10n.string("environments.edit"))
            .accessibilityLabel(L10n.string("environments.edit"))
            Button {
                confirmDeleteEnvironment(environment.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)
            .help(L10n.string("environments.delete"))
            .accessibilityLabel(L10n.string("environments.delete"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoshiTheme.muted(colorScheme).opacity(colorScheme == .dark ? 0.35 : 0.45),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(RoshiTheme.border(colorScheme), lineWidth: 1)
        }
    }

    private enum ResetKind { case all, providers }

    private func presentReset(_ kind: ResetKind) {
        resetPrompt = kind
        confirmReset = kind
    }

    private var darkModeBinding: Binding<Bool> {
        Binding(
            get: { model.theme.theme == .dark },
            set: { model.theme.setTheme($0 ? .dark : .light) })
    }

    private var languageBinding: Binding<AppLanguage> {
        Binding(get: { model.language.language }, set: { model.language.setLanguage($0) })
    }

}

struct ProviderEditor: View {
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @Bindable var model: AppModel
    var provider: ProviderConfig
    var isNew = false
    var onCancel: (() -> Void)?
    var onSaved: ((String) -> Void)?
    var onReset: (() -> Void)?
    var onRemove: (() -> Void)?
    @State private var apiKey = ""
    @State private var baseUrl = ""
    @State private var name = ""
    @State private var type: ProviderType = .openAICompatible
    @State private var providerProtocol: ProviderProtocol = .openAICompatibleChat
    @State private var authType: ProviderAuthType = .bearer
    @State private var headerName = ""
    @State private var chatEndpoint = ""
    @State private var responsesEndpoint = ""
    @State private var headers: [HeaderEntry] = [HeaderEntry()]
    @State private var modelDrafts: [ProviderModelDraft] = []
    @State private var showAdvanced = false
    @State private var revealApiKey = false
    @State private var resettingProvider = false
    @FocusState private var apiKeyFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                providerField(
                    L10n.string("common.name"), text: $name, prompt: L10n.string("providers.namePlaceholder"),
                    disabled: provider.isBuiltIn)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.string("providers.type")).font(.system(size: 12, weight: .medium))
                    RoshiSelect(
                        selection: $type,
                        options: [
                            (.openAICompatible, L10n.string("providers.typeOpenaiCompatible")),
                            (.anthropic, L10n.string("providers.typeAnthropic")),
                            (.googleGemini, L10n.string("providers.typeGoogleGemini")),
                        ],
                        accessibilityLabel: L10n.string("providers.type")
                    )
                    .disabled(provider.isBuiltIn)
                }
                .onChange(of: type) { _, next in
                    providerProtocol = defaultProtocol(for: next, providerName: name)
                }
                providerField(
                    L10n.string("providers.baseUrl"), text: $baseUrl, prompt: "https://api.openai.com/v1")
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.string("providers.apiKey")).font(.system(size: 12, weight: .medium))
                    ZStack(alignment: .trailing) {
                        Group {
                            if revealApiKey {
                                TextField(L10n.string("providers.apiKey"), text: $apiKey, prompt: Text("sk-..."))
                                    .focused($apiKeyFocused)
                            } else {
                                SecureField(
                                    L10n.string("providers.apiKey"), text: $apiKey, prompt: Text("sk-...")
                                )
                                .focused($apiKeyFocused)
                            }
                        }
                        .textFieldStyle(.plain)
                        .padding(.leading, 8)
                        .padding(.vertical, 5)
                        .padding(.trailing, 30)
                        .roshiField()
                        Button {
                            revealApiKey.toggle()
                        } label: {
                            Image(systemName: revealApiKey ? "eye.slash" : "eye")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                        }
                        .buttonStyle(RoshiGhostIconButtonStyle())
                        .help(L10n.string(revealApiKey ? "common.hidePassword" : "common.showPassword"))
                        .accessibilityLabel(
                            L10n.string(revealApiKey ? "common.hidePassword" : "common.showPassword"))
                    }
                    Text(L10n.string("providers.apiKeyStoredLocally"))
                        .font(.caption)
                        .roshiMuted()
                }
                if !provider.isBuiltIn {
                    Text(L10n.string("providers.models")).font(.system(size: 12, weight: .medium))
                    ForEach(Array(modelDrafts.enumerated()), id: \.element.id) { index, draft in
                        HStack {
                            TextField(
                                L10n.string("providers.modelId", ["index": String(index + 1)]),
                                text: $modelDrafts[index].modelId, prompt: Text("model-id")
                            )
                            .roshiInput()
                            TextField(
                                L10n.string("providers.displayName"), text: $modelDrafts[index].displayName
                            )
                            .roshiInput()
                            if modelDrafts.count > 1 {
                                Button(role: .destructive) {
                                    modelDrafts.removeAll { $0.id == draft.id }
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                                .help(L10n.string("providers.removeModel"))
                                .accessibilityLabel(L10n.string("providers.removeModel"))
                            }
                        }
                    }
                    Button(L10n.string("providers.addModel")) {
                        modelDrafts.append(ProviderModelDraft())
                    }
                    .buttonStyle(RoshiQuietButtonStyle())
                }
                Button(L10n.string("providers.manageModels")) {
                    model.ui.openModelMarket(providerId: provider.id)
                }
                .buttonStyle(RoshiQuietButtonStyle())
                .disabled(isNew)
                Button(L10n.string("providers.advancedSettings")) { showAdvanced.toggle() }
                    .buttonStyle(RoshiQuietButtonStyle())
                Text(L10n.string("providers.advancedSettingsDescription"))
                    .font(.caption)
                    .roshiMuted()
                if showAdvanced {
                    if type == .openAICompatible {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L10n.string("providers.protocol")).font(.system(size: 12, weight: .medium))
                            RoshiSelect(
                                selection: $providerProtocol,
                                options: [
                                    (
                                        .openAICompatibleChat,
                                        L10n.string("providers.protocolChatCompletions")
                                    ),
                                    (
                                        .openAIChatCompletions,
                                        L10n.string("providers.protocolChatCompletionsOpenai")
                                    ),
                                    (.openAIResponses, L10n.string("providers.protocolResponsesApi")),
                                ],
                                accessibilityLabel: L10n.string("providers.protocol")
                            )
                            .disabled(provider.isBuiltIn)
                        }
                        if providerProtocol == .openAIChatCompletions {
                            Text(L10n.string("providers.protocolOpenaiHint"))
                                .font(.caption)
                                .roshiMuted()
                        } else if providerProtocol == .openAIResponses {
                            Text(L10n.string("providers.protocolResponsesHint"))
                                .font(.caption)
                                .roshiMuted()
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.string("providers.authType")).font(.system(size: 12, weight: .medium))
                        RoshiSelect(
                            selection: $authType,
                            options: [
                                (.bearer, L10n.string("providers.authBearerToken")),
                                (.apiKeyHeader, L10n.string("providers.authApiKeyHeader")),
                                (.queryParam, L10n.string("providers.authQueryParameter")),
                                (.none, L10n.string("providers.authNone")),
                            ],
                            accessibilityLabel: L10n.string("providers.authType")
                        )
                        .disabled(provider.isBuiltIn)
                    }
                    if authType == .apiKeyHeader {
                        providerField(
                            L10n.string("providers.headerName"), text: $headerName, prompt: "x-api-key")
                    }
                    if providerProtocol != .openAIResponses {
                        providerField(
                            L10n.string("providers.chatEndpoint"), text: $chatEndpoint,
                            prompt: "/chat/completions")
                    }
                    if type == .openAICompatible,
                        providerProtocol == .openAIResponses || providerProtocol == .openAIChatCompletions
                    {
                        providerField(
                            L10n.string("providers.responsesEndpoint"), text: $responsesEndpoint,
                            prompt: "/responses")
                    }
                    Text(L10n.string("providers.customHeaders")).font(.system(size: 12, weight: .medium))
                    ForEach(Array(headers.enumerated()), id: \.element.id) { index, _ in
                        HStack {
                            TextField(
                                L10n.string("request.customHeaderName"), text: $headers[index].key,
                                prompt: Text("x-custom-header")
                            )
                            .roshiInput()
                            .accessibilityLabel(L10n.string("request.customHeaderName"))
                            TextField(
                                L10n.string("request.customHeaderValue"), text: $headers[index].value,
                                prompt: Text("header-value")
                            )
                            .roshiInput()
                            .accessibilityLabel(L10n.string("request.customHeaderValue"))
                            Button(role: .destructive) {
                                headers.remove(at: index)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                            .help(L10n.string("request.removeHeader"))
                            .accessibilityLabel(L10n.string("request.removeHeader"))
                        }
                    }
                    Button(L10n.string("request.addHeader")) { headers.append(HeaderEntry()) }
                        .buttonStyle(RoshiQuietButtonStyle())
                }
                HStack {
                    Button(L10n.string("common.cancel")) { onCancel?() }
                        .buttonStyle(RoshiQuietButtonStyle())
                    Button(isNew ? L10n.string("request.addProvider") : L10n.string("common.update")) {
                        Task { await saveProvider() }
                    }
                    .buttonStyle(RoshiPrimaryButtonStyle())
                    .disabled(
                        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || baseUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if !provider.isBuiltIn, !isNew {
                    Button(L10n.string("providers.remove"), role: .destructive) {
                        onRemove?()
                    }
                    .buttonStyle(RoshiQuietButtonStyle())
                } else if provider.isBuiltIn {
                    Button(
                        L10n.string(resettingProvider ? "providers.resetting" : "providers.resetToDefault")
                    ) {
                        resettingProvider = true
                        Task {
                            do {
                                try await model.providers.resetProvider(provider.id)
                                onReset?()
                            } catch {
                                model.toasts.show(error.localizedDescription)
                            }
                            resettingProvider = false
                        }
                    }
                    .buttonStyle(RoshiQuietButtonStyle())
                    .disabled(resettingProvider)
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .onAppear {
            name = provider.name
            baseUrl = provider.baseUrl
            apiKey = provider.apiKey
            type = provider.type
            providerProtocol = resolveProviderProtocol(provider)
            authType = provider.auth.type
            headerName = provider.auth.headerName ?? ""
            chatEndpoint = provider.endpoints.chat
            responsesEndpoint = provider.endpoints.responses ?? ""
            headers = recordToHeaders(provider.customHeaders ?? OrderedHeaders())
            modelDrafts = provider.models.map {
                ProviderModelDraft(modelId: $0.id, displayName: $0.displayName)
            }
            if modelDrafts.isEmpty { modelDrafts = [ProviderModelDraft()] }
            if model.ui.settingsProviderFocusApiKey { apiKeyFocused = true }
            showAdvanced = revealsAdvancedSettings(provider)
        }
        .roshiScroll()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding()
    }

    private func providerField(
        _ title: String, text: Binding<String>, prompt: String, disabled: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12, weight: .medium))
            TextField(title, text: text, prompt: Text(prompt))
                .roshiInput()
                .disabled(disabled)
                .accessibilityLabel(title)
        }
    }

    private func saveProvider() async {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !baseUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }
        do {
            if isNew {
                var draft = provider
                applyDraft(to: &draft)
                let created = try await model.providers.addProvider(draft)
                try await model.providers.selectProvider(created.id)
                onSaved?(created.id)
            } else {
                try await model.providers.updateProvider(provider.id) { applyDraft(to: &$0) }
                onSaved?(provider.id)
            }
        } catch {
            model.toasts.show(
                error.localizedDescription == "MAX_CUSTOM_PROVIDERS"
                    ? L10n.string("providers.customLimit", ["count": String(maxCustomProviders)])
                    : error.localizedDescription)
        }
    }

    private func applyDraft(to provider: inout ProviderConfig) {
        provider.name = name
        provider.type = type
        provider.protocol = type == .openAICompatible ? providerProtocol : defaultProtocol(for: type)
        provider.baseUrl = baseUrl
        provider.apiKey = apiKey
        provider.auth = ProviderAuth(type: authType, headerName: headerName.isEmpty ? nil : headerName)
        provider.endpoints = ProviderEndpoints(
            chat: chatEndpoint, responses: responsesEndpoint.isEmpty ? nil : responsesEndpoint)
        provider.customHeaders = headersToRecord(headers)
        if !provider.isBuiltIn {
            provider.models = preservedCustomModels(
                drafts: modelDrafts.map { (id: $0.modelId, displayName: $0.displayName) },
                existing: provider.models)
        }
    }
}

private struct ProviderModelDraft: Identifiable {
    var id = UUID()
    var modelId = ""
    var displayName = ""
}

struct EnvironmentEditor: View {
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @Binding var name: String
    @Binding var variables: [EnvironmentVariable]
    var onAddVariable: () -> Void
    var onRemoveVariable: (String) -> Void
    var onSave: () -> Void
    var onCancel: () -> Void
    var onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading) {
            TextField(L10n.string("common.name"), text: $name)
                .roshiInput()
            ForEach(Array(variables.enumerated()), id: \.element.id) { index, variable in
                HStack {
                    TextField(
                        L10n.string("environments.key"), text: $variables[index].key,
                        prompt: Text(L10n.string("common.name"))
                    )
                    .roshiInput()
                    .frame(minWidth: 160, maxWidth: .infinity)
                    .accessibilityLabel(L10n.string("environments.variableKey"))
                    TextField(
                        L10n.string("common.value"), text: $variables[index].value,
                        prompt: Text(L10n.string("common.value"))
                    )
                    .roshiInput()
                    .frame(minWidth: 160, maxWidth: .infinity)
                    Button(role: .destructive) {
                        onRemoveVariable(variable.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                    .help(L10n.string("environments.removeVariable"))
                    .accessibilityLabel(L10n.string("environments.removeVariable"))
                }
                .frame(maxWidth: .infinity)
            }
            HStack {
                Button(L10n.string("environments.variable")) { onAddVariable() }
                    .buttonStyle(RoshiQuietButtonStyle())
                Spacer()
                Button(L10n.string("common.cancel")) { onCancel() }
                    .buttonStyle(RoshiQuietButtonStyle())
                Button(L10n.string("common.save")) { onSave() }
                    .buttonStyle(RoshiPrimaryButtonStyle())
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button(L10n.string("environments.delete"), role: .destructive) { onDelete() }
                    .buttonStyle(RoshiQuietButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private func revealsAdvancedSettings(_ provider: ProviderConfig) -> Bool {
    if !(provider.customHeaders?.isEmpty ?? true) { return true }
    if let builtin = builtinProviders.first(where: { $0.name == provider.name && provider.isBuiltIn }) {
        return resolveProviderProtocol(provider) != builtin.protocol || provider.auth != builtin.auth
            || provider.endpoints != builtin.endpoints || provider.baseUrl != builtin.baseUrl
    }
    return resolveProviderProtocol(provider) != defaultProtocol(for: provider.type, providerName: provider.name)
        || provider.auth.type != .bearer || provider.endpoints.chat != "/chat/completions"
        || provider.endpoints.responses != nil
}
