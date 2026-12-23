import Foundation

public enum ProviderModelSource: String, Codable, Sendable, Hashable {
    case modelsDev = "models.dev"
    case manual
    case builtinOverride = "builtin-override"
}

public struct ModelPricing: Codable, Sendable, Hashable {
    /// USD per 1 million input tokens
    public var inputPerMTokens: Double
    /// USD per 1 million output tokens
    public var outputPerMTokens: Double

    public init(inputPerMTokens: Double, outputPerMTokens: Double) {
        self.inputPerMTokens = inputPerMTokens
        self.outputPerMTokens = outputPerMTokens
    }
}

public struct ProviderModel: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var displayName: String
    public var maxTokens: Int?
    public var supportsStreaming: Bool
    public var source: ProviderModelSource?
    public var capabilities: ModelCapabilityOverrides?
    /// Milliseconds since epoch, matching the web app's export format.
    public var lastSyncedAt: Double?
    public var pricing: ModelPricing?

    public init(
        id: String, name: String, displayName: String, maxTokens: Int? = nil, supportsStreaming: Bool = true,
        source: ProviderModelSource? = nil, capabilities: ModelCapabilityOverrides? = nil,
        lastSyncedAt: Double? = nil, pricing: ModelPricing? = nil
    ) {
        self.id = id
        self.name = name
        self.displayName = displayName
        self.maxTokens = maxTokens
        self.supportsStreaming = supportsStreaming
        self.source = source
        self.capabilities = capabilities
        self.lastSyncedAt = lastSyncedAt
        self.pricing = pricing
    }
}

public enum ProviderType: String, Codable, Sendable, Hashable, CaseIterable {
    case openAICompatible = "openai-compatible"
    case anthropic
    case googleGemini = "google-gemini"
}

public enum ProviderProtocol: String, Codable, Sendable, Hashable, CaseIterable {
    case openAIChatCompletions = "openai-chat-completions"
    case openAIResponses = "openai-responses"
    case openAICompatibleChat = "openai-compatible-chat"
    case anthropicMessages = "anthropic-messages"
    case geminiGenerateContent = "gemini-generate-content"
}

public enum ProviderAuthType: String, Codable, Sendable, Hashable, CaseIterable {
    case bearer
    case apiKeyHeader = "api-key-header"
    case queryParam = "query-param"
    case none
}

public struct ProviderAuth: Codable, Sendable, Hashable {
    public var type: ProviderAuthType
    public var headerName: String?

    public init(type: ProviderAuthType, headerName: String? = nil) {
        self.type = type
        self.headerName = headerName
    }
}

public struct ProviderEndpoints: Codable, Sendable, Hashable {
    public var chat: String
    public var responses: String?

    public init(chat: String, responses: String? = nil) {
        self.chat = chat
        self.responses = responses
    }
}

public struct ProviderDefaults: Codable, Sendable, Hashable {
    public var temperature: Double?
    public var maxTokens: Int?

    public init(temperature: Double? = nil, maxTokens: Int? = nil) {
        self.temperature = temperature
        self.maxTokens = maxTokens
    }
}

public struct ProviderConfig: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var type: ProviderType
    public var `protocol`: ProviderProtocol?
    public var baseUrl: String
    public var auth: ProviderAuth
    public var apiKey: String
    public var endpoints: ProviderEndpoints
    public var models: [ProviderModel]
    public var defaults: ProviderDefaults?
    public var isBuiltIn: Bool
    public var customHeaders: OrderedHeaders?

    public init(
        id: String, name: String, type: ProviderType, protocol: ProviderProtocol? = nil, baseUrl: String,
        auth: ProviderAuth, apiKey: String, endpoints: ProviderEndpoints, models: [ProviderModel] = [],
        defaults: ProviderDefaults? = nil, isBuiltIn: Bool = false, customHeaders: OrderedHeaders? = nil
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.protocol = `protocol`
        self.baseUrl = baseUrl
        self.auth = auth
        self.apiKey = apiKey
        self.endpoints = endpoints
        self.models = models
        self.defaults = defaults
        self.isBuiltIn = isBuiltIn
        self.customHeaders = customHeaders
    }
}

/// Whether the provider type supports user-managed model lists.
public func supportsModelSelection(_ type: ProviderType) -> Bool { true }

public func defaultProtocol(for type: ProviderType, providerName: String? = nil) -> ProviderProtocol {
    switch type {
    case .anthropic: .anthropicMessages
    case .googleGemini: .geminiGenerateContent
    case .openAICompatible: providerName == "OpenAI" ? .openAIChatCompletions : .openAICompatibleChat
    }
}

public func resolveProviderProtocol(_ provider: ProviderConfig) -> ProviderProtocol {
    if provider.type == .anthropic { return .anthropicMessages }
    if provider.type == .googleGemini { return .geminiGenerateContent }
    switch provider.protocol {
    case .openAIChatCompletions, .openAIResponses, .openAICompatibleChat:
        return provider.protocol!
    default:
        return defaultProtocol(for: provider.type, providerName: provider.name)
    }
}
