import Foundation

public enum EvalRunStatus: String, Codable, Sendable, Hashable {
    case pending, streaming, success, partial, error, cancelled
}

public struct EvalRunner: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var providerId: String
    public var providerName: String
    public var modelId: String
    /// Display label, e.g. "OpenAI / gpt-5"
    public var label: String

    public init(id: String = makeID(), providerId: String, providerName: String, modelId: String, label: String) {
        self.id = id
        self.providerId = providerId
        self.providerName = providerName
        self.modelId = modelId
        self.label = label
    }
}

public struct EvalMetrics: Codable, Sendable, Hashable {
    public var durationMs: Double?
    /// Time to first token, in ms. nil when not streaming or not measurable.
    public var ttftMs: Double?
    public var tokensPerSec: Double?
    public var promptTokens: Int?
    public var completionTokens: Int?
    public var totalTokens: Int?
    public var costUsd: Double?
    public var responseChars: Int?
    public var finishReason: String?
    public var statusCode: Int?

    public init(
        durationMs: Double? = nil, ttftMs: Double? = nil, tokensPerSec: Double? = nil, promptTokens: Int? = nil,
        completionTokens: Int? = nil, totalTokens: Int? = nil, costUsd: Double? = nil, responseChars: Int? = nil,
        finishReason: String? = nil, statusCode: Int? = nil
    ) {
        self.durationMs = durationMs
        self.ttftMs = ttftMs
        self.tokensPerSec = tokensPerSec
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.totalTokens = totalTokens
        self.costUsd = costUsd
        self.responseChars = responseChars
        self.finishReason = finishReason
        self.statusCode = statusCode
    }

    public static let empty = EvalMetrics()
}

public struct JudgeCriterionScore: Codable, Sendable, Hashable {
    public var helpfulness: Double
    public var accuracy: Double
    public var clarity: Double
    public var overall: Double
    public var rationale: String

    public init(helpfulness: Double, accuracy: Double, clarity: Double, overall: Double, rationale: String) {
        self.helpfulness = helpfulness
        self.accuracy = accuracy
        self.clarity = clarity
        self.overall = overall
        self.rationale = rationale
    }
}

public struct JudgeResult: Codable, Sendable, Hashable {
    public var scores: [String: JudgeCriterionScore]
    public var winnerRunnerId: String?
    public var rawContent: String
    public var error: String?

    public init(scores: [String: JudgeCriterionScore], winnerRunnerId: String?, rawContent: String, error: String?) {
        self.scores = scores
        self.winnerRunnerId = winnerRunnerId
        self.rawContent = rawContent
        self.error = error
    }
}

public enum Thumbs: String, Codable, Sendable, Hashable {
    case up, down
}

public struct EvalRunResult: Codable, Sendable, Hashable {
    public var runnerId: String
    public var status: EvalRunStatus
    public var content: String
    public var error: String?
    public var warning: String?
    public var metrics: EvalMetrics
    public var rating: Int?
    /// Optional thumbs up/down independent of the 1-5 rating
    public var thumbs: Thumbs?

    public init(
        runnerId: String, status: EvalRunStatus = .pending, content: String = "", error: String? = nil,
        warning: String? = nil, metrics: EvalMetrics = .empty, rating: Int? = nil, thumbs: Thumbs? = nil
    ) {
        self.runnerId = runnerId
        self.status = status
        self.content = content
        self.error = error
        self.warning = warning
        self.metrics = metrics
        self.rating = rating
        self.thumbs = thumbs
    }
}

public struct EvalSharedRequest: Codable, Sendable, Hashable {
    public var messages: [NormalizedMessage]
    public var systemPrompt: String
    public var temperature: Double
    public var maxTokens: Int
    public var topP: Double
    public var topK: Int
    public var frequencyPenalty: Double
    public var presencePenalty: Double
    /// Absent on legacy eval runs — treat as all enabled (except topK).
    public var paramEnabled: PartialParamEnabledState?
    public var stream: Bool
    public var customHeaders: [HistoryHeaderEntry]
    /// Absent on eval runs saved before capability parameters were recorded.
    public var thinkingEnabled: Bool?
    public var thinkingBudgetTokens: Int?
    public var effort: String?
    public var reasoningMode: String?
    public var verbosity: String?

    public init(
        messages: [NormalizedMessage], systemPrompt: String, temperature: Double, maxTokens: Int, topP: Double,
        topK: Int, frequencyPenalty: Double, presencePenalty: Double, paramEnabled: PartialParamEnabledState?,
        stream: Bool, customHeaders: [HistoryHeaderEntry], thinkingEnabled: Bool? = nil,
        thinkingBudgetTokens: Int? = nil, effort: String? = nil, reasoningMode: String? = nil,
        verbosity: String? = nil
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
        self.customHeaders = customHeaders
        self.thinkingEnabled = thinkingEnabled
        self.thinkingBudgetTokens = thinkingBudgetTokens
        self.effort = effort
        self.reasoningMode = reasoningMode
        self.verbosity = verbosity
    }
}

public enum PreparedEvalRequest: Sendable, Equatable {
    case ready(EvalSharedRequest)
    case missingVariables([String])
    case noMessages
}

/// Interpolates environment variables and rejects an eval that cannot be sent.
public func prepareEvalSharedRequest(
    _ request: EvalSharedRequest, environment: Environment?
) -> PreparedEvalRequest {
    let interpolated = interpolateComposerFields(
        messages: request.messages, systemPrompt: request.systemPrompt,
        customHeaders: historyEntriesToHeaders(request.customHeaders), environment: environment)
    if !interpolated.missingVariables.isEmpty { return .missingVariables(interpolated.missingVariables) }
    if interpolated.messages.isEmpty { return .noMessages }
    var next = request
    next.messages = interpolated.messages
    next.systemPrompt = interpolated.systemPrompt
    next.customHeaders = headersToHistoryEntries(interpolated.customHeaders)
    return .ready(next)
}

public struct JudgeRunnerSelection: Codable, Sendable, Hashable {
    public var providerId: String
    public var modelId: String

    public init(providerId: String, modelId: String) {
        self.providerId = providerId
        self.modelId = modelId
    }
}

public struct JudgeConfig: Codable, Sendable, Hashable {
    public var enabled: Bool
    public var runner: JudgeRunnerSelection?
    public var rubric: String

    public init(enabled: Bool, runner: JudgeRunnerSelection?, rubric: String) {
        self.enabled = enabled
        self.runner = runner
        self.rubric = rubric
    }
}

public struct EvalCollection: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var sortOrder: Int
    public var createdAt: Date

    public init(id: String = makeID(), name: String, sortOrder: Int, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }
}

public struct EvalRunRecord: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var createdAt: Date
    public var name: String?
    /// Folder this run belongs to. nil = ungrouped.
    public var collectionId: String?
    public var request: EvalSharedRequest
    public var runners: [EvalRunner]
    public var results: [EvalRunResult]
    public var judgeConfig: JudgeConfig
    public var judgeResult: JudgeResult?

    public init(
        id: String = makeID(), createdAt: Date = Date(), name: String? = nil, collectionId: String? = nil,
        request: EvalSharedRequest, runners: [EvalRunner], results: [EvalRunResult], judgeConfig: JudgeConfig,
        judgeResult: JudgeResult? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.name = name
        self.collectionId = collectionId
        self.request = request
        self.runners = runners
        self.results = results
        self.judgeConfig = judgeConfig
        self.judgeResult = judgeResult
    }
}

public func buildNormalizedRequestForRunner(
    _ shared: EvalSharedRequest, modelId: String, stream: Bool? = nil
) -> NormalizedRequest {
    var fallback = ParamEnabledState.legacy
    // Pre-flag eval runs sent topK whenever it was non-zero.
    fallback.topK = shared.topK > 0
    let enabled = resolveParamEnabled(shared.paramEnabled, fallback: fallback)
    return NormalizedRequest(
        messages: shared.messages,
        model: modelId,
        temperature: enabled.temperature ? shared.temperature : nil,
        maxTokens: enabled.maxTokens ? shared.maxTokens : nil,
        topP: enabled.topP ? shared.topP : nil,
        topK: enabled.topK && shared.topK > 0 ? shared.topK : nil,
        frequencyPenalty: enabled.frequencyPenalty ? shared.frequencyPenalty : nil,
        presencePenalty: enabled.presencePenalty ? shared.presencePenalty : nil,
        stream: stream ?? shared.stream,
        systemPrompt: shared.systemPrompt.isEmpty ? nil : shared.systemPrompt,
        thinking: shared.thinkingEnabled == true
            ? ThinkingConfig(enabled: true, budgetTokens: shared.thinkingBudgetTokens ?? 0) : nil,
        effort: shared.effort, reasoningMode: shared.reasoningMode, verbosity: shared.verbosity)
}
