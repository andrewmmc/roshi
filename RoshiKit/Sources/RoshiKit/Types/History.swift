import Foundation

public struct HistoryEntry: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var providerId: String
    public var providerName: String
    public var modelId: String
    public var collectionId: String?
    public var savedRequestId: String?
    public var request: NormalizedRequest
    public var customHeaders: [HistoryHeaderEntry]?
    public var rawRequest: JSONValue
    public var requestUrl: String?
    public var requestHeaders: OrderedHeaders?
    public var responseHeaders: OrderedHeaders?
    public var response: NormalizedResponse?
    public var rawResponse: JSONValue?
    public var error: String?
    public var durationMs: Double?
    public var statusCode: Int?
    public var createdAt: Date

    public init(
        id: String = makeID(), providerId: String, providerName: String, modelId: String,
        collectionId: String? = nil, savedRequestId: String? = nil, request: NormalizedRequest,
        customHeaders: [HistoryHeaderEntry]? = nil, rawRequest: JSONValue, requestUrl: String? = nil,
        requestHeaders: OrderedHeaders? = nil, responseHeaders: OrderedHeaders? = nil,
        response: NormalizedResponse? = nil, rawResponse: JSONValue? = nil, error: String? = nil,
        durationMs: Double? = nil, statusCode: Int? = nil, createdAt: Date = Date()
    ) {
        self.id = id
        self.providerId = providerId
        self.providerName = providerName
        self.modelId = modelId
        self.collectionId = collectionId
        self.savedRequestId = savedRequestId
        self.request = request
        self.customHeaders = customHeaders
        self.rawRequest = rawRequest
        self.requestUrl = requestUrl
        self.requestHeaders = requestHeaders
        self.responseHeaders = responseHeaders
        self.response = response
        self.rawResponse = rawResponse
        self.error = error
        self.durationMs = durationMs
        self.statusCode = statusCode
        self.createdAt = createdAt
    }
}

public enum CollectionKind: String, Codable, Sendable, Hashable {
    case user, templates
}

public struct Collection: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var parentId: String?
    public var sortOrder: Int
    public var createdAt: Date
    public var kind: CollectionKind?

    public init(
        id: String = makeID(), name: String, parentId: String? = nil, sortOrder: Int, createdAt: Date = Date(),
        kind: CollectionKind? = nil
    ) {
        self.id = id
        self.name = name
        self.parentId = parentId
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.kind = kind
    }
}

public struct SavedRequestSnapshot: Codable, Sendable, Hashable {
    public var messages: [NormalizedMessage]
    public var systemPrompt: String
    public var temperature: Double
    public var maxTokens: Int
    public var topP: Double
    public var topK: Int?
    public var frequencyPenalty: Double
    public var presencePenalty: Double
    /// Absent on legacy saves — treat as all enabled (except topK).
    public var paramEnabled: PartialParamEnabledState?
    public var stream: Bool
    public var thinkingEnabled: Bool?
    public var thinkingBudgetTokens: Int?
    public var effort: String?
    public var reasoningMode: String?
    public var verbosity: String?
    public var customHeaders: [HistoryHeaderEntry]?

    public init(
        messages: [NormalizedMessage], systemPrompt: String, temperature: Double, maxTokens: Int, topP: Double,
        topK: Int? = nil, frequencyPenalty: Double, presencePenalty: Double,
        paramEnabled: PartialParamEnabledState? = nil, stream: Bool, thinkingEnabled: Bool? = nil,
        thinkingBudgetTokens: Int? = nil, effort: String? = nil, reasoningMode: String? = nil,
        verbosity: String? = nil, customHeaders: [HistoryHeaderEntry]? = nil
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
        self.customHeaders = customHeaders
    }
}

public struct SavedRequest: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var collectionId: String?
    public var name: String
    public var providerId: String
    public var providerName: String
    public var modelId: String
    public var request: SavedRequestSnapshot
    public var createdAt: Date
    public var updatedAt: Date
    /// Legacy template requests are filtered from the collections UI.
    public var isTemplate: Bool?

    public init(
        id: String = makeID(), collectionId: String? = nil, name: String, providerId: String,
        providerName: String, modelId: String, request: SavedRequestSnapshot, createdAt: Date = Date(),
        updatedAt: Date = Date(), isTemplate: Bool? = nil
    ) {
        self.id = id
        self.collectionId = collectionId
        self.name = name
        self.providerId = providerId
        self.providerName = providerName
        self.modelId = modelId
        self.request = request
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isTemplate = isTemplate
    }
}

public struct EnvironmentVariable: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var key: String
    public var value: String

    public init(id: String = makeID(), key: String, value: String) {
        self.id = id
        self.key = key
        self.value = value
    }
}

public struct Environment: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var variables: [EnvironmentVariable]
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: String = makeID(), name: String, variables: [EnvironmentVariable] = [], createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.variables = variables
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
