import Foundation

public struct ComposerRequestFields: Sendable, Hashable {
    public var messages: [NormalizedMessage]
    public var systemPrompt: String
    public var temperature: Double
    public var maxTokens: Int
    public var topP: Double
    public var topK: Int
    public var frequencyPenalty: Double
    public var presencePenalty: Double
    public var paramEnabled: ParamEnabledState
    public var stream: Bool
    public var thinkingEnabled: Bool
    public var thinkingBudgetTokens: Int
    public var effort: String
    public var reasoningMode: String
    public var verbosity: String

    public init(
        messages: [NormalizedMessage], systemPrompt: String, temperature: Double, maxTokens: Int, topP: Double,
        topK: Int, frequencyPenalty: Double, presencePenalty: Double, paramEnabled: ParamEnabledState, stream: Bool,
        thinkingEnabled: Bool, thinkingBudgetTokens: Int, effort: String, reasoningMode: String, verbosity: String
    ) {
        self.messages = messages
        self.systemPrompt = systemPrompt
        self.temperature = temperature
        self.maxTokens = maxTokens
        self.topP = topP
        self.topK = topK
        self.frequencyPenalty = frequencyPenalty
        self.presencePenalty = presencePenalty
        self.paramEnabled = paramEnabled
        self.stream = stream
        self.thinkingEnabled = thinkingEnabled
        self.thinkingBudgetTokens = thinkingBudgetTokens
        self.effort = effort
        self.reasoningMode = reasoningMode
        self.verbosity = verbosity
    }
}

public func isSendableMessage(_ message: NormalizedMessage) -> Bool {
    !message.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || message.hasAttachments
}

public func filterComposerMessages(_ messages: [NormalizedMessage]) -> [NormalizedMessage] {
    messages.filter(isSendableMessage)
}

func normalizeOptionalParam(_ value: String) -> String? {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
}

func resolveOptionalLevel(_ value: String, support: LevelSupport?) -> String? {
    guard let support, let normalized = normalizeOptionalParam(value), normalized != support.defaultLevel,
        support.levels.contains(normalized)
    else { return nil }
    return normalized
}

public func buildNormalizedRequestFromComposer(
    _ composer: ComposerRequestFields, modelId: String, messages: [NormalizedMessage]? = nil
) -> NormalizedRequest {
    let enabled = composer.paramEnabled
    let messages = messages ?? filterComposerMessages(composer.messages)
    return NormalizedRequest(
        messages: messages, model: modelId,
        temperature: enabled.temperature ? composer.temperature : nil,
        maxTokens: enabled.maxTokens ? composer.maxTokens : nil,
        topP: enabled.topP ? composer.topP : nil,
        topK: enabled.topK && composer.topK > 0 ? composer.topK : nil,
        frequencyPenalty: enabled.frequencyPenalty ? composer.frequencyPenalty : nil,
        presencePenalty: enabled.presencePenalty ? composer.presencePenalty : nil,
        stream: composer.stream,
        systemPrompt: composer.systemPrompt.isEmpty ? nil : composer.systemPrompt,
        thinking: composer.thinkingEnabled
            ? ThinkingConfig(enabled: true, budgetTokens: composer.thinkingBudgetTokens) : nil,
        effort: normalizeOptionalParam(composer.effort),
        reasoningMode: normalizeOptionalParam(composer.reasoningMode),
        verbosity: normalizeOptionalParam(composer.verbosity))
}

public func buildCompatibleRequestFromComposer(
    composer: ComposerRequestFields, messages: [NormalizedMessage], model: ProviderModel?, provider: ProviderConfig,
    selectedModelId: String?, streamOverride: Bool? = nil
) -> RequestCompatibilityResult {
    let modelId = model?.id ?? selectedModelId ?? ""
    let capabilities = resolveModelCapabilities(provider, modelId: modelId)
    var request = buildNormalizedRequestFromComposer(composer, modelId: modelId, messages: messages)
    request.stream = (streamOverride ?? composer.stream) && capabilities.streaming
    request.effort = resolveOptionalLevel(composer.effort, support: capabilities.params.effort)
    request.reasoningMode = resolveOptionalLevel(composer.reasoningMode, support: capabilities.params.reasoningMode)
    request.verbosity = resolveOptionalLevel(composer.verbosity, support: capabilities.params.verbosity)
    return filterRequestByCapabilities(request, capabilities: capabilities)
}
