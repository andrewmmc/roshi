import Foundation
import Observation

public let providerSelectionKey = "provider-selection"
public let modelMarketMigrationKey = "model-market-migrated-v1"

private struct SavedSelection: Codable {
    var providerId: String?
    var modelId: String?
}

/// Keeps custom-provider models that have an id, drops blanks and later
/// duplicates, and fills a display name from the id when the user left it empty.
public func sanitizedManualModels(_ models: [ProviderModel]) -> [ProviderModel] {
    var seen = Set<String>()
    var result: [ProviderModel] = []
    for model in models {
        let id = model.id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, seen.insert(id).inserted else { continue }
        var next = model
        next.id = id
        let displayName = model.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        next.displayName = displayName.isEmpty ? id : displayName
        next.name = next.displayName
        next.source = .manual
        result.append(next)
    }
    return result
}

/// Saves custom-provider model rows while keeping metadata already stored for the same model id.
public func preservedCustomModels(
    drafts: [(id: String, displayName: String)], existing: [ProviderModel]
) -> [ProviderModel] {
    var seen = Set<String>()
    var result: [ProviderModel] = []
    for draft in drafts {
        let id = draft.id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, seen.insert(id).inserted else { continue }
        let displayName = draft.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = displayName.isEmpty ? id : displayName
        if var model = existing.first(where: { $0.id == id }) {
            model.displayName = name
            model.name = name
            result.append(model)
        } else {
            result.append(
                ProviderModel(id: id, name: name, displayName: name, supportsStreaming: true, source: .manual))
        }
    }
    return result
}

public func normalizeProviderModel(_ provider: ProviderConfig, _ model: ProviderModel) -> ProviderModel {
    var next = model
    next.source = model.source ?? (provider.isBuiltIn ? .modelsDev : .manual)
    return next
}

public func normalizeProviderConfig(_ provider: ProviderConfig) -> ProviderConfig {
    var next = provider
    if next.protocol == nil {
        next.protocol = defaultProtocol(for: next.type, providerName: next.name)
    }
    if next.type == .openAICompatible, next.endpoints.responses == nil {
        next.endpoints.responses = "/responses"
    }
    next.models = next.models.map { normalizeProviderModel(next, $0) }
    return next
}

func chooseValidSelection(
    providers: [ProviderConfig], savedProviderId: String?, savedModelId: String?
) -> (String?, String?) {
    let saved = providers.first { $0.id == savedProviderId }
    if let saved, saved.models.contains(where: { $0.id == savedModelId }) {
        return (saved.id, savedModelId)
    }
    let provider = providers.first { !$0.models.isEmpty } ?? saved ?? providers.first
    return (provider?.id, provider?.models.first?.id)
}

@MainActor @Observable
public final class ProviderStore {
    private let database: AppDatabase
    private let secrets: any SecretStore
    public private(set) var providers: [ProviderConfig] = []
    public private(set) var selectedProviderId: String?
    public private(set) var selectedModelId: String?
    public private(set) var loaded = false
    public private(set) var refreshingCatalog = false

    public init(database: AppDatabase, secrets: any SecretStore) {
        self.database = database
        self.secrets = secrets
    }

    public var selectedProvider: ProviderConfig? {
        providers.first { $0.id == selectedProviderId }
    }

    public var selectedModel: ProviderModel? {
        selectedProvider?.models.first { $0.id == selectedModelId }
    }

    public var selectedCapabilities: ModelCapabilities? {
        guard let provider = selectedProvider else { return nil }
        return resolveModelCapabilities(provider, modelId: selectedModelId ?? provider.models.first?.id ?? "")
    }

    public func load() async throws {
        guard !loaded else { return }
        var stored = try await database.all(ProviderConfig.self)
        for index in stored.indices {
            stored[index].apiKey = secrets.secret(for: stored[index].id) ?? stored[index].apiKey
            if !stored[index].apiKey.isEmpty {
                try secrets.setSecret(stored[index].apiKey, for: stored[index].id)
            }
            let normalized = normalizeProviderConfig(stored[index])
            if normalized != stored[index] { try await persist(normalized) }
            stored[index] = normalized
        }

        let migrated = (try await database.setting(modelMarketMigrationKey, as: Bool.self)) ?? false
        if !migrated {
            for index in stored.indices where stored[index].isBuiltIn && !stored[index].models.isEmpty {
                stored[index].models = []
                try await persist(stored[index])
            }
            try await database.setSetting(modelMarketMigrationKey, encoding: true)
        }

        for template in builtinProviders where !stored.contains(where: { $0.name == template.name && $0.isBuiltIn }) {
            let seeded = makeBuiltIn(template)
            try await persist(seeded)
            stored.append(seeded)
        }

        let saved = (try await database.setting(providerSelectionKey, as: SavedSelection.self)) ?? SavedSelection()
        let selection = chooseValidSelection(
            providers: stored, savedProviderId: saved.providerId, savedModelId: saved.modelId)
        providers = stored
        selectedProviderId = selection.0
        selectedModelId = selection.1
        try await saveSelection()
        loaded = true
    }

    @discardableResult
    public func addProvider(_ template: ProviderConfig) async throws -> ProviderConfig {
        if providers.filter({ !$0.isBuiltIn }).count >= maxCustomProviders {
            throw AppError("MAX_CUSTOM_PROVIDERS")
        }
        var provider = template
        if provider.id.isEmpty { provider.id = makeID() }
        provider = normalizeProviderConfig(provider)
        try await persist(provider)
        providers.append(provider)
        if selectedProviderId == nil {
            selectedProviderId = provider.id
            selectedModelId = provider.models.first?.id
            try await saveSelection()
        }
        return provider
    }

    public func updateProvider(_ id: String, _ update: (inout ProviderConfig) -> Void) async throws {
        guard let index = providers.firstIndex(where: { $0.id == id }) else { return }
        var provider = providers[index]
        let builtInIdentity = provider.isBuiltIn ? provider : nil
        update(&provider)
        if let builtInIdentity {
            provider.name = builtInIdentity.name
            provider.type = builtInIdentity.type
            provider.protocol = builtInIdentity.protocol
            provider.auth = builtInIdentity.auth
            provider.isBuiltIn = true
        }
        provider = normalizeProviderConfig(provider)
        try await persist(provider)
        providers[index] = provider
        if selectedProviderId == id, !provider.models.contains(where: { $0.id == selectedModelId }) {
            selectedModelId = provider.models.first?.id
            try await saveSelection()
        }
    }

    public func deleteProvider(_ id: String) async throws {
        guard let provider = providers.first(where: { $0.id == id }), !provider.isBuiltIn else { return }
        try await database.delete(ProviderConfig.self, id: id)
        try secrets.setSecret(nil, for: id)
        providers.removeAll { $0.id == id }
        if selectedProviderId == id {
            selectedProviderId = providers.first?.id
            selectedModelId = providers.first?.models.first?.id
            try await saveSelection()
        }
    }

    public func selectProvider(_ id: String?) async throws {
        selectedProviderId = id
        selectedModelId = providers.first { $0.id == id }?.models.first?.id
        try await saveSelection()
    }

    public func selectModel(_ id: String?) async throws {
        selectedModelId = id
        try await saveSelection()
    }

    /// Restores a saved request tab without substituting another provider or model.
    /// A missing provider or model stays cleared so the prompt is not sent to a different target.
    public func applyRequestSelection(providerId: String?, modelId: String?) async throws {
        let provider = providers.first { $0.id == providerId }
        selectedProviderId = provider?.id
        if let provider, let modelId, provider.models.contains(where: { $0.id == modelId }) {
            selectedModelId = modelId
        } else {
            selectedModelId = nil
        }
        try await saveSelection()
    }

    public func resetProvider(_ id: String) async throws {
        guard let provider = providers.first(where: { $0.id == id }), provider.isBuiltIn,
            let template = builtinProviders.first(where: { $0.name == provider.name })
        else { return }
        let reset = makeBuiltIn(template, id: provider.id)
        try await persist(reset)
        if let index = providers.firstIndex(where: { $0.id == id }) { providers[index] = reset }
        if selectedProviderId == id {
            selectedModelId = nil
            try await saveSelection()
        }
    }

    public func resetAllProviders() async throws {
        try await database.clear(ProviderConfig.self)
        try secrets.removeAll()
        providers = builtinProviders.map { makeBuiltIn($0) }
        for provider in providers { try await persist(provider) }
        let selection = chooseValidSelection(providers: providers, savedProviderId: nil, savedModelId: nil)
        selectedProviderId = selection.0
        selectedModelId = selection.1
        try await saveSelection()
    }

    public func addModel(providerId: String, model: ProviderModel) async throws {
        guard let provider = providers.first(where: { $0.id == providerId }) else { return }
        guard !provider.models.contains(where: { $0.id == model.id }) else { return }
        let normalized = normalizeProviderModel(provider, model)
        try await updateProvider(providerId) { $0.models.append(normalized) }
        if selectedProviderId == nil || (selectedProviderId == providerId && selectedModelId == nil) {
            selectedProviderId = providerId
            selectedModelId = normalized.id
            try await saveSelection()
        }
    }

    public func removeModel(providerId: String, modelId: String) async throws {
        try await updateProvider(providerId) { $0.models.removeAll { $0.id == modelId } }
        if selectedProviderId == providerId, selectedModelId == nil {
            selectedModelId = providers.first { $0.id == providerId }?.models.first?.id
            try await saveSelection()
        }
    }

    public func refreshCatalog(using catalog: ModelCatalogStore) async {
        guard !refreshingCatalog else { return }
        refreshingCatalog = true
        await catalog.load(force: true)
        refreshingCatalog = false
    }

    private func makeBuiltIn(_ template: BuiltinProvider, id: String = makeID()) -> ProviderConfig {
        ProviderConfig(
            id: id, name: template.name, type: template.type, protocol: template.protocol, baseUrl: template.baseUrl,
            auth: template.auth, apiKey: "", endpoints: template.endpoints, defaults: template.defaults, isBuiltIn: true
        )
    }

    private func persist(_ provider: ProviderConfig) async throws {
        try secrets.setSecret(provider.apiKey, for: provider.id)
        var stored = provider
        stored.apiKey = ""
        try await database.put(stored)
    }

    private func saveSelection() async throws {
        try await database.setSetting(
            providerSelectionKey, encoding: SavedSelection(providerId: selectedProviderId, modelId: selectedModelId))
    }
}

public enum CatalogStatus: String, Sendable { case idle, loading, ready, error }

@MainActor @Observable
public final class ModelCatalogStore {
    private let api: ModelsAPI
    public private(set) var models: [String: [ProviderModel]] = [:]
    public private(set) var status: CatalogStatus = .idle
    public private(set) var error: String?
    public private(set) var lastLoadedAt: Date?

    public init(api: ModelsAPI) { self.api = api }

    public func load(force: Bool = false) async {
        if status == .loading { return }
        if !force, status == .ready { return }
        if force { try? await api.clearCache() }
        status = .loading
        error = nil
        do {
            var next: [String: [ProviderModel]] = [:]
            for template in builtinProviders {
                next[template.name] = try await api.fetchModels(forProvider: template.name)
            }
            models = next
            status = .ready
            lastLoadedAt = Date()
        } catch {
            self.error = toErrorMessage(error, fallback: L10n.string("models.catalogLoadError"))
            status = .error
        }
    }

    public func models(forProvider name: String) -> [ProviderModel] { models[name] ?? [] }

    /// Keep an already loaded catalog when the network session is replaced.
    public func adopt(
        models: [String: [ProviderModel]], status: CatalogStatus, error: String?, lastLoadedAt: Date?
    ) {
        self.models = models
        self.status = status
        self.error = error
        self.lastLoadedAt = lastLoadedAt
    }
}

@MainActor @Observable
public final class ProxyStore {
    private let database: AppDatabase
    public private(set) var config = ProxyConfig()
    public private(set) var loaded = false

    public init(database: AppDatabase) { self.database = database }

    public func load() async throws {
        guard !loaded else { return }
        config = ProxyConfig.normalize(try await database.setting(proxySettingKey, as: ProxyConfig.self))
        loaded = true
    }

    public func save(_ config: ProxyConfig) async throws {
        let normalized = ProxyConfig.normalize(config)
        try await database.setSetting(proxySettingKey, encoding: normalized)
        self.config = normalized
        loaded = true
    }
}
