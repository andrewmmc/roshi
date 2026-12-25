import Foundation
import Observation

public struct ComposerSnapshot: Codable, Sendable, Hashable {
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
    public var customHeaders: [HeaderEntry]
    public var activeCollectionId: String?
    public var activeSavedRequestId: String?
    public var scrollGeneration: Int

    public var requestFields: ComposerRequestFields {
        ComposerRequestFields(
            messages: messages, systemPrompt: systemPrompt, temperature: temperature, maxTokens: maxTokens, topP: topP,
            topK: topK, frequencyPenalty: frequencyPenalty, presencePenalty: presencePenalty,
            paramEnabled: paramEnabled,
            stream: stream, thinkingEnabled: thinkingEnabled, thinkingBudgetTokens: thinkingBudgetTokens,
            effort: effort,
            reasoningMode: reasoningMode, verbosity: verbosity)
    }

    public static func initial() -> ComposerSnapshot {
        ComposerSnapshot(
            messages: [NormalizedMessage(id: makeID(), role: .user, content: "")], systemPrompt: "",
            temperature: Defaults.temperature, maxTokens: Defaults.maxTokens, topP: Defaults.topP, topK: Defaults.topK,
            frequencyPenalty: Defaults.frequencyPenalty, presencePenalty: Defaults.presencePenalty,
            paramEnabled: .default, stream: true, thinkingEnabled: Defaults.thinkingEnabled,
            thinkingBudgetTokens: Defaults.thinkingBudgetTokens, effort: Defaults.effort,
            reasoningMode: Defaults.reasoningMode, verbosity: Defaults.verbosity, customHeaders: [HeaderEntry()],
            scrollGeneration: 0)
    }
}

@MainActor @Observable
public final class ComposerStore {
    public var snapshot = ComposerSnapshot.initial()

    public init() {}

    public var messages: [NormalizedMessage] {
        get { snapshot.messages }
        set { snapshot.messages = newValue }
    }

    public func addMessage(_ message: NormalizedMessage) {
        var message = message
        if message.id == nil || message.id?.isEmpty == true { message.id = makeID() }
        snapshot.messages.append(message)
    }

    public func addAlternatingMessage() {
        addMessage(NormalizedMessage(role: nextComposerRole(after: snapshot.messages), content: ""))
    }

    /// Continues a multi-turn chat the same way the web composer does after a reply.
    public func appendAssistantTurn(_ content: String) {
        addMessage(NormalizedMessage(role: .assistant, content: content))
        addMessage(NormalizedMessage(role: .user, content: ""))
        snapshot.scrollGeneration += 1
    }

    public func updateMessage(at index: Int, _ message: NormalizedMessage) {
        guard snapshot.messages.indices.contains(index) else { return }
        snapshot.messages[index] = message
    }

    public func removeMessage(at index: Int) {
        guard snapshot.messages.indices.contains(index) else { return }
        snapshot.messages.remove(at: index)
    }

    public func setParamEnabled(_ key: OptionalParamKey, _ enabled: Bool) {
        snapshot.paramEnabled[key] = enabled
    }

    public func addAttachment(messageIndex: Int, _ attachment: MessageAttachment) {
        guard snapshot.messages.indices.contains(messageIndex) else { return }
        var attachments = snapshot.messages[messageIndex].attachments ?? []
        attachments.append(attachment)
        snapshot.messages[messageIndex].attachments = attachments
    }

    public func removeAttachment(messageIndex: Int, attachmentId: String) {
        guard snapshot.messages.indices.contains(messageIndex) else { return }
        snapshot.messages[messageIndex].attachments?.removeAll { $0.id == attachmentId }
    }

    public func reset() { snapshot = .initial() }

    /// Restores sampling parameters. Request mode also restores thinking and
    /// reasoning defaults for the selected model. Eval mode keeps those fields,
    /// matching the web eval composer reset.
    public func resetParameters(capabilities: ModelCapabilities?, resetReasoning: Bool) {
        let defaults = ComposerSnapshot.initial()
        snapshot.temperature = defaults.temperature
        snapshot.maxTokens = defaults.maxTokens
        snapshot.topP = defaults.topP
        snapshot.topK = defaults.topK
        snapshot.frequencyPenalty = defaults.frequencyPenalty
        snapshot.presencePenalty = defaults.presencePenalty
        snapshot.paramEnabled = defaults.paramEnabled
        snapshot.stream = defaults.stream
        guard resetReasoning else { return }
        snapshot.thinkingEnabled = defaults.thinkingEnabled
        snapshot.thinkingBudgetTokens =
            capabilities?.params.thinking?.budget?.min ?? defaults.thinkingBudgetTokens
        snapshot.effort = capabilities?.params.effort?.defaultLevel ?? defaults.effort
        snapshot.reasoningMode = capabilities?.params.reasoningMode?.defaultLevel ?? defaults.reasoningMode
        snapshot.verbosity = capabilities?.params.verbosity?.defaultLevel ?? defaults.verbosity
    }

    public func loadFromHistory(
        messages: [NormalizedMessage], systemPrompt: String, temperature: Double, maxTokens: Int, topP: Double,
        topK: Int?, frequencyPenalty: Double, presencePenalty: Double, paramEnabled: PartialParamEnabledState?,
        stream: Bool, thinkingEnabled: Bool?, thinkingBudgetTokens: Int?, effort: String?, reasoningMode: String?,
        verbosity: String?, customHeaders: [HistoryHeaderEntry]?
    ) {
        let topK = topK ?? Defaults.topK
        var fallback = ParamEnabledState.legacy
        fallback.topK = topK > 0
        snapshot.messages = messages.map { message in
            var next = message
            if next.id == nil || next.id?.isEmpty == true { next.id = makeID() }
            return next
        }
        snapshot.systemPrompt = systemPrompt
        snapshot.customHeaders = historyEntriesToHeaders(customHeaders ?? [])
        snapshot.temperature = temperature
        snapshot.maxTokens = maxTokens
        snapshot.topP = topP
        snapshot.topK = topK
        snapshot.frequencyPenalty = frequencyPenalty
        snapshot.presencePenalty = presencePenalty
        snapshot.paramEnabled = resolveParamEnabled(paramEnabled, fallback: fallback)
        snapshot.stream = stream
        snapshot.thinkingEnabled = thinkingEnabled ?? Defaults.thinkingEnabled
        snapshot.thinkingBudgetTokens = thinkingBudgetTokens ?? Defaults.thinkingBudgetTokens
        snapshot.effort = effort ?? Defaults.effort
        snapshot.reasoningMode = reasoningMode ?? Defaults.reasoningMode
        snapshot.verbosity = verbosity ?? Defaults.verbosity
        snapshot.activeCollectionId = nil
        snapshot.activeSavedRequestId = nil
        snapshot.scrollGeneration += 1
    }

    public func hasUnsavedChanges(sentRequest: NormalizedRequest?) -> Bool {
        if let sentRequest {
            return snapshot.messages.dropFirst(sentRequest.messages.count).contains {
                $0.role == .user && isSendableMessage($0)
            }
        }
        if !snapshot.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        return snapshot.messages.contains(where: isSendableMessage)
    }

    public func apply(_ snapshot: ComposerSnapshot) { self.snapshot = snapshot }
}

@MainActor @Observable
public final class ResponseStore {
    public var isLoading = false
    public var isStreaming = false
    public var streamingContent = ""
    public var response: NormalizedResponse?
    public var rawRequest: JSONValue?
    public var rawResponse: JSONValue?
    public var requestUrl: String?
    public var requestHeaders: OrderedHeaders?
    public var responseHeaders: OrderedHeaders?
    public var error: String?
    public var errorDetail: String?
    public var durationMs: Int?
    public var statusCode: Int?
    public var ttftMs: Int?
    public var requestStartedAt: Date?
    public var sentRequest: NormalizedRequest?
    public var compatibilityWarnings: [String] = []

    public init() {}

    public func reset() {
        isLoading = false
        isStreaming = false
        streamingContent = ""
        response = nil
        rawRequest = nil
        rawResponse = nil
        requestUrl = nil
        requestHeaders = nil
        responseHeaders = nil
        error = nil
        errorDetail = nil
        durationMs = nil
        statusCode = nil
        ttftMs = nil
        requestStartedAt = nil
        sentRequest = nil
        compatibilityWarnings = []
    }

    public func failValidation(_ message: String, detail: String? = nil) {
        reset()
        error = message
        errorDetail = detail
    }

    public func startRequest(_ request: NormalizedRequest, warnings: [String] = []) {
        reset()
        sentRequest = request
        compatibilityWarnings = warnings
        isLoading = true
        requestStartedAt = Date()
    }

    public func appendStream(_ content: String) {
        if ttftMs == nil, !content.isEmpty, let requestStartedAt {
            ttftMs = Int(Date().timeIntervalSince(requestStartedAt) * 1000)
        }
        isStreaming = true
        streamingContent += content
    }

    public func complete(_ result: SendRequestResult) {
        response = result.response
        rawRequest = result.rawRequest
        rawResponse = result.rawResponse
        requestUrl = result.requestUrl
        requestHeaders = result.requestHeaders
        responseHeaders = result.responseHeaders
        durationMs = result.durationMs
        statusCode = result.statusCode
        streamingContent = ""
        error = nil
        errorDetail = nil
    }

    public func finish() {
        isLoading = false
        isStreaming = false
    }

    public func snapshot() -> ResponseSnapshot {
        ResponseSnapshot(
            response: response, streamingContent: streamingContent, rawRequest: rawRequest, rawResponse: rawResponse,
            requestUrl: requestUrl, requestHeaders: requestHeaders, responseHeaders: responseHeaders, error: error,
            errorDetail: errorDetail, durationMs: durationMs, statusCode: statusCode, ttftMs: ttftMs,
            sentRequest: sentRequest, compatibilityWarnings: compatibilityWarnings)
    }

    public func apply(_ snapshot: ResponseSnapshot) {
        reset()
        response = snapshot.response
        streamingContent = snapshot.streamingContent
        rawRequest = snapshot.rawRequest
        rawResponse = snapshot.rawResponse
        requestUrl = snapshot.requestUrl
        requestHeaders = snapshot.requestHeaders
        responseHeaders = snapshot.responseHeaders
        error = snapshot.error
        errorDetail = snapshot.errorDetail
        durationMs = snapshot.durationMs
        statusCode = snapshot.statusCode
        ttftMs = snapshot.ttftMs
        sentRequest = snapshot.sentRequest
        compatibilityWarnings = snapshot.compatibilityWarnings
    }
}

public struct ResponseSnapshot: Codable, Sendable, Hashable {
    public var response: NormalizedResponse?
    public var streamingContent: String
    public var rawRequest: JSONValue?
    public var rawResponse: JSONValue?
    public var requestUrl: String?
    public var requestHeaders: OrderedHeaders?
    public var responseHeaders: OrderedHeaders?
    public var error: String?
    public var errorDetail: String?
    public var durationMs: Int?
    public var statusCode: Int?
    public var ttftMs: Int?
    public var sentRequest: NormalizedRequest?
    public var compatibilityWarnings: [String]

    public init(
        response: NormalizedResponse? = nil, streamingContent: String = "", rawRequest: JSONValue? = nil,
        rawResponse: JSONValue? = nil, requestUrl: String? = nil, requestHeaders: OrderedHeaders? = nil,
        responseHeaders: OrderedHeaders? = nil, error: String? = nil, errorDetail: String? = nil,
        durationMs: Int? = nil, statusCode: Int? = nil, ttftMs: Int? = nil, sentRequest: NormalizedRequest? = nil,
        compatibilityWarnings: [String] = []
    ) {
        self.response = response
        self.streamingContent = streamingContent
        self.rawRequest = rawRequest
        self.rawResponse = rawResponse
        self.requestUrl = requestUrl
        self.requestHeaders = requestHeaders
        self.responseHeaders = responseHeaders
        self.error = error
        self.errorDetail = errorDetail
        self.durationMs = durationMs
        self.statusCode = statusCode
        self.ttftMs = ttftMs
        self.sentRequest = sentRequest
        self.compatibilityWarnings = compatibilityWarnings
    }

    public static let empty = ResponseSnapshot()
}

public struct RequestSelection: Codable, Sendable, Hashable {
    public var providerId: String?
    public var modelId: String?
    public var environmentId: String?

    public init(providerId: String? = nil, modelId: String? = nil, environmentId: String? = nil) {
        self.providerId = providerId
        self.modelId = modelId
        self.environmentId = environmentId
    }
}

public struct RequestTab: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var label: String
    public var composer: ComposerSnapshot
    public var selection: RequestSelection
    public var response: ResponseSnapshot

    public init(
        id: String = makeID(), label: String, composer: ComposerSnapshot, selection: RequestSelection,
        response: ResponseSnapshot = .empty
    ) {
        self.id = id
        self.label = label
        self.composer = composer
        self.selection = selection
        self.response = response
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        label = try container.decode(String.self, forKey: .label)
        composer = try container.decode(ComposerSnapshot.self, forKey: .composer)
        selection = try container.decode(RequestSelection.self, forKey: .selection)
        response = try container.decodeIfPresent(ResponseSnapshot.self, forKey: .response) ?? .empty
    }
}

public let maxRequestTabs = 8
public let requestSessionKey = "request-session-v1"

private struct PersistedRequestSession: Codable {
    var version: Int
    var activeTabId: String
    var tabs: [RequestTab]
}

@MainActor @Observable
public final class TabStore {
    private let database: AppDatabase
    public private(set) var tabs: [RequestTab] = []
    public private(set) var activeTabId: String = ""
    public private(set) var loaded = false

    public init(database: AppDatabase) { self.database = database }

    public func load(selection: RequestSelection) async throws {
        guard !loaded else { return }
        if let stored = try await database.setting(requestSessionKey, as: PersistedRequestSession.self),
            stored.version == 1, !stored.tabs.isEmpty
        {
            tabs = Array(stored.tabs.prefix(maxRequestTabs)).map { tab in
                var cleared = tab
                cleared.response = .empty
                return cleared
            }
            activeTabId = tabs.contains(where: { $0.id == stored.activeTabId }) ? stored.activeTabId : tabs[0].id
        } else {
            let tab = RequestTab(
                label: L10n.string("navigation.newTab"), composer: .initial(), selection: selection, response: .empty)
            tabs = [tab]
            activeTabId = tab.id
        }
        loaded = true
    }

    /// Keeps the composer usable when the saved tab session cannot be read.
    public func seedBlankIfEmpty(selection: RequestSelection) {
        guard tabs.isEmpty else { return }
        let tab = RequestTab(
            label: L10n.string("navigation.newTab"), composer: .initial(), selection: selection, response: .empty)
        tabs = [tab]
        activeTabId = tab.id
        loaded = true
    }

    public var activeTab: RequestTab? { tabs.first { $0.id == activeTabId } }

    @discardableResult
    public func addTab(
        composer: ComposerSnapshot, selection: RequestSelection, response: ResponseSnapshot = .empty
    ) -> RequestTab? {
        guard tabs.count < maxRequestTabs else { return nil }
        let tab = RequestTab(
            label: L10n.string("navigation.newTab"), composer: composer, selection: selection, response: response)
        tabs.append(tab)
        activeTabId = tab.id
        return tab
    }

    public func select(_ id: String) {
        guard tabs.contains(where: { $0.id == id }) else { return }
        activeTabId = id
    }

    public func close(_ id: String) {
        guard tabs.count > 1, let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs.remove(at: index)
        if activeTabId == id { activeTabId = tabs[min(index, tabs.count - 1)].id }
    }

    @discardableResult
    public func duplicateActive() -> RequestTab? {
        guard let tab = activeTab else { return nil }
        return addTab(composer: tab.composer, selection: tab.selection, response: tab.response)
    }

    public func selectAdjacent(_ delta: Int) {
        guard let index = tabs.firstIndex(where: { $0.id == activeTabId }), !tabs.isEmpty else { return }
        let next = (index + delta + tabs.count) % tabs.count
        activeTabId = tabs[next].id
    }

    public func updateActive(
        composer: ComposerSnapshot, selection: RequestSelection, label: String?, response: ResponseSnapshot
    ) {
        guard let index = tabs.firstIndex(where: { $0.id == activeTabId }) else { return }
        tabs[index].composer = composer
        tabs[index].selection = selection
        tabs[index].response = response
        if let label, !label.isEmpty { tabs[index].label = label }
    }

    /// Drops saved-request links after those requests, or their folder, are deleted.
    public func clearSavedRequestContext(deletedRequestIds: Set<String>, deletedCollectionId: String?) {
        for index in tabs.indices {
            let savedId = tabs[index].composer.activeSavedRequestId
            let collectionId = tabs[index].composer.activeCollectionId
            let requestGone = savedId.map { deletedRequestIds.contains($0) } ?? false
            let folderGone = deletedCollectionId != nil && collectionId == deletedCollectionId
            if requestGone || folderGone {
                tabs[index].composer.activeSavedRequestId = nil
                tabs[index].composer.activeCollectionId = nil
            }
        }
    }

    public func persist() async throws {
        guard loaded else { return }
        let session = PersistedRequestSession(version: 1, activeTabId: activeTabId, tabs: tabs)
        try await database.setSetting(requestSessionKey, encoding: session)
    }
}

public enum SettingsPage: String, Sendable, CaseIterable {
    case general, proxy, providers, environments, models
}

public enum MainView: String, Sendable { case request, eval }
public enum SidebarSection: String, Sendable { case history, collections, evals }

@MainActor @Observable
public final class UIStore {
    public var settingsOpen = false
    public var settingsPage: SettingsPage = .general
    public var settingsModelsProviderId: String?
    public var settingsProviderId: String?
    public var settingsProviderFocusApiKey = false
    public var historySearchFocusGen = 0
    public var aboutOpen = false
    public var checklistOpen = false
    public var commandPaletteOpen = false
    public var commandPaletteOpenCount = 0
    public var newRequestDiscardOpen = false
    public var pendingTabCloseId: String?
    public var shortcutsOpen = false
    public var mainView: MainView = .request
    public var sidebarCollapsed = false
    public var sidebarSection: SidebarSection = .history

    public init() {}

    public func setSettingsOpen(_ open: Bool, page: SettingsPage? = nil) {
        settingsOpen = open
        if open { commandPaletteOpen = false }
        if let page { settingsPage = page }
        if !open {
            settingsProviderId = nil
            settingsProviderFocusApiKey = false
        }
    }

    public func openProviderSettings(providerId: String? = nil, focusApiKey: Bool = false) {
        settingsOpen = true
        commandPaletteOpen = false
        settingsPage = .providers
        settingsProviderId = providerId
        settingsProviderFocusApiKey = focusApiKey
    }

    public func openModelMarket(providerId: String? = nil) {
        settingsOpen = true
        commandPaletteOpen = false
        settingsPage = .models
        settingsModelsProviderId = providerId
    }

    public func setCommandPaletteOpen(_ open: Bool) {
        if open, settingsOpen { return }
        if open, !commandPaletteOpen { commandPaletteOpenCount += 1 }
        commandPaletteOpen = open
    }

    public func openSidebarSection(_ section: SidebarSection) {
        sidebarCollapsed = false
        sidebarSection = section
    }
}
