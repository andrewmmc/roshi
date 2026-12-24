import Foundation

/// Sampling / output params that are optional in modern model APIs.
public enum OptionalParamKey: String, Codable, Sendable, CaseIterable {
    case temperature, maxTokens, topP, topK, frequencyPenalty, presencePenalty
}

public struct ParamEnabledState: Codable, Sendable, Hashable {
    public var temperature: Bool
    public var maxTokens: Bool
    public var topP: Bool
    public var topK: Bool
    public var frequencyPenalty: Bool
    public var presencePenalty: Bool

    public init(
        temperature: Bool, maxTokens: Bool, topP: Bool, topK: Bool, frequencyPenalty: Bool,
        presencePenalty: Bool
    ) {
        self.temperature = temperature
        self.maxTokens = maxTokens
        self.topP = topP
        self.topK = topK
        self.frequencyPenalty = frequencyPenalty
        self.presencePenalty = presencePenalty
    }

    public subscript(key: OptionalParamKey) -> Bool {
        get {
            switch key {
            case .temperature: temperature
            case .maxTokens: maxTokens
            case .topP: topP
            case .topK: topK
            case .frequencyPenalty: frequencyPenalty
            case .presencePenalty: presencePenalty
            }
        }
        set {
            switch key {
            case .temperature: temperature = newValue
            case .maxTokens: maxTokens = newValue
            case .topP: topP = newValue
            case .topK: topK = newValue
            case .frequencyPenalty: frequencyPenalty = newValue
            case .presencePenalty: presencePenalty = newValue
            }
        }
    }

    /// New composers omit optional params unless the user opts in.
    public static let `default` = ParamEnabledState(
        temperature: false, maxTokens: false, topP: false, topK: false, frequencyPenalty: false,
        presencePenalty: false)

    /// Legacy snapshots always sent these fields (except topK, which used 0 = omit).
    public static let legacy = ParamEnabledState(
        temperature: true, maxTokens: true, topP: true, topK: false, frequencyPenalty: true,
        presencePenalty: true)
}

/// Partial enable flags as stored on older snapshots, where any key may be absent.
public struct PartialParamEnabledState: Codable, Sendable, Hashable {
    public var temperature: Bool?
    public var maxTokens: Bool?
    public var topP: Bool?
    public var topK: Bool?
    public var frequencyPenalty: Bool?
    public var presencePenalty: Bool?

    public init(
        temperature: Bool? = nil, maxTokens: Bool? = nil, topP: Bool? = nil, topK: Bool? = nil,
        frequencyPenalty: Bool? = nil, presencePenalty: Bool? = nil
    ) {
        self.temperature = temperature
        self.maxTokens = maxTokens
        self.topP = topP
        self.topK = topK
        self.frequencyPenalty = frequencyPenalty
        self.presencePenalty = presencePenalty
    }

    public init(_ full: ParamEnabledState) {
        self.init(
            temperature: full.temperature, maxTokens: full.maxTokens, topP: full.topP, topK: full.topK,
            frequencyPenalty: full.frequencyPenalty, presencePenalty: full.presencePenalty)
    }
}

public func resolveParamEnabled(
    _ value: PartialParamEnabledState?, fallback: ParamEnabledState = .legacy
) -> ParamEnabledState {
    ParamEnabledState(
        temperature: value?.temperature ?? fallback.temperature,
        maxTokens: value?.maxTokens ?? fallback.maxTokens,
        topP: value?.topP ?? fallback.topP,
        topK: value?.topK ?? fallback.topK,
        frequencyPenalty: value?.frequencyPenalty ?? fallback.frequencyPenalty,
        presencePenalty: value?.presencePenalty ?? fallback.presencePenalty)
}

/// Derive enable flags from which optional fields were present on a request.
public func paramEnabledFromRequest(_ request: NormalizedRequest) -> ParamEnabledState {
    ParamEnabledState(
        temperature: request.temperature != nil,
        maxTokens: request.maxTokens != nil,
        topP: request.topP != nil,
        topK: (request.topK ?? 0) > 0,
        frequencyPenalty: request.frequencyPenalty != nil,
        presencePenalty: request.presencePenalty != nil)
}
