import Foundation

public let modelsAPIURL = URL(string: "https://models.dev/api.json")!
public let modelsCacheKey = "llm-tester-models-cache"
public let modelsCacheTTL: TimeInterval = 24 * 60 * 60

public struct FetchedModels: Codable, Sendable, Hashable {
    public var openai: [ProviderModel]
    public var anthropic: [ProviderModel]
    public var google: [ProviderModel]
    public var openrouter: [ProviderModel]

    public init(
        openai: [ProviderModel] = [], anthropic: [ProviderModel] = [], google: [ProviderModel] = [],
        openrouter: [ProviderModel] = []
    ) {
        self.openai = openai
        self.anthropic = anthropic
        self.google = google
        self.openrouter = openrouter
    }
}

public let openRouterHardcodedModels: [ProviderModel] = [
    ProviderModel(
        id: "openrouter/auto", name: "openrouter/auto", displayName: "Auto (best available)", supportsStreaming: true,
        source: .builtinOverride),
    ProviderModel(
        id: "openrouter/free", name: "openrouter/free", displayName: "Free (best free)", supportsStreaming: true,
        source: .builtinOverride),
]

private let openRouterHardcodedIDs = Set(openRouterHardcodedModels.map(\.id))

func supportsStreaming(providerKey: String, modelId: String) -> Bool {
    !(providerKey == "openai" && modelId.hasPrefix("gpt-5.5-pro"))
}

func modality(_ value: String) -> ModelModality? { ModelModality(rawValue: value) }

func modalities(_ values: JSONValue?) -> [ModelModality] {
    (values?.arrayValue ?? []).compactMap { $0.stringValue.flatMap(modality) }
}

func modelPricing(_ model: JSONValue) -> ModelPricing? {
    guard let input = model["cost"]?["input"]?.doubleValue, let output = model["cost"]?["output"]?.doubleValue,
        input.isFinite, output.isFinite
    else { return nil }
    return ModelPricing(inputPerMTokens: input, outputPerMTokens: output)
}

func nonEmptyStrings(_ values: JSONValue?) -> [String] {
    (values?.arrayValue ?? []).compactMap { value in
        guard let string = value.stringValue, !string.isEmpty else { return nil }
        return string
    }
}

func effortWireName(_ providerKey: String) -> String {
    switch providerKey {
    case "anthropic": "output_config.effort"
    case "google": "generationConfig.thinkingConfig.thinkingLevel"
    default: "reasoning.effort"
    }
}

func defaultEffortLevel(_ levels: [String]) -> String {
    if levels.contains("medium") { return "medium" }
    if levels.contains("high") { return "high" }
    return levels[0]
}

func modelCapabilities(providerKey: String, model: JSONValue) -> ModelCapabilityOverrides? {
    var overrides = ModelCapabilityOverrides()
    let input = modalities(model["modalities"]?["input"])
    let output = modalities(model["modalities"]?["output"])
    if !input.isEmpty { overrides.inputModalities = input }
    if !output.isEmpty { overrides.outputModalities = output }
    let context = model["limit"]?["context"]?.intValue
    let outputLimit = model["limit"]?["output"]?.intValue
    if context != nil || outputLimit != nil {
        overrides.tokenLimits = TokenLimits(context: context, output: outputLimit)
    }
    if let canonical = model["canonical_model_id"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
        !canonical.isEmpty
    {
        overrides.canonicalModelId = canonical
    }

    var params = CapabilityParams()
    if model["temperature"]?.boolValue == false {
        params.temperature = .unsupported(reason: "request.reasonUnsupportedSampling")
    }
    let reasoningOptions = nonEmptyStrings(model["reasoning_options"])
    if model["reasoning"]?.boolValue == false {
        params.thinking = nil
    } else if !reasoningOptions.isEmpty {
        params.effort = LevelSupport(
            levels: reasoningOptions, defaultLevel: defaultEffortLevel(reasoningOptions),
            wireName: effortWireName(providerKey))
    } else if model["reasoning"]?.boolValue == true, providerKey == "openai" || providerKey == "openrouter" {
        params.effort = LevelSupport(
            levels: ["low", "medium", "high"], defaultLevel: "medium", wireName: "reasoning.effort")
    }
    let modes = nonEmptyStrings(model["experimental"]?["modes"])
    if modes.contains("pro") {
        var levels = ["standard"]
        for mode in modes where !levels.contains(mode) { levels.append(mode) }
        params.reasoningMode = LevelSupport(levels: levels, defaultLevel: "standard", wireName: "reasoning.mode")
    }
    if params != CapabilityParams() { overrides.params = params }

    let empty =
        overrides.inputModalities == nil && overrides.outputModalities == nil && overrides.tokenLimits == nil
        && overrides.canonicalModelId == nil && overrides.params == nil
    return empty ? nil : overrides
}

func toProviderModel(providerKey: String, id: String, model: JSONValue) -> ProviderModel {
    let outputLimit = model["limit"]?["output"]?.intValue
    return ProviderModel(
        id: id, name: id, displayName: model["name"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? id,
        maxTokens: outputLimit, supportsStreaming: supportsStreaming(providerKey: providerKey, modelId: id),
        source: .modelsDev, capabilities: modelCapabilities(providerKey: providerKey, model: model), lastSyncedAt: 0,
        pricing: modelPricing(model))
}

let nonChatModelID =
    #"(?:^|[-/])(?:embedding|realtime|transcribe|tts|moderation|live)(?:[-.:]|$)"#
let googleIncompatibleModelID =
    #"(?:^|-)(?:deep-research|lyria|imagen|veo|native-audio|image-generation|image|audio)(?:[-.]|$)"#
let openRouterNonChatModelID =
    #"(?:^|[-/])(?:(?:llama-|prompt-|nemo|wild|aegis-|qwen\d*)?guard(?:ian)?|safeguard|shieldgemma|content-safety|imagen|veo|lyria|sora|flux|dall-e|gpt-image|gpt-audio|native-audio|image-generation|image|audio)(?:[-.:]|$)"#

func isTextChatModel(id: String, model: JSONValue) -> Bool {
    if model["status"]?.stringValue == "deprecated" { return false }
    let output = (model["modalities"]?["output"]?.arrayValue ?? []).compactMap(\.stringValue)
    if !output.contains("text") { return false }
    if let input = model["modalities"]?["input"]?.arrayValue, !input.isEmpty,
        !input.contains(where: { $0.stringValue == "text" })
    {
        return false
    }
    return !Regex.test(nonChatModelID, id, caseInsensitive: true)
}

func isGoogleChatModel(id: String, model: JSONValue) -> Bool {
    isTextChatModel(id: id, model: model) && !Regex.test(googleIncompatibleModelID, id, caseInsensitive: true)
}

func isOpenRouterChatModel(id: String, model: JSONValue) -> Bool {
    !openRouterHardcodedIDs.contains(id) && isTextChatModel(id: id, model: model)
        && !Regex.test(openRouterNonChatModelID, id, caseInsensitive: true)
}

func sortByReleaseDate(providerKey: String, models: JSONObject, filter: (String, JSONValue) -> Bool) -> [ProviderModel]
{
    models.entries.filter { filter($0.key, $0.value) }
        .sorted {
            let left = $0.value["release_date"]?.stringValue ?? ""
            let right = $1.value["release_date"]?.stringValue ?? ""
            return left > right
        }
        .map { toProviderModel(providerKey: providerKey, id: $0.key, model: $0.value) }
}

public func parseModelsResponse(_ data: JSONValue) -> FetchedModels {
    func models(_ key: String) -> JSONObject? { data[key]?["models"]?.objectValue }
    let openrouter: [ProviderModel]
    if let models = models("openrouter") {
        openrouter =
            openRouterHardcodedModels
            + sortByReleaseDate(providerKey: "openrouter", models: models, filter: isOpenRouterChatModel)
    } else {
        openrouter = openRouterHardcodedModels
    }
    return FetchedModels(
        openai: models("openai").map {
            sortByReleaseDate(providerKey: "openai", models: $0, filter: isTextChatModel)
        } ?? [],
        anthropic: models("anthropic").map {
            sortByReleaseDate(providerKey: "anthropic", models: $0, filter: isTextChatModel)
        } ?? [],
        google: models("google").map {
            sortByReleaseDate(providerKey: "google", models: $0, filter: isGoogleChatModel)
        } ?? [],
        openrouter: openrouter)
}

public func ensureHardcodedModels(_ models: FetchedModels) -> FetchedModels {
    var next = models
    if next.openrouter.isEmpty { next.openrouter = openRouterHardcodedModels }
    let ids = Set(next.openrouter.map(\.id))
    let missing = openRouterHardcodedModels.filter { !ids.contains($0.id) }
    if !missing.isEmpty { next.openrouter = missing + next.openrouter }
    return next
}

func withSyncedAt(_ models: FetchedModels, syncedAt: Double) -> FetchedModels {
    func stamp(_ list: [ProviderModel]) -> [ProviderModel] {
        list.map { model in
            guard model.source == .modelsDev else { return model }
            var next = model
            next.lastSyncedAt = syncedAt
            return next
        }
    }
    return FetchedModels(
        openai: stamp(models.openai), anthropic: stamp(models.anthropic), google: stamp(models.google),
        openrouter: stamp(models.openrouter))
}

public func providerModelsKey(_ providerName: String) -> String? {
    switch providerName.lowercased() {
    case "openai": "openai"
    case "anthropic": "anthropic"
    case "openrouter": "openrouter"
    case "google gemini", "google": "google"
    default: nil
    }
}

public struct ModelsAPI: Sendable {
    public var session: URLSession
    public var database: AppDatabase?
    public var now: @Sendable () -> Date

    public init(
        session: URLSession = .shared, database: AppDatabase? = nil, now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.session = session
        self.database = database
        self.now = now
    }

    public func fetchModels() async throws -> FetchedModels {
        if let cached = try await readCache() { return ensureHardcodedModels(cached) }
        let (data, response) = try await session.data(from: modelsAPIURL)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            throw AppError("models.fetchFailed", message: "Failed to fetch models: \(status)")
        }
        let parsed = parseModelsResponse(try JSONValue.parse(data: data))
        let synced = withSyncedAt(parsed, syncedAt: now().timeIntervalSince1970 * 1000)
        try await writeCache(synced)
        return synced
    }

    public func fetchModels(forProvider name: String) async throws -> [ProviderModel] {
        let models = try await fetchModels()
        switch providerModelsKey(name) {
        case "openai": return models.openai
        case "anthropic": return models.anthropic
        case "openrouter": return models.openrouter
        case "google": return models.google
        default: return []
        }
    }

    public func clearCache() async throws {
        try await database?.setSetting(modelsCacheKey, nil as JSONValue?)
    }

    private func readCache() async throws -> FetchedModels? {
        guard let database, let stored = try await database.setting(modelsCacheKey) else { return nil }
        guard let timestamp = stored["timestamp"]?.doubleValue, let data = stored["data"] else { return nil }
        if now().timeIntervalSince1970 * 1000 - timestamp > modelsCacheTTL * 1000 { return nil }
        return try JSONDecoder().decode(FetchedModels.self, from: Data(data.serialized().utf8))
    }

    private func writeCache(_ models: FetchedModels) async throws {
        guard let database else { return }
        let encoded = try JSONEncoder().encode(models)
        let data = try JSONValue.parse(data: encoded)
        try await database.setSetting(
            modelsCacheKey, ["timestamp": .double(now().timeIntervalSince1970 * 1000), "data": data])
    }
}
