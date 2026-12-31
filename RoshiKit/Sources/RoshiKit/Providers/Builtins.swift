import Foundation

public struct BuiltinProvider: Sendable, Hashable {
    public var name: String
    public var type: ProviderType
    public var `protocol`: ProviderProtocol
    public var baseUrl: String
    public var auth: ProviderAuth
    public var endpoints: ProviderEndpoints
    public var defaults: ProviderDefaults
}

public let builtinProviders: [BuiltinProvider] = [
    BuiltinProvider(
        name: "OpenAI", type: .openAICompatible, protocol: .openAIChatCompletions,
        baseUrl: "https://api.openai.com/v1", auth: ProviderAuth(type: .bearer),
        endpoints: ProviderEndpoints(chat: "/chat/completions", responses: "/responses"),
        defaults: ProviderDefaults(temperature: Defaults.temperature, maxTokens: Defaults.maxTokens)),
    BuiltinProvider(
        name: "Anthropic", type: .anthropic, protocol: .anthropicMessages, baseUrl: "https://api.anthropic.com/v1",
        auth: ProviderAuth(type: .apiKeyHeader, headerName: "x-api-key"),
        endpoints: ProviderEndpoints(chat: "/messages"),
        defaults: ProviderDefaults(temperature: 1, maxTokens: 4096)),
    BuiltinProvider(
        name: "Google Gemini", type: .googleGemini, protocol: .geminiGenerateContent,
        baseUrl: "https://generativelanguage.googleapis.com",
        auth: ProviderAuth(type: .apiKeyHeader, headerName: "x-goog-api-key"),
        endpoints: ProviderEndpoints(chat: "/v1beta/models"),
        defaults: ProviderDefaults(temperature: 1, maxTokens: 4096)),
    BuiltinProvider(
        name: "OpenRouter", type: .openAICompatible, protocol: .openAICompatibleChat,
        baseUrl: "https://openrouter.ai/api/v1", auth: ProviderAuth(type: .bearer),
        endpoints: ProviderEndpoints(chat: "/chat/completions"),
        defaults: ProviderDefaults(temperature: Defaults.temperature, maxTokens: Defaults.maxTokens)),
]

public let maxCustomProviders = 3

public func createCustomProviderTemplate() -> ProviderConfig {
    ProviderConfig(
        id: makeID(), name: "", type: .openAICompatible, protocol: .openAICompatibleChat, baseUrl: "",
        auth: ProviderAuth(type: .bearer), apiKey: "",
        endpoints: ProviderEndpoints(chat: "/chat/completions", responses: "/responses"),
        models: [ProviderModel(id: "", name: "", displayName: "", supportsStreaming: true, source: .manual)],
        defaults: ProviderDefaults(temperature: Defaults.temperature, maxTokens: Defaults.maxTokens), isBuiltIn: false,
        customHeaders: OrderedHeaders())
}
