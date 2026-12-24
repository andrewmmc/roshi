import Foundation

private let unsupportedSamplingReason = "request.reasonUnsupportedSampling"

private func effort(_ levels: [String], _ defaultLevel: String, _ wireName: String) -> LevelSupport {
    LevelSupport(levels: levels, defaultLevel: defaultLevel, wireName: wireName)
}

public let anthropicOpus47PlusCapabilities = ModelCapabilities(
    streaming: true, inputModalities: [.text, .image, .pdf], outputModalities: [.text],
    tokenLimits: TokenLimits(context: 1_000_000, output: 128_000),
    params: CapabilityParams(
        temperature: .unsupported(reason: unsupportedSamplingReason),
        topP: .unsupported(reason: unsupportedSamplingReason),
        topK: .unsupported(reason: unsupportedSamplingReason),
        maxTokens: MaxTokensSupport(supported: true, wireName: .maxTokens),
        thinking: ThinkingSupport(modes: [.adaptive], defaultMode: .off),
        effort: effort(["low", "medium", "high", "xhigh", "max"], "high", "output_config.effort")),
    quirks: ["request.quirkSamplingMustOmit", "request.quirkAdaptiveThinkingOnly"])

public let anthropicAdaptiveCapabilities: ModelCapabilities = {
    var caps = anthropicOpus47PlusCapabilities
    caps.params.temperature = .unsupported(reason: unsupportedSamplingReason)
    caps.params.topP = .unsupported(reason: unsupportedSamplingReason)
    caps.params.topK = .unsupported(reason: unsupportedSamplingReason)
    return caps
}()

public let gpt5FamilyCapabilities = ModelCapabilities(
    streaming: true, inputModalities: [.text, .image, .pdf], outputModalities: [.text],
    tokenLimits: TokenLimits(context: 1_050_000, output: 128_000),
    params: CapabilityParams(
        temperature: .unsupported(reason: "request.reasonGpt5UseEffortVerbosity"),
        topP: .unsupported(reason: "request.reasonGpt5UseEffortVerbosity"),
        frequencyPenalty: .unsupported(reason: "request.reasonGpt5NoLegacyPenalties"),
        presencePenalty: .unsupported(reason: "request.reasonGpt5NoLegacyPenalties"),
        maxTokens: MaxTokensSupport(supported: true, wireName: .maxCompletionTokens),
        effort: effort(["none", "low", "medium", "high", "xhigh"], "medium", "reasoning.effort"),
        verbosity: effort(["low", "medium", "high"], "medium", "text.verbosity")),
    quirks: ["request.quirkResponsesApiRecommended"])

private let nonReasoningTemperature = ParamSupport.supported(min: 0, max: 2, default: 1, requiresEffort: "none")
private let nonReasoningTopP = ParamSupport.supported(min: 0, max: 1, requiresEffort: "none")

public let gpt5NonReasoningSamplingCapabilities: ModelCapabilities = {
    var caps = gpt5FamilyCapabilities
    caps.params.temperature = nonReasoningTemperature
    caps.params.topP = nonReasoningTopP
    return caps
}()

public let gpt56FamilyCapabilities: ModelCapabilities = {
    var caps = gpt5NonReasoningSamplingCapabilities
    caps.params.effort = effort(["none", "low", "medium", "high", "xhigh", "max"], "medium", "reasoning.effort")
    caps.params.reasoningMode = effort(["standard", "pro"], "standard", "reasoning.mode")
    return caps
}()

public let gpt6FamilyCapabilities: ModelCapabilities = {
    var caps = gpt56FamilyCapabilities
    caps.params.temperature = .unsupported(reason: unsupportedSamplingReason)
    caps.params.topP = .unsupported(reason: unsupportedSamplingReason)
    caps.params.frequencyPenalty = .unsupported()
    caps.params.presencePenalty = .unsupported()
    caps.params.effort = effort(["low", "medium", "high", "xhigh", "max"], "medium", "reasoning.effort")
    return caps
}()

public let gpt63FamilyCapabilities: ModelCapabilities = {
    var caps = gpt6FamilyCapabilities
    caps.params.reasoningMode = nil
    return caps
}()

private let anthropicDefaultThinkingCapabilities: ModelCapabilities = {
    var caps = anthropicAdaptiveCapabilities
    caps.params.thinking = ThinkingSupport(modes: [.adaptive], defaultMode: .adaptive)
    return caps
}()

public let openAIReasoningChatCapabilities = ModelCapabilities(
    streaming: true, inputModalities: [.text, .image, .pdf], outputModalities: [.text],
    tokenLimits: TokenLimits(context: 200_000, output: 100_000),
    params: CapabilityParams(
        temperature: .unsupported(reason: unsupportedSamplingReason),
        topP: .unsupported(reason: unsupportedSamplingReason),
        frequencyPenalty: .unsupported(reason: unsupportedSamplingReason),
        presencePenalty: .unsupported(reason: unsupportedSamplingReason),
        maxTokens: MaxTokensSupport(supported: true, wireName: .maxCompletionTokens),
        effort: effort(["low", "medium", "high"], "medium", "reasoning.effort")),
    quirks: ["request.quirkResponsesApiRecommended"])

public let gpt5OriginalCapabilities: ModelCapabilities = {
    var caps = gpt5FamilyCapabilities
    caps.params.effort = effort(["minimal", "low", "medium", "high"], "medium", "reasoning.effort")
    return caps
}()

public let gpt5ProCapabilities: ModelCapabilities = {
    var caps = gpt5FamilyCapabilities
    caps.params.effort = effort(["high"], "high", "reasoning.effort")
    return caps
}()

public let gpt51Capabilities: ModelCapabilities = {
    var caps = gpt5FamilyCapabilities
    caps.params.effort = effort(["none", "low", "medium", "high"], "medium", "reasoning.effort")
    return caps
}()

public let gpt5XProCapabilities: ModelCapabilities = {
    var caps = gpt5FamilyCapabilities
    caps.params.effort = effort(["medium", "high", "xhigh"], "high", "reasoning.effort")
    return caps
}()

public let gpt55ProCapabilities: ModelCapabilities = {
    var caps = gpt5XProCapabilities
    caps.streaming = false
    caps.quirks = (caps.quirks ?? []) + ["request.quirkGpt55ProNoStreaming"]
    return caps
}()

public let geminiDefaultCapabilities = ModelCapabilities(
    streaming: true, inputModalities: [.text, .image, .pdf, .audio, .video], outputModalities: [.text],
    params: CapabilityParams(
        temperature: .supported(min: 0, max: 2, default: 1),
        topP: .supported(min: 0, max: 1),
        topK: .supported(min: 0),
        frequencyPenalty: .supported(min: 0, max: 2),
        presencePenalty: .supported(min: 0, max: 2),
        maxTokens: MaxTokensSupport(supported: true, wireName: .geminiMaxOutputTokens),
        thinking: ThinkingSupport(modes: [.enabled], defaultMode: .off)))

func geminiThinkingLevelCapabilities(levels: [String], defaultLevel: String) -> ModelCapabilities {
    var caps = geminiDefaultCapabilities
    caps.params.thinking = ThinkingSupport(modes: [.adaptive], defaultMode: .adaptive)
    caps.params.effort = effort(levels, defaultLevel, "generationConfig.thinkingConfig.thinkingLevel")
    return caps
}

public let gemini3Capabilities = geminiThinkingLevelCapabilities(
    levels: ["minimal", "low", "medium", "high"], defaultLevel: "high")

public let modelCapabilityOverrides: [String: ModelCapabilities] = [
    "gpt-5.5-pro": gpt55ProCapabilities,
    "gpt-5.5-pro-2026-04-23": gpt55ProCapabilities,
]

public struct ModelCapabilityPattern: Sendable {
    public var pattern: String
    public var capabilities: ModelCapabilities
}

public let modelCapabilityPatterns: [ModelCapabilityPattern] = {
    var claude56 = anthropicDefaultThinkingCapabilities
    claude56.params.effort = effort(["low", "medium", "high", "xhigh", "max"], "medium", "output_config.effort")

    var claude46 = anthropicAdaptiveCapabilities
    claude46.params.temperature = .supported(min: 0, max: 1, default: 1, disabledWhileThinking: true)
    claude46.params.topP = .supported(min: 0, max: 1, disabledWhileThinking: true)
    claude46.params.topK = .supported(min: 0, disabledWhileThinking: true)
    claude46.params.effort = effort(["low", "medium", "high", "max"], "high", "output_config.effort")
    claude46.quirks = ["request.quirkAdaptiveThinkingOnly"]

    var gpt6Sampling = gpt6FamilyCapabilities
    gpt6Sampling.params.temperature = nonReasoningTemperature
    gpt6Sampling.params.topP = nonReasoningTopP
    gpt6Sampling.params.effort = effort(
        ["none", "low", "medium", "high", "xhigh", "max"], "medium", "reasoning.effort")

    return [
        ModelCapabilityPattern(pattern: #"^claude-(?:opus|sonnet|haiku)-5-[56](?:-|$)"#, capabilities: claude56),
        ModelCapabilityPattern(
            pattern: #"^claude-opus-4-(?:[7-9]|\d{2})(?:-|$)"#, capabilities: anthropicOpus47PlusCapabilities),
        ModelCapabilityPattern(
            pattern: #"^claude-(?:opus|sonnet|haiku|fable|mythos)-(?:[5-9]|\d{2})(?:-|$)"#,
            capabilities: anthropicDefaultThinkingCapabilities),
        ModelCapabilityPattern(pattern: #"^claude-(?:opus|sonnet)-4-6(?:-|$)"#, capabilities: claude46),
        ModelCapabilityPattern(pattern: #"^gpt-6\.3(?:\.|-|$)"#, capabilities: gpt63FamilyCapabilities),
        ModelCapabilityPattern(pattern: #"^gpt-6(?:\.1-terra|-(?:sol|luna))(?:-|$)"#, capabilities: gpt6Sampling),
        ModelCapabilityPattern(pattern: #"^gpt-6(?:\.|-|$)"#, capabilities: gpt6FamilyCapabilities),
        ModelCapabilityPattern(pattern: #"^gpt-5\.5-pro(?:-|$)"#, capabilities: gpt55ProCapabilities),
        ModelCapabilityPattern(pattern: #"^gpt-5\.\d+-pro(?:-|$)"#, capabilities: gpt5XProCapabilities),
        ModelCapabilityPattern(pattern: #"^gpt-5\.6(?!-pro(?:-|$))(?:-|$)"#, capabilities: gpt56FamilyCapabilities),
        ModelCapabilityPattern(
            pattern: #"^gpt-5\.[245](?!-pro(?:-|$))(?:-|$)"#, capabilities: gpt5NonReasoningSamplingCapabilities),
        ModelCapabilityPattern(pattern: #"^gpt-5-pro(?:-|$)"#, capabilities: gpt5ProCapabilities),
        ModelCapabilityPattern(
            pattern: #"^gpt-5(?:-(?:mini|nano))?(?:-\d{4}-\d{2}-\d{2})?$"#, capabilities: gpt5OriginalCapabilities),
        ModelCapabilityPattern(pattern: #"^gpt-5\.1(?!-codex-max)(?:-|$)"#, capabilities: gpt51Capabilities),
        ModelCapabilityPattern(pattern: #"^gpt-5(?:\.|-|$)"#, capabilities: gpt5FamilyCapabilities),
        ModelCapabilityPattern(pattern: #"^o\d(?:-|$)"#, capabilities: openAIReasoningChatCapabilities),
        ModelCapabilityPattern(
            pattern: #"^gemini-helium(?:-|$)"#,
            capabilities: geminiThinkingLevelCapabilities(
                levels: ["minimal", "low", "medium", "high", "xhigh"], defaultLevel: "high")),
        ModelCapabilityPattern(
            pattern: #"^gemini-(?:4-carbon|3\.8-flash|flash-latest)(?:-|$)"#,
            capabilities: geminiThinkingLevelCapabilities(levels: ["low", "medium", "high"], defaultLevel: "medium")),
        ModelCapabilityPattern(
            pattern: #"^gemini-(?:[4-9]|\d{2,})(?:[.-]|$)"#,
            capabilities: geminiThinkingLevelCapabilities(
                levels: ["low", "medium", "high", "xhigh"], defaultLevel: "high")),
        ModelCapabilityPattern(
            pattern: #"^gemini-(?:3\.[15]-flash-lite|flash-lite-latest)(?:-|$)"#,
            capabilities: geminiThinkingLevelCapabilities(
                levels: ["minimal", "low", "medium", "high"], defaultLevel: "minimal")),
        ModelCapabilityPattern(
            pattern: #"^gemini-3\.6-flash(?:-|$)"#,
            capabilities: geminiThinkingLevelCapabilities(
                levels: ["minimal", "low", "medium", "high"], defaultLevel: "medium")),
        ModelCapabilityPattern(pattern: #"^gemini-3-flash-preview(?:-|$)"#, capabilities: gemini3Capabilities),
        ModelCapabilityPattern(
            pattern: #"^gemini-(?:3\.1-pro|pro-latest)(?:-|$)"#,
            capabilities: geminiThinkingLevelCapabilities(levels: ["low", "medium", "high"], defaultLevel: "high")),
        ModelCapabilityPattern(
            pattern: #"^gemini-3-pro(?:-|$)"#,
            capabilities: geminiThinkingLevelCapabilities(levels: ["low", "high"], defaultLevel: "high")),
        ModelCapabilityPattern(pattern: #"^gemini-(?:[3-9]|\d{2,})(?:[.-]|$)"#, capabilities: gemini3Capabilities),
        ModelCapabilityPattern(pattern: #"^gemini-"#, capabilities: geminiDefaultCapabilities),
    ]
}()
