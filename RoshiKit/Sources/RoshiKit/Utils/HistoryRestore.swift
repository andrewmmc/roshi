import Foundation

public struct HistoryRestoreSelection: Equatable, Sendable {
    public var providerId: String?
    public var modelId: String?
    public var providerMissing: Bool
    public var modelMissing: Bool
    public var originalModelId: String
    public var originalProviderName: String
    public var restoredModel: ProviderModel?

    public init(
        providerId: String?, modelId: String?, providerMissing: Bool, modelMissing: Bool, originalModelId: String,
        originalProviderName: String, restoredModel: ProviderModel?
    ) {
        self.providerId = providerId
        self.modelId = modelId
        self.providerMissing = providerMissing
        self.modelMissing = modelMissing
        self.originalModelId = originalModelId
        self.originalProviderName = originalProviderName
        self.restoredModel = restoredModel
    }
}

public struct HistoryRestoreWarning: Equatable, Sendable {
    public var key: String
    public var vars: [String: String]

    public init(key: String, vars: [String: String] = [:]) {
        self.key = key
        self.vars = vars
    }
}

public func buildRestoredModel(_ modelId: String) -> ProviderModel {
    ProviderModel(id: modelId, name: modelId, displayName: modelId, supportsStreaming: true, source: .manual)
}

/// Picks the provider and model a history entry should restore. A missing model is
/// recreated as a manual model so the composer can send the original request again.
public func resolveHistorySelection(_ entry: HistoryEntry, providers: [ProviderConfig]) -> HistoryRestoreSelection {
    let provider = providers.first { $0.id == entry.providerId }
    let modelPresent = provider?.models.contains { $0.id == entry.modelId } == true
    let modelMissing = provider != nil && !modelPresent
    return HistoryRestoreSelection(
        providerId: provider?.id,
        modelId: modelPresent ? entry.modelId : nil,
        providerMissing: provider == nil,
        modelMissing: modelMissing,
        originalModelId: entry.modelId,
        originalProviderName: entry.providerName,
        restoredModel: modelMissing ? buildRestoredModel(entry.modelId) : nil)
}

public func historyRestoreWarning(_ selection: HistoryRestoreSelection) -> HistoryRestoreWarning? {
    if selection.providerMissing {
        return HistoryRestoreWarning(key: "history.restoreProviderMissing")
    }
    if selection.modelMissing {
        return HistoryRestoreWarning(
            key: "history.restoreModelMissing",
            vars: ["model": selection.originalModelId, "provider": selection.originalProviderName])
    }
    return nil
}

/// Next composer role after Add message. The web composer alternates user and assistant.
public func nextComposerRole(after messages: [NormalizedMessage]) -> MessageRole {
    messages.last?.role == .user ? .assistant : .user
}
