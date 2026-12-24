import RoshiKit
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    @SwiftUI.Environment(\.dismiss) private var dismiss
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

    var body: some View {
        VStack(spacing: 0) {
            Text(L10n.string("settings.title"))
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
            Picker("", selection: $model.ui.settingsPage) {
                Text(L10n.string("settings.general")).tag(SettingsPage.general)
                Text(L10n.string("settings.proxy")).tag(SettingsPage.proxy)
                Text(L10n.string("settings.providers")).tag(SettingsPage.providers)
                Text(L10n.string("settings.environments")).tag(SettingsPage.environments)
                Text(L10n.string("settings.models")).tag(SettingsPage.models)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 12)
            ZStack {
                mountedSettingsPage(.general) { general }
                mountedSettingsPage(.proxy) { proxy }
                mountedSettingsPage(.providers) { providers }
                mountedSettingsPage(.environments) { environments }
                mountedSettingsPage(.models) { models }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            Divider()
            HStack {
                Spacer()
                Button(L10n.string("common.close")) { requestCloseSettings() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottom) {
            ToastBanner(store: model.toasts)
        }
        .interactiveDismissDisabled(environmentEditorDirty)
        .onAppear { proxyDraft = model.proxy.config }
        .confirmationDialog(
            L10n.string("environments.discardChanges"),
            isPresented: $confirmEnvironmentDiscard,
            titleVisibility: .visible
        ) {
            Button(L10n.string("common.discard"), role: .destructive) { finishEnvironmentDiscard() }
            Button(L10n.string("common.cancel"), role: .cancel) {
                closeSettingsAfterDiscard = false
                pendingEnvironmentEditId = nil
            }
        } message: {
            Text(L10n.string("environments.unsavedChanges"))
        }
        .confirmationDialog(
            resetPrompt == .all
                ? L10n.string("settings.resetEntireApplicationQuestion")
                : L10n.string("settings.resetProvidersQuestion"),
            isPresented: Binding(
                get: { confirmReset != nil },
                set: { if !$0 { confirmReset = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(L10n.string("common.reset"), role: .destructive) {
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
            Button(L10n.string("common.cancel"), role: .cancel) { confirmReset = nil }
        } message: {
            Text(
                resetPrompt == .all
                    ? L10n.string("settings.resetEntireApplicationWarning")
                    : L10n.string("settings.resetProvidersWarning"))
        }
    }

    private var general: some View {
        Form {
            Section {
                Text(L10n.string("settings.configurePreferences"))
                    .foregroundStyle(.secondary)
            }
            Toggle(L10n.string("settings.darkMode"), isOn: darkModeBinding)
            Text(L10n.string("settings.darkModeDescription"))
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker(L10n.string("settings.language"), selection: languageBinding) {
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Text(language.displayName).tag(language)
                }
            }
            Text(L10n.string("settings.languageDescription"))
                .font(.caption)
                .foregroundStyle(.secondary)
            Section {
                Text(L10n.string("settings.resetApplicationDescription"))
                    .foregroundStyle(.secondary)
                HStack(spacing: 0) {
                    Button(L10n.string("common.reset"), role: .destructive) { presentReset(.all) }
                    Menu {
                        Button(L10n.string("settings.resetEntireApplication"), role: .destructive) {
                            presentReset(.all)
                        }
                        Button(L10n.string("settings.resetProvidersOnly"), role: .destructive) {
                            presentReset(.providers)
                        }
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .menuIndicator(.hidden)
                    .accessibilityLabel(L10n.string("settings.moreResetOptions"))
                    .help(L10n.string("settings.moreResetOptions"))
                }
            } header: {
                Text(L10n.string("settings.resetApplication"))
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var proxy: some View {
        Form {
            Text(L10n.string("settings.proxyDescription"))
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("HTTP_PROXY", text: $proxyDraft.httpProxy, prompt: Text("http://proxy.example:8080"))
            Text(L10n.string("settings.httpProxyDescription"))
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("HTTPS_PROXY", text: $proxyDraft.httpsProxy, prompt: Text("http://proxy.example:8080"))
            Text(L10n.string("settings.httpsProxyDescription"))
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField(
                "NO_PROXY", text: $proxyDraft.noProxy, prompt: Text("localhost,127.0.0.1,.internal.example"))
            Text(L10n.string("settings.noProxyDescription"))
                .font(.caption)
                .foregroundStyle(.secondary)
            if let proxyError {
                Text(proxyError).font(.caption).foregroundStyle(.red)
            } else if proxySaved {
                Text(L10n.string("settings.proxySaved")).font(.caption).foregroundStyle(.secondary)
            }
            Button(L10n.string(proxySaving ? "common.saving" : "settings.saveProxySettings")) { saveProxy() }
                .disabled(proxySaving)
        }
        .formStyle(.grouped)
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
                Text(L10n.string(providerSettingsTitleKey)).font(.headline)
                Text(L10n.string(providerSettingsDescriptionKey)).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button(L10n.string("common.exportJson")) {
                    if let file = try? providersExportFile(model.providers.providers) { model.export(file) }
                }
                Button(L10n.string("common.import")) { model.importProviders() }
                Button(L10n.string("common.add")) {
                    if model.providers.providers.filter({ !$0.isBuiltIn }).count >= maxCustomProviders {
                        model.toasts.show(
                            L10n.string("providers.customLimit", ["count": String(maxCustomProviders)]))
                        return
                    }
                    newProvider = createCustomProviderTemplate()
                    providerFormEpoch += 1
                }
                .disabled(model.providers.providers.filter { !$0.isBuiltIn }.count >= maxCustomProviders)
                Spacer()
            }
            HSplitView {
                List(sortProvidersByName(model.providers.providers)) { provider in
                    Button {
                        newProvider = nil
                        model.ui.settingsProviderId = provider.id
                        providerFormEpoch += 1
                    } label: {
                        VStack(alignment: .leading) {
                            HStack(spacing: 6) {
                                Text(provider.name)
                                if !provider.isBuiltIn {
                                    Text(L10n.string("providers.custom")).foregroundStyle(.secondary)
                                }
                            }
                            Text(providerConfigurationSummary(provider))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
                .frame(minWidth: 180, maxHeight: .infinity, alignment: .top)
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
                        onReset: { providerFormEpoch += 1 }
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
                        onReset: { providerFormEpoch += 1 }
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
                    Text(L10n.string("settings.environments")).font(.headline)
                    Text(L10n.string("environments.description")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(L10n.string("common.add")) {
                    Task { await addEnvironment() }
                }
            }
            if model.environments.environments.isEmpty {
                Text(L10n.string("environments.empty")).font(.headline)
                Text(L10n.string("environments.createHint")).foregroundStyle(.secondary)
            } else {
                List(model.environments.environments) { environment in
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
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .confirmationDialog(
            L10n.string("environments.deleteQuestion"), isPresented: $confirmEnvironmentDelete,
            titleVisibility: .visible
        ) {
            Button(L10n.string("common.delete"), role: .destructive) {
                Task { await deleteEditingEnvironment() }
            }
            Button(L10n.string("common.cancel"), role: .cancel) { pendingEnvironmentDeleteId = nil }
        } message: {
            Text(L10n.string("environments.deleteWarning"))
        }
    }

    @State private var confirmEnvironmentDelete = false
    @State private var pendingEnvironmentDeleteId: String?

    private var models: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.string("settings.models")).font(.headline)
                Text(L10n.string("models.description")).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                ClearableSearchField(title: L10n.string("models.search"), text: $model.modelMarketSearch)
                Toggle(L10n.string("models.addedOnly"), isOn: $model.modelMarketAddedOnly)
                Button(
                    model.catalog.status == .loading
                        ? L10n.string("models.refreshing") : L10n.string("models.refreshCatalog")
                ) { Task { await model.refreshCatalog() } }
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
                Text(L10n.string("models.loadingCatalog")).font(.caption).foregroundStyle(.secondary)
            }
            if model.catalog.status == .error, !model.modelMarketAddedOnly {
                HStack {
                    Text(
                        L10n.string(
                            "models.loadFailed",
                            ["error": model.catalog.error.map { ": \($0)" } ?? "."])
                    )
                    .font(.caption)
                    .foregroundStyle(.red)
                    Spacer()
                    Button(L10n.string("common.retry")) { Task { await model.refreshCatalog() } }
                }
            }
            if marketProviders.isEmpty {
                Text(L10n.string("models.noProvidersConfigured")).foregroundStyle(.secondary)
            }
            List {
                ForEach(marketProviders) { provider in
                    Section {
                        let items = marketModels(for: provider)
                        if items.isEmpty {
                            Text(marketEmptyLabel(for: provider))
                                .foregroundStyle(.secondary)
                        }
                        ForEach(items) { item in
                            marketRow(provider: provider, item: item)
                        }
                    } header: {
                        HStack {
                            Text(provider.name)
                            if !provider.isBuiltIn {
                                Text(L10n.string("providers.custom")).foregroundStyle(.secondary)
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
                            .foregroundStyle(.secondary)
                            if !provider.isBuiltIn {
                                Button(L10n.string("providers.edit")) {
                                    model.ui.openProviderSettings(providerId: provider.id)
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func providerChip(id: String?, title: String) -> some View {
        let selected = model.ui.settingsModelsProviderId == id
        return Button(title) { model.ui.settingsModelsProviderId = id }
            .buttonStyle(.bordered)
            .tint(selected ? Color.accentColor : Color.secondary)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func marketRow(provider: ProviderConfig, item: ProviderModel) -> some View {
        let capabilities = marketModelCapabilities(provider: provider, model: item)
        let added = provider.models.contains(where: { $0.id == item.id })
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName.isEmpty ? item.id : item.displayName)
                Text(item.id).font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    if let context = formatContextTokens(capabilities.tokenLimits?.context) {
                        Text(L10n.string("models.contextTokens", ["value": context]))
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.quaternary, in: Capsule())
                    }
                    ForEach(capabilities.inputModalities, id: \.self) { modality in
                        if let key = marketModalityLabelKey(modality) {
                            Text(L10n.string(key)).font(.caption2).foregroundStyle(.secondary)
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
                .accessibilityLabel(
                    L10n.string(
                        "models.removeModelNamed",
                        ["name": item.displayName.isEmpty ? item.id : item.displayName])
                )
            } else if provider.isBuiltIn {
                Button(L10n.string("common.add")) {
                    Task { try? await model.providers.addModel(providerId: provider.id, model: item) }
                }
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
        if environmentEditorDirty {
            closeSettingsAfterDiscard = true
            confirmEnvironmentDiscard = true
            return
        }
        closeSettings()
    }

    private func closeSettings() {
        model.ui.settingsOpen = false
        dismiss()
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
                Text(environment.name)
                Text(
                    count == 0
                        ? L10n.string("environments.noVariables")
                        : L10n.string(
                            count == 1
                                ? "environments.variableCountSingular" : "environments.variableCount",
                            ["count": String(count)])
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button(L10n.string("environments.edit")) { requestEnvironmentEdit(environment) }
            Button(L10n.string("environments.delete"), role: .destructive) {
                confirmDeleteEnvironment(environment.id)
            }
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
    @Bindable var model: AppModel
    var provider: ProviderConfig
    var isNew = false
    var onCancel: (() -> Void)?
    var onSaved: ((String) -> Void)?
    var onReset: (() -> Void)?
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
    @State private var confirmProviderDelete = false
    @State private var revealApiKey = false
    @State private var resettingProvider = false
    @FocusState private var apiKeyFocused: Bool

    var body: some View {
        ScrollView {
            Form {
                TextField(
                    L10n.string("common.name"), text: $name, prompt: Text(L10n.string("providers.namePlaceholder"))
                )
                .disabled(provider.isBuiltIn)
                Picker(L10n.string("providers.type"), selection: $type) {
                    Text(L10n.string("providers.typeOpenaiCompatible")).tag(ProviderType.openAICompatible)
                    Text(L10n.string("providers.typeAnthropic")).tag(ProviderType.anthropic)
                    Text(L10n.string("providers.typeGoogleGemini")).tag(ProviderType.googleGemini)
                }
                .disabled(provider.isBuiltIn)
                .onChange(of: type) { _, next in
                    providerProtocol = defaultProtocol(for: next, providerName: name)
                }
                TextField(
                    L10n.string("providers.baseUrl"), text: $baseUrl, prompt: Text("https://api.openai.com/v1")
                )
                HStack {
                    if revealApiKey {
                        TextField(L10n.string("providers.apiKey"), text: $apiKey, prompt: Text("sk-..."))
                            .focused($apiKeyFocused)
                    } else {
                        SecureField(L10n.string("providers.apiKey"), text: $apiKey, prompt: Text("sk-..."))
                            .focused($apiKeyFocused)
                    }
                    Button(L10n.string(revealApiKey ? "common.hidePassword" : "common.showPassword")) {
                        revealApiKey.toggle()
                    }
                }
                Text(L10n.string("providers.apiKeyStoredLocally"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !provider.isBuiltIn {
                    Text(L10n.string("providers.models")).font(.caption)
                    ForEach(Array(modelDrafts.enumerated()), id: \.element.id) { index, draft in
                        HStack {
                            TextField(
                                L10n.string("providers.modelId", ["index": String(index + 1)]),
                                text: $modelDrafts[index].modelId, prompt: Text("model-id"))
                            TextField(L10n.string("providers.displayName"), text: $modelDrafts[index].displayName)
                            if modelDrafts.count > 1 {
                                Button(role: .destructive) {
                                    modelDrafts.removeAll { $0.id == draft.id }
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .help(L10n.string("providers.removeModel"))
                                .accessibilityLabel(L10n.string("providers.removeModel"))
                            }
                        }
                    }
                    Button(L10n.string("providers.addModel")) {
                        modelDrafts.append(ProviderModelDraft())
                    }
                }
                Button(L10n.string("providers.manageModels")) {
                    model.ui.openModelMarket(providerId: provider.id)
                }
                .disabled(isNew)
                Button(L10n.string("providers.advancedSettings")) { showAdvanced.toggle() }
                Text(L10n.string("providers.advancedSettingsDescription"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if showAdvanced {
                    if type == .openAICompatible {
                        Picker(L10n.string("providers.protocol"), selection: $providerProtocol) {
                            Text(L10n.string("providers.protocolChatCompletions")).tag(
                                ProviderProtocol.openAICompatibleChat)
                            Text(L10n.string("providers.protocolChatCompletionsOpenai")).tag(
                                ProviderProtocol.openAIChatCompletions)
                            Text(L10n.string("providers.protocolResponsesApi")).tag(ProviderProtocol.openAIResponses)
                        }
                        .disabled(provider.isBuiltIn)
                        if providerProtocol == .openAIChatCompletions {
                            Text(L10n.string("providers.protocolOpenaiHint"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else if providerProtocol == .openAIResponses {
                            Text(L10n.string("providers.protocolResponsesHint"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Picker(L10n.string("providers.authType"), selection: $authType) {
                        Text(L10n.string("providers.authBearerToken")).tag(ProviderAuthType.bearer)
                        Text(L10n.string("providers.authApiKeyHeader")).tag(ProviderAuthType.apiKeyHeader)
                        Text(L10n.string("providers.authQueryParameter")).tag(ProviderAuthType.queryParam)
                        Text(L10n.string("providers.authNone")).tag(ProviderAuthType.none)
                    }
                    .disabled(provider.isBuiltIn)
                    if authType == .apiKeyHeader {
                        TextField(
                            L10n.string("providers.headerName"), text: $headerName, prompt: Text("x-api-key"))
                    }
                    if providerProtocol != .openAIResponses {
                        TextField(
                            L10n.string("providers.chatEndpoint"), text: $chatEndpoint,
                            prompt: Text("/chat/completions"))
                    }
                    if type == .openAICompatible,
                        providerProtocol == .openAIResponses || providerProtocol == .openAIChatCompletions
                    {
                        TextField(
                            L10n.string("providers.responsesEndpoint"), text: $responsesEndpoint,
                            prompt: Text("/responses"))
                    }
                    Text(L10n.string("providers.customHeaders")).font(.caption)
                    ForEach(Array(headers.enumerated()), id: \.element.id) { index, _ in
                        HStack {
                            TextField(
                                L10n.string("request.customHeaderName"), text: $headers[index].key,
                                prompt: Text("x-custom-header")
                            )
                            .labelsHidden()
                            .accessibilityLabel(L10n.string("request.customHeaderName"))
                            TextField(
                                L10n.string("request.customHeaderValue"), text: $headers[index].value,
                                prompt: Text("header-value")
                            )
                            .labelsHidden()
                            .accessibilityLabel(L10n.string("request.customHeaderValue"))
                            Button(role: .destructive) {
                                headers.remove(at: index)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .help(L10n.string("request.removeHeader"))
                            .accessibilityLabel(L10n.string("request.removeHeader"))
                        }
                    }
                    Button(L10n.string("request.addHeader")) { headers.append(HeaderEntry()) }
                }
                HStack {
                    Button(L10n.string("common.cancel")) { onCancel?() }
                    Button(isNew ? L10n.string("request.addProvider") : L10n.string("common.update")) {
                        Task { await saveProvider() }
                    }
                    .disabled(
                        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || baseUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if !provider.isBuiltIn, !isNew {
                    Button(L10n.string("providers.remove"), role: .destructive) {
                        confirmProviderDelete = true
                    }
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
        .frame(minWidth: 560, maxHeight: .infinity, alignment: .top)
        .padding()
        .confirmationDialog(
            L10n.string("providers.removeQuestion"), isPresented: $confirmProviderDelete, titleVisibility: .visible
        ) {
            Button(L10n.string("common.remove"), role: .destructive) {
                Task {
                    do {
                        try await model.providers.deleteProvider(provider.id)
                    } catch {
                        model.toasts.show(error.localizedDescription)
                    }
                }
            }
            Button(L10n.string("common.cancel"), role: .cancel) {}
        } message: {
            Text(L10n.string("providers.removeWarning", ["name": provider.name]))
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
            ForEach(Array(variables.enumerated()), id: \.element.id) { index, variable in
                HStack {
                    TextField(
                        L10n.string("environments.key"), text: $variables[index].key,
                        prompt: Text(L10n.string("common.name"))
                    )
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 160, maxWidth: .infinity)
                    .accessibilityLabel(L10n.string("environments.variableKey"))
                    TextField(
                        L10n.string("common.value"), text: $variables[index].value,
                        prompt: Text(L10n.string("common.value"))
                    )
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 160, maxWidth: .infinity)
                    Button(role: .destructive) {
                        onRemoveVariable(variable.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .help(L10n.string("environments.removeVariable"))
                    .accessibilityLabel(L10n.string("environments.removeVariable"))
                }
                .frame(maxWidth: .infinity)
            }
            HStack {
                Button(L10n.string("environments.variable")) { onAddVariable() }
                Spacer()
                Button(L10n.string("common.cancel")) { onCancel() }
                Button(L10n.string("common.save")) { onSave() }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button(L10n.string("environments.delete"), role: .destructive) { onDelete() }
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
