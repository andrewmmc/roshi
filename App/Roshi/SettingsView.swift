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

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $model.ui.settingsPage) {
                general.tabItem { Text(L10n.string("settings.general")) }.tag(SettingsPage.general)
                proxy.tabItem { Text(L10n.string("settings.proxy")) }.tag(SettingsPage.proxy)
                providers.tabItem { Text(L10n.string("settings.providers")) }.tag(SettingsPage.providers)
                environments.tabItem { Text(L10n.string("settings.environments")) }.tag(SettingsPage.environments)
                models.tabItem { Text(L10n.string("settings.models")) }.tag(SettingsPage.models)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            Divider()
            HStack {
                Spacer()
                Button(L10n.string("common.close")) {
                    model.ui.settingsOpen = false
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
        .padding(.top, 8)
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
            Picker(L10n.string("settings.appearance"), selection: themeBinding) {
                Text(L10n.string("settings.themeSystem")).tag(ThemePreference.system)
                Text(L10n.string("settings.themeLight")).tag(ThemePreference.light)
                Text(L10n.string("settings.darkMode")).tag(ThemePreference.dark)
            }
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
                Button(L10n.string("settings.resetProvidersOnly")) { presentReset(.providers) }
                Button(L10n.string("settings.resetEntireApplication"), role: .destructive) { presentReset(.all) }
            } header: {
                Text(L10n.string("settings.resetApplication"))
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var proxy: some View {
        Form {
            TextField("HTTP", text: $proxyDraft.httpProxy)
            Text(L10n.string("settings.httpProxyDescription"))
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("HTTPS", text: $proxyDraft.httpsProxy)
            Text(L10n.string("settings.httpsProxyDescription"))
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField(L10n.string("settings.noProxy"), text: $proxyDraft.noProxy)
            Text(L10n.string("settings.noProxyDescription"))
                .font(.caption)
                .foregroundStyle(.secondary)
            if let proxyError {
                Text(proxyError).font(.caption).foregroundStyle(.red)
            } else if proxySaved {
                Text(L10n.string("settings.proxySaved")).font(.caption).foregroundStyle(.secondary)
            }
            Button(L10n.string("settings.saveProxySettings")) { saveProxy() }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { proxyDraft = model.proxy.config }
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
        Task {
            do {
                try await model.proxy.save(proxyDraft)
                proxyDraft = model.proxy.config
                proxyError = nil
                proxySaved = true
            } catch {
                proxyError = L10n.string("settings.proxySaveFailed")
            }
        }
    }

    private var providers: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button(L10n.string("common.exportJson")) {
                    if let file = try? providersExportFile(model.providers.providers) { model.export(file) }
                }
                Button(L10n.string("common.import")) { model.importProviders() }
                Button(L10n.string("common.add")) {
                    Task { _ = try? await model.providers.addProvider(createCustomProviderTemplate()) }
                }
                Spacer()
            }
            HSplitView {
                List(model.providers.providers) { provider in
                    Button(provider.name) { model.ui.settingsProviderId = provider.id }
                }
                .frame(minWidth: 180, maxHeight: .infinity, alignment: .top)
                if let id = model.ui.settingsProviderId ?? model.providers.selectedProviderId,
                    let provider = model.providers.providers.first(where: { $0.id == id })
                {
                    ProviderEditor(model: model, provider: provider)
                        .id(provider.id)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var environments: some View {
        VStack(alignment: .leading) {
            Button(L10n.string("environments.new")) {
                Task { _ = try? await model.environments.addEnvironment(name: L10n.string("environments.new")) }
            }
            List(model.environments.environments) { environment in
                EnvironmentEditor(model: model, environment: environment)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var models: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField(L10n.string("models.search"), text: $model.modelMarketSearch)
                    .textFieldStyle(.roundedBorder)
                Toggle(L10n.string("models.addedOnly"), isOn: $model.modelMarketAddedOnly)
                Button(L10n.string("models.refreshCatalog")) { Task { await model.refreshCatalog() } }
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
            if let error = model.catalog.error {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            if marketProviders.isEmpty {
                Text(L10n.string("models.noProvidersConfigured")).foregroundStyle(.secondary)
            }
            List {
                ForEach(marketProviders) { provider in
                    Section {
                        let items = marketModels(for: provider)
                        if items.isEmpty {
                            Text(
                                provider.models.isEmpty && !provider.isBuiltIn
                                    ? L10n.string("models.noModelsDefined") : L10n.string("models.noModelsMatch")
                            )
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
            if added {
                Button(L10n.string("common.delete")) {
                    Task {
                        try? await model.providers.removeModel(providerId: provider.id, modelId: item.id)
                    }
                }
            } else if provider.isBuiltIn {
                Button(L10n.string("providers.addModel")) {
                    Task { try? await model.providers.addModel(providerId: provider.id, model: item) }
                }
            }
        }
    }

    private var marketProviders: [ProviderConfig] {
        let sorted = sortProvidersByName(model.providers.providers)
        guard let id = model.ui.settingsModelsProviderId else { return sorted }
        return sorted.filter { $0.id == id }
    }

    private func marketModels(for provider: ProviderConfig) -> [ProviderModel] {
        let source =
            provider.isBuiltIn ? model.catalog.models(forProvider: provider.name) : provider.models
        return filterModelsBySearch(source, query: model.modelMarketSearch)
            .filter { item in
                !model.modelMarketAddedOnly || provider.models.contains(where: { $0.id == item.id })
            }
    }

    private enum ResetKind { case all, providers }

    private func presentReset(_ kind: ResetKind) {
        resetPrompt = kind
        confirmReset = kind
    }

    private var themeBinding: Binding<ThemePreference> {
        Binding(get: { model.theme.theme }, set: { model.theme.setTheme($0) })
    }

    private var languageBinding: Binding<AppLanguage> {
        Binding(get: { model.language.language }, set: { model.language.setLanguage($0) })
    }

}

struct ProviderEditor: View {
    @Bindable var model: AppModel
    var provider: ProviderConfig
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
    @FocusState private var apiKeyFocused: Bool

    var body: some View {
        Form {
            TextField(L10n.string("common.name"), text: $name)
            Picker(L10n.string("providers.type"), selection: $type) {
                Text(L10n.string("providers.typeOpenaiCompatible")).tag(ProviderType.openAICompatible)
                Text(L10n.string("providers.typeAnthropic")).tag(ProviderType.anthropic)
                Text(L10n.string("providers.typeGoogleGemini")).tag(ProviderType.googleGemini)
            }
            .onChange(of: type) { _, next in
                providerProtocol = defaultProtocol(for: next, providerName: name)
            }
            TextField(L10n.string("providers.baseUrl"), text: $baseUrl)
            SecureField(L10n.string("providers.apiKey"), text: $apiKey)
                .focused($apiKeyFocused)
            if !provider.isBuiltIn {
                Text(L10n.string("providers.models")).font(.caption)
                ForEach(Array(modelDrafts.enumerated()), id: \.element.id) { index, draft in
                    HStack {
                        TextField(
                            L10n.string("providers.modelId", ["index": String(index + 1)]),
                            text: $modelDrafts[index].modelId)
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
            Button(L10n.string("providers.protocol")) { showAdvanced.toggle() }
            if showAdvanced {
                if type == .openAICompatible {
                    Picker(L10n.string("providers.protocol"), selection: $providerProtocol) {
                        Text(L10n.string("providers.protocolChatCompletions")).tag(
                            ProviderProtocol.openAICompatibleChat)
                        Text(L10n.string("providers.protocolChatCompletionsOpenai")).tag(
                            ProviderProtocol.openAIChatCompletions)
                        Text(L10n.string("providers.protocolResponsesApi")).tag(ProviderProtocol.openAIResponses)
                    }
                }
                Picker(L10n.string("providers.authType"), selection: $authType) {
                    Text(L10n.string("providers.authBearerToken")).tag(ProviderAuthType.bearer)
                    Text(L10n.string("providers.authApiKeyHeader")).tag(ProviderAuthType.apiKeyHeader)
                    Text(L10n.string("providers.authQueryParameter")).tag(ProviderAuthType.queryParam)
                    Text(L10n.string("providers.authNone")).tag(ProviderAuthType.none)
                }
                if authType == .apiKeyHeader || authType == .queryParam {
                    TextField(L10n.string("providers.headerName"), text: $headerName)
                }
                TextField(L10n.string("providers.chatEndpoint"), text: $chatEndpoint)
                TextField(L10n.string("providers.responsesEndpoint"), text: $responsesEndpoint)
                Text(L10n.string("providers.customHeaders")).font(.caption)
                ForEach(Array(headers.enumerated()), id: \.element.id) { index, _ in
                    HStack {
                        TextField(L10n.string("request.customHeaderName"), text: $headers[index].key)
                        TextField(L10n.string("request.customHeaderValue"), text: $headers[index].value)
                    }
                }
                Button(L10n.string("request.addHeader")) { headers.append(HeaderEntry()) }
            }
            Button(L10n.string("common.save")) {
                Task {
                    do {
                        try await model.providers.updateProvider(provider.id) {
                            $0.name = name
                            $0.type = type
                            $0.protocol = type == .openAICompatible ? providerProtocol : defaultProtocol(for: type)
                            $0.baseUrl = baseUrl
                            $0.apiKey = apiKey
                            $0.auth = ProviderAuth(
                                type: authType, headerName: headerName.isEmpty ? nil : headerName)
                            $0.endpoints = ProviderEndpoints(
                                chat: chatEndpoint, responses: responsesEndpoint.isEmpty ? nil : responsesEndpoint)
                            $0.customHeaders = headersToRecord(headers)
                            if !provider.isBuiltIn {
                                $0.models = sanitizedManualModels(
                                    modelDrafts.map {
                                        ProviderModel(
                                            id: $0.modelId, name: $0.displayName, displayName: $0.displayName,
                                            supportsStreaming: true, source: .manual)
                                    })
                            }
                        }
                    } catch {
                        model.toasts.show(error.localizedDescription)
                    }
                }
            }
            if !provider.isBuiltIn {
                Button(L10n.string("providers.remove"), role: .destructive) {
                    confirmProviderDelete = true
                }
            } else {
                Button(L10n.string("settings.resetProvidersOnly")) {
                    Task {
                        do {
                            try await model.providers.resetProvider(provider.id)
                        } catch {
                            model.toasts.show(error.localizedDescription)
                        }
                    }
                }
            }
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
}

private struct ProviderModelDraft: Identifiable {
    var id = UUID()
    var modelId = ""
    var displayName = ""
}

struct EnvironmentEditor: View {
    @Bindable var model: AppModel
    var environment: RoshiKit.Environment
    @State private var name = ""
    @State private var variables: [EnvironmentVariable] = []
    @State private var confirmEnvironmentDelete = false

    var body: some View {
        VStack(alignment: .leading) {
            TextField(L10n.string("common.name"), text: $name)
            ForEach(Array(variables.enumerated()), id: \.element.id) { index, variable in
                HStack {
                    TextField(L10n.string("environments.key"), text: $variables[index].key)
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 160, maxWidth: .infinity)
                    TextField(L10n.string("common.value"), text: $variables[index].value)
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 160, maxWidth: .infinity)
                    Button(role: .destructive) {
                        variables.removeAll { $0.id == variable.id }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .help(L10n.string("environments.removeVariable"))
                    .accessibilityLabel(L10n.string("environments.removeVariable"))
                }
                .frame(maxWidth: .infinity)
            }
            HStack {
                Button(L10n.string("common.add")) {
                    variables.append(EnvironmentVariable(key: "", value: ""))
                }
                Button(L10n.string("common.save")) {
                    Task {
                        do {
                            try await model.environments.updateEnvironment(
                                environment.id, name: name, variables: variables)
                            model.evalError = nil
                        } catch {
                            model.toasts.show(error.localizedDescription)
                        }
                    }
                }
                Button(L10n.string("environments.delete"), role: .destructive) {
                    confirmEnvironmentDelete = true
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            name = environment.name
            variables = environment.variables
        }
        .confirmationDialog(
            L10n.string("environments.deleteQuestion"), isPresented: $confirmEnvironmentDelete,
            titleVisibility: .visible
        ) {
            Button(L10n.string("common.delete"), role: .destructive) {
                Task {
                    do {
                        try await model.environments.deleteEnvironment(environment.id)
                        model.toasts.show(L10n.string("environments.deleted"))
                    } catch {
                        model.toasts.show(error.localizedDescription)
                    }
                }
            }
            Button(L10n.string("common.cancel"), role: .cancel) {}
        } message: {
            Text(L10n.string("environments.deleteWarning"))
        }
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
