import Foundation

public enum MessageRole: String, Codable, Sendable, Hashable, CaseIterable {
    case system, user, assistant
}

public struct MessageAttachment: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var filename: String
    public var mimeType: String
    /// Full data URI, e.g. "data:application/pdf;base64,..."
    public var data: String

    public init(id: String = makeID(), filename: String, mimeType: String, data: String) {
        self.id = id
        self.filename = filename
        self.mimeType = mimeType
        self.data = data
    }
}

public struct NormalizedMessage: Codable, Sendable, Hashable {
    public var id: String?
    public var role: MessageRole
    public var content: String
    public var attachments: [MessageAttachment]?

    public init(id: String? = nil, role: MessageRole, content: String, attachments: [MessageAttachment]? = nil) {
        self.id = id
        self.role = role
        self.content = content
        self.attachments = attachments
    }

    public var hasAttachments: Bool { !(attachments ?? []).isEmpty }
}

public struct ThinkingConfig: Codable, Sendable, Hashable {
    public var enabled: Bool
    public var budgetTokens: Int

    public init(enabled: Bool, budgetTokens: Int) {
        self.enabled = enabled
        self.budgetTokens = budgetTokens
    }
}

public struct NormalizedRequest: Codable, Sendable, Hashable {
    public var messages: [NormalizedMessage]
    public var model: String
    public var temperature: Double?
    public var maxTokens: Int?
    public var topP: Double?
    public var topK: Int?
    public var frequencyPenalty: Double?
    public var presencePenalty: Double?
    public var stream: Bool
    public var systemPrompt: String?
    public var thinking: ThinkingConfig?
    public var effort: String?
    public var reasoningMode: String?
    public var verbosity: String?

    public init(
        messages: [NormalizedMessage],
        model: String,
        temperature: Double? = nil,
        maxTokens: Int? = nil,
        topP: Double? = nil,
        topK: Int? = nil,
        frequencyPenalty: Double? = nil,
        presencePenalty: Double? = nil,
        stream: Bool,
        systemPrompt: String? = nil,
        thinking: ThinkingConfig? = nil,
        effort: String? = nil,
        reasoningMode: String? = nil,
        verbosity: String? = nil
    ) {
        self.messages = messages
        self.model = model
        self.temperature = temperature
        self.maxTokens = maxTokens
        self.topP = topP
        self.topK = topK
        self.frequencyPenalty = frequencyPenalty
        self.presencePenalty = presencePenalty
        self.stream = stream
        self.systemPrompt = systemPrompt
        self.thinking = thinking
        self.effort = effort
        self.reasoningMode = reasoningMode
        self.verbosity = verbosity
    }
}

public struct TokenUsage: Codable, Sendable, Hashable {
    public var promptTokens: Int
    public var completionTokens: Int
    public var totalTokens: Int

    public init(promptTokens: Int, completionTokens: Int, totalTokens: Int) {
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.totalTokens = totalTokens
    }
}

public struct NormalizedResponse: Codable, Sendable, Hashable {
    public var id: String
    public var model: String
    public var content: String
    public var role: MessageRole
    public var finishReason: String?
    public var usage: TokenUsage?

    public init(
        id: String, model: String, content: String, role: MessageRole = .assistant, finishReason: String?,
        usage: TokenUsage?
    ) {
        self.id = id
        self.model = model
        self.content = content
        self.role = role
        self.finishReason = finishReason
        self.usage = usage
    }
}

public struct NormalizedStreamChunk: Sendable, Hashable {
    public var content: String
    public var finishReason: String?
    public var model: String?
    public var id: String?
    /// `nil` means the chunk did not mention usage at all.
    public var usage: TokenUsage?

    public init(
        content: String, finishReason: String? = nil, model: String? = nil, id: String? = nil,
        usage: TokenUsage? = nil
    ) {
        self.content = content
        self.finishReason = finishReason
        self.model = model
        self.id = id
        self.usage = usage
    }
}
