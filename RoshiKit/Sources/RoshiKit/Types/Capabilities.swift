import Foundation

public enum ModelModality: String, Codable, Sendable, Hashable, CaseIterable {
    case text, image, pdf, audio, video
}

/// Whether a sampling parameter is accepted. `reason` values are localization keys.
public enum ParamSupport: Sendable, Hashable {
    case supported(
        min: Double? = nil, max: Double? = nil, default: Double? = nil, requiresEffort: String? = nil,
        disabledWhileThinking: Bool = false)
    case unsupported(reason: String? = nil)
    case defaultOnly(default: Double, reason: String? = nil)

    public var isSupported: Bool {
        if case .supported = self { return true }
        return false
    }
}

extension ParamSupport: Codable {
    private enum CodingKeys: String, CodingKey {
        case supported, min, max, `default`, requiresEffort, disabledWhileThinking, reason
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let flag = try? container.decode(Bool.self, forKey: .supported) {
            if flag {
                self = .supported(
                    min: try container.decodeIfPresent(Double.self, forKey: .min),
                    max: try container.decodeIfPresent(Double.self, forKey: .max),
                    default: try container.decodeIfPresent(Double.self, forKey: .default),
                    requiresEffort: try container.decodeIfPresent(String.self, forKey: .requiresEffort),
                    disabledWhileThinking: try container.decodeIfPresent(Bool.self, forKey: .disabledWhileThinking)
                        ?? false)
            } else {
                self = .unsupported(reason: try container.decodeIfPresent(String.self, forKey: .reason))
            }
        } else {
            self = .defaultOnly(
                default: try container.decode(Double.self, forKey: .default),
                reason: try container.decodeIfPresent(String.self, forKey: .reason))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .supported(let min, let max, let def, let requiresEffort, let disabledWhileThinking):
            try container.encode(true, forKey: .supported)
            try container.encodeIfPresent(min, forKey: .min)
            try container.encodeIfPresent(max, forKey: .max)
            try container.encodeIfPresent(def, forKey: .default)
            try container.encodeIfPresent(requiresEffort, forKey: .requiresEffort)
            if disabledWhileThinking { try container.encode(true, forKey: .disabledWhileThinking) }
        case .unsupported(let reason):
            try container.encode(false, forKey: .supported)
            try container.encodeIfPresent(reason, forKey: .reason)
        case .defaultOnly(let def, let reason):
            try container.encode("default-only", forKey: .supported)
            try container.encode(def, forKey: .default)
            try container.encodeIfPresent(reason, forKey: .reason)
        }
    }
}

public enum MaxTokensWireName: String, Codable, Sendable, Hashable {
    case maxTokens = "max_tokens"
    case maxOutputTokens = "max_output_tokens"
    case maxCompletionTokens = "max_completion_tokens"
    case geminiMaxOutputTokens = "maxOutputTokens"
    case anthropicMaxTokens = "max_tokens_anthropic"
}

public struct MaxTokensSupport: Codable, Sendable, Hashable {
    public var supported: Bool
    public var wireName: MaxTokensWireName

    public init(supported: Bool, wireName: MaxTokensWireName) {
        self.supported = supported
        self.wireName = wireName
    }
}

public enum ThinkingMode: String, Codable, Sendable, Hashable {
    case adaptive, enabled
}

public enum ThinkingDefaultMode: String, Codable, Sendable, Hashable {
    case off, adaptive, enabled
}

public struct ThinkingBudget: Codable, Sendable, Hashable {
    public var min: Int
    public var defaultMaxTokens: Int

    public init(min: Int, defaultMaxTokens: Int) {
        self.min = min
        self.defaultMaxTokens = defaultMaxTokens
    }
}

public struct ThinkingSupport: Codable, Sendable, Hashable {
    public var modes: [ThinkingMode]
    public var defaultMode: ThinkingDefaultMode
    public var budget: ThinkingBudget?

    public init(modes: [ThinkingMode], defaultMode: ThinkingDefaultMode, budget: ThinkingBudget? = nil) {
        self.modes = modes
        self.defaultMode = defaultMode
        self.budget = budget
    }
}

/// Shared shape for effort, verbosity and reasoning-mode level pickers.
public struct LevelSupport: Codable, Sendable, Hashable {
    public var levels: [String]
    public var defaultLevel: String
    public var wireName: String

    public init(levels: [String], defaultLevel: String, wireName: String) {
        self.levels = levels
        self.defaultLevel = defaultLevel
        self.wireName = wireName
    }
}

public typealias EffortSupport = LevelSupport
public typealias VerbositySupport = LevelSupport
public typealias ReasoningModeSupport = LevelSupport

public struct TokenLimits: Codable, Sendable, Hashable {
    public var context: Int?
    public var output: Int?

    public init(context: Int? = nil, output: Int? = nil) {
        self.context = context
        self.output = output
    }
}

public struct CapabilityParams: Codable, Sendable, Hashable {
    public var temperature: ParamSupport?
    public var topP: ParamSupport?
    public var topK: ParamSupport?
    public var frequencyPenalty: ParamSupport?
    public var presencePenalty: ParamSupport?
    public var maxTokens: MaxTokensSupport?
    public var thinking: ThinkingSupport?
    public var effort: EffortSupport?
    public var reasoningMode: ReasoningModeSupport?
    public var verbosity: VerbositySupport?

    public init(
        temperature: ParamSupport? = nil, topP: ParamSupport? = nil, topK: ParamSupport? = nil,
        frequencyPenalty: ParamSupport? = nil, presencePenalty: ParamSupport? = nil,
        maxTokens: MaxTokensSupport? = nil, thinking: ThinkingSupport? = nil, effort: EffortSupport? = nil,
        reasoningMode: ReasoningModeSupport? = nil, verbosity: VerbositySupport? = nil
    ) {
        self.temperature = temperature
        self.topP = topP
        self.topK = topK
        self.frequencyPenalty = frequencyPenalty
        self.presencePenalty = presencePenalty
        self.maxTokens = maxTokens
        self.thinking = thinking
        self.effort = effort
        self.reasoningMode = reasoningMode
        self.verbosity = verbosity
    }
}

public struct ModelCapabilities: Codable, Sendable, Hashable {
    public var streaming: Bool
    public var inputModalities: [ModelModality]
    public var outputModalities: [ModelModality]
    public var canonicalModelId: String?
    public var tokenLimits: TokenLimits?
    public var params: CapabilityParams
    /// Localization keys describing provider quirks.
    public var quirks: [String]?

    public init(
        streaming: Bool, inputModalities: [ModelModality], outputModalities: [ModelModality],
        canonicalModelId: String? = nil, tokenLimits: TokenLimits? = nil, params: CapabilityParams,
        quirks: [String]? = nil
    ) {
        self.streaming = streaming
        self.inputModalities = inputModalities
        self.outputModalities = outputModalities
        self.canonicalModelId = canonicalModelId
        self.tokenLimits = tokenLimits
        self.params = params
        self.quirks = quirks
    }
}

/// Partial capabilities stored on a provider model to override resolved values.
public struct ModelCapabilityOverrides: Codable, Sendable, Hashable {
    public var streaming: Bool?
    public var inputModalities: [ModelModality]?
    public var outputModalities: [ModelModality]?
    public var canonicalModelId: String?
    public var tokenLimits: TokenLimits?
    public var params: CapabilityParams?
    public var quirks: [String]?

    public init(
        streaming: Bool? = nil, inputModalities: [ModelModality]? = nil, outputModalities: [ModelModality]? = nil,
        canonicalModelId: String? = nil, tokenLimits: TokenLimits? = nil, params: CapabilityParams? = nil,
        quirks: [String]? = nil
    ) {
        self.streaming = streaming
        self.inputModalities = inputModalities
        self.outputModalities = outputModalities
        self.canonicalModelId = canonicalModelId
        self.tokenLimits = tokenLimits
        self.params = params
        self.quirks = quirks
    }
}

/// Resolve conditions once for both the composer controls and outgoing requests.
public func resolveParamSupport(
    _ support: ParamSupport?, effort: String?, thinking: ThinkingConfig?
) -> ParamSupport? {
    guard case .supported(_, _, _, let requiresEffort, let disabledWhileThinking) = support else {
        return support
    }
    if let requiresEffort, effort != requiresEffort {
        return .unsupported(reason: "request.reasonSamplingRequiresNoReasoning")
    }
    if disabledWhileThinking, thinking?.enabled == true {
        return .unsupported(reason: "request.reasonThinkingSampling")
    }
    return support
}

public func defaultCapabilities(for type: ProviderType) -> ModelCapabilities {
    switch type {
    case .anthropic:
        return ModelCapabilities(
            streaming: true, inputModalities: [.text, .image, .pdf], outputModalities: [.text],
            params: CapabilityParams(
                temperature: .supported(min: 0, max: 1, default: 1, disabledWhileThinking: true),
                topP: .supported(min: 0, max: 1, disabledWhileThinking: true),
                topK: .supported(min: 0, disabledWhileThinking: true),
                maxTokens: MaxTokensSupport(supported: true, wireName: .maxTokens),
                thinking: ThinkingSupport(
                    modes: [.enabled], defaultMode: .off, budget: ThinkingBudget(min: 1024, defaultMaxTokens: 4096))))
    case .googleGemini:
        return ModelCapabilities(
            streaming: true, inputModalities: [.text, .image, .pdf, .audio, .video], outputModalities: [.text],
            params: CapabilityParams(
                temperature: .supported(min: 0, max: 2, default: 1),
                topP: .supported(min: 0, max: 1),
                topK: .supported(min: 0),
                frequencyPenalty: .supported(min: 0, max: 2),
                presencePenalty: .supported(min: 0, max: 2),
                maxTokens: MaxTokensSupport(supported: true, wireName: .geminiMaxOutputTokens),
                thinking: ThinkingSupport(modes: [.enabled], defaultMode: .off)))
    case .openAICompatible:
        return ModelCapabilities(
            streaming: true, inputModalities: [.text, .image, .pdf], outputModalities: [.text],
            params: CapabilityParams(
                temperature: .supported(min: 0, max: 2, default: 1),
                topP: .supported(min: 0, max: 1),
                frequencyPenalty: .supported(min: -2, max: 2),
                presencePenalty: .supported(min: -2, max: 2),
                maxTokens: MaxTokensSupport(supported: true, wireName: .maxTokens)))
    }
}
