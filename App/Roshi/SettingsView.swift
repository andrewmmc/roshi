import RoshiKit
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        TabView {
            general.tabItem { Text(L10n.string("settings.general")) }
            proxy.tabItem { Text(L10n.string("settings.proxy")) }
            providers.tabItem { Text(L10n.string("settings.providers")) }
            environments.tabItem { Text(L10n.string("settings.environments")) }
            models.tabItem { Text(L10n.string("settings.models")) }
        }
        .padding()
    }

    private var general: some View {
        Form {
            Picker(L10n.string("settings.appearance"), selection: themeBinding) {
                Text("System").tag(ThemePreference.system)
                Text("Light").tag(ThemePreference.light)
                Text(L10n.string("settings.darkMode")).tag(ThemePreference.dark)
            }
            Picker(L10n.string("settings.language"), selection: languageBinding) {
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Text(language.displayName).tag(language)
                }
            }
            Button(L10n.string("settings.resetProvidersOnly")) {
                Task { try? await model.providers.resetAllProviders() }
            }
        }
    }

    private var proxy: some View {
        Form {
            TextField("HTTP", text: proxyBinding(\.httpProxy))
            TextField("HTTPS", text: proxyBinding(\.httpsProxy))
            TextField("No proxy", text: proxyBinding(\.noProxy))
            Button(L10n.string("common.save")) {
                Task { try? await model.proxy.save(model.proxy.config) }
            }
        }
    }

    private var providers: some View {
        HSplitView {
            List(model.providers.providers) { provider in
                Button(provider.name) { model.ui.settingsProviderId = provider.id }
            }
            .frame(minWidth: 180)
            if let id = model.ui.settingsProviderId ?? model.providers.selectedProviderId,
                let provider = model.providers.providers.first(where: { $0.id == id })
            {
                ProviderEditor(model: model, provider: provider)
            }
        }
        .toolbar {
            Button(L10n.string("common.exportJson")) {
                if let file = try? providersExportFile(model.providers.providers) { model.export(file) }
            }
            Button("Import") { model.importProviders() }
            Button(L10n.string("common.add")) {
                Task { _ = try? await model.providers.addProvider(createCustomProviderTemplate()) }
            }
        }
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
    }

    private var models: some View {
        VStack(alignment: .leading) {
            HStack {
                Button(L10n.string("models.refreshCatalog")) { Task { await model.catalog.load(force: true) } }
                if model.catalog.status == .loading { ProgressView() }
            }
            List {
                ForEach(model.providers.providers.filter(\.isBuiltIn)) { provider in
                    Section(provider.name) {
                        ForEach(model.catalog.models(forProvider: provider.name)) { item in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(item.displayName)
                                    Text(item.id).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if provider.models.contains(where: { $0.id == item.id }) {
                                    Button(L10n.string("common.delete")) {
                                        Task {
                                            try? await model.providers.removeModel(
                                                providerId: provider.id, modelId: item.id)
                                        }
                                    }
                                } else {
                                    Button(L10n.string("providers.addModel")) {
                                        Task {
                                            try? await model.providers.addModel(providerId: provider.id, model: item)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var themeBinding: Binding<ThemePreference> {
        Binding(get: { model.theme.theme }, set: { model.theme.setTheme($0) })
    }

    private var languageBinding: Binding<AppLanguage> {
        Binding(get: { model.language.language }, set: { model.language.setLanguage($0) })
    }

    private func proxyBinding(_ keyPath: WritableKeyPath<ProxyConfig, String>) -> Binding<String> {
        Binding(
            get: { model.proxy.config[keyPath: keyPath] },
            set: { value in
                var config = model.proxy.config
                config[keyPath: keyPath] = value
                Task { try? await model.proxy.save(config) }
            })
    }
}

struct ProviderEditor: View {
    @Bindable var model: AppModel
    var provider: ProviderConfig
    @State private var apiKey = ""
    @State private var baseUrl = ""
    @State private var name = ""

    var body: some View {
        Form {
            TextField(L10n.string("common.name"), text: $name)
            TextField("Base URL", text: $baseUrl)
            SecureField(L10n.string("providers.apiKey"), text: $apiKey)
            Button(L10n.string("common.save")) {
                Task {
                    try? await model.providers.updateProvider(provider.id) {
                        $0.name = name
                        $0.baseUrl = baseUrl
                        $0.apiKey = apiKey
                    }
                }
            }
            if !provider.isBuiltIn {
                Button(L10n.string("common.delete"), role: .destructive) {
                    Task { try? await model.providers.deleteProvider(provider.id) }
                }
            } else {
                Button(L10n.string("settings.resetProvidersOnly")) {
                    Task { try? await model.providers.resetProvider(provider.id) }
                }
            }
        }
        .onAppear {
            name = provider.name
            baseUrl = provider.baseUrl
            apiKey = provider.apiKey
        }
        .padding()
    }
}

struct EnvironmentEditor: View {
    @Bindable var model: AppModel
    var environment: RoshiKit.Environment
    @State private var name = ""
    @State private var variables: [EnvironmentVariable] = []

    var body: some View {
        VStack(alignment: .leading) {
            TextField(L10n.string("common.name"), text: $name)
            ForEach(Array(variables.enumerated()), id: \.element.id) { index, _ in
                HStack {
                    TextField("Key", text: $variables[index].key)
                    TextField("Value", text: $variables[index].value)
                }
            }
            HStack {
                Button(L10n.string("common.add")) {
                    variables.append(EnvironmentVariable(key: "", value: ""))
                }
                Button(L10n.string("common.save")) {
                    Task {
                        try? await model.environments.updateEnvironment(
                            environment.id, name: name, variables: variables)
                    }
                }
                Button(L10n.string("common.delete"), role: .destructive) {
                    Task { try? await model.environments.deleteEnvironment(environment.id) }
                }
            }
        }
        .onAppear {
            name = environment.name
            variables = environment.variables
        }
    }
}
