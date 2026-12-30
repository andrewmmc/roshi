import Foundation
import RoshiKit

extension AppModel {
    func toggleHistoryCompare(_ id: String) {
        if let index = historyCompareIds.firstIndex(of: id) {
            historyCompareIds.remove(at: index)
        } else if historyCompareIds.count < 2 {
            historyCompareIds.append(id)
        } else {
            historyCompareIds = [historyCompareIds[1], id]
        }
    }

    func requestRestoreHistory(_ entry: HistoryEntry) {
        if composer.hasUnsavedChanges(sentRequest: response.sentRequest) {
            discardAction = .restoreHistory(entry.id)
            return
        }
        restoreHistory(entry)
    }

    func restoreHistory(_ entry: HistoryEntry) {
        var messages = entry.request.messages
        if let content = entry.response?.content, !content.isEmpty {
            messages.append(NormalizedMessage(role: .assistant, content: content))
            messages.append(NormalizedMessage(role: .user, content: ""))
        }
        composer.loadFromHistory(
            messages: messages, systemPrompt: entry.request.systemPrompt ?? "",
            temperature: entry.request.temperature ?? Defaults.temperature,
            maxTokens: entry.request.maxTokens ?? Defaults.maxTokens, topP: entry.request.topP ?? Defaults.topP,
            topK: entry.request.topK, frequencyPenalty: entry.request.frequencyPenalty ?? Defaults.frequencyPenalty,
            presencePenalty: entry.request.presencePenalty ?? Defaults.presencePenalty,
            paramEnabled: PartialParamEnabledState(paramEnabledFromRequest(entry.request)),
            stream: entry.request.stream,
            thinkingEnabled: entry.request.thinking?.enabled,
            thinkingBudgetTokens: entry.request.thinking?.budgetTokens,
            effort: entry.request.effort, reasoningMode: entry.request.reasoningMode,
            verbosity: entry.request.verbosity,
            customHeaders: entry.customHeaders)
        response.reset()
        response.response = entry.response
        response.rawRequest = entry.rawRequest
        response.rawResponse = entry.rawResponse
        response.requestUrl = entry.requestUrl
        response.requestHeaders = entry.requestHeaders
        response.responseHeaders = entry.responseHeaders
        response.error = entry.error
        response.durationMs = entry.durationMs.map { Int($0) }
        response.statusCode = entry.statusCode
        response.sentRequest = entry.request
        restoreHistorySelection(entry)
        ui.mainView = .request
    }

    func restoreHistorySelection(_ entry: HistoryEntry) {
        let selection = resolveHistorySelection(entry, providers: providers.providers)
        Task {
            if let restored = selection.restoredModel, let providerId = selection.providerId {
                try? await providers.selectProvider(providerId)
                try? await providers.addModel(providerId: providerId, model: restored)
                try? await providers.selectModel(restored.id)
                toasts.show(
                    L10n.string(
                        "history.modelRestored",
                        ["model": selection.originalModelId, "provider": selection.originalProviderName]))
            } else {
                if let providerId = selection.providerId { try? await providers.selectProvider(providerId) }
                if let modelId = selection.modelId { try? await providers.selectModel(modelId) }
            }
            if let warning = historyRestoreWarning(selection) {
                toasts.show(L10n.string(warning.key, warning.vars), duration: 4)
            }
        }
    }

    func requestLoadSavedRequest(_ saved: SavedRequest) {
        if composer.hasUnsavedChanges(sentRequest: response.sentRequest) {
            discardAction = .loadSavedRequest(saved.id)
            return
        }
        loadSavedRequest(saved)
    }

    func loadSavedRequest(_ saved: SavedRequest) {
        let snapshot = saved.request
        composer.loadFromHistory(
            messages: snapshot.messages, systemPrompt: snapshot.systemPrompt, temperature: snapshot.temperature,
            maxTokens: snapshot.maxTokens, topP: snapshot.topP, topK: snapshot.topK,
            frequencyPenalty: snapshot.frequencyPenalty, presencePenalty: snapshot.presencePenalty,
            paramEnabled: snapshot.paramEnabled, stream: snapshot.stream, thinkingEnabled: snapshot.thinkingEnabled,
            thinkingBudgetTokens: snapshot.thinkingBudgetTokens, effort: snapshot.effort,
            reasoningMode: snapshot.reasoningMode, verbosity: snapshot.verbosity, customHeaders: snapshot.customHeaders)
        composer.snapshot.activeCollectionId = saved.collectionId
        composer.snapshot.activeSavedRequestId = saved.id
        restoreSelection(
            RequestSelection(
                providerId: saved.providerId, modelId: saved.modelId, environmentId: environments.selectedEnvironmentId)
        )
        response.reset()
        ui.mainView = .request
    }

    func snapshotForSave() -> SavedRequestSnapshot {
        let snap = composer.snapshot
        return SavedRequestSnapshot(
            messages: snap.messages, systemPrompt: snap.systemPrompt, temperature: snap.temperature,
            maxTokens: snap.maxTokens, topP: snap.topP, topK: snap.topK, frequencyPenalty: snap.frequencyPenalty,
            presencePenalty: snap.presencePenalty, paramEnabled: PartialParamEnabledState(snap.paramEnabled),
            stream: snap.stream, thinkingEnabled: snap.thinkingEnabled, thinkingBudgetTokens: snap.thinkingBudgetTokens,
            effort: snap.effort, reasoningMode: snap.reasoningMode, verbosity: snap.verbosity,
            customHeaders: headersToHistoryEntries(snap.customHeaders))
    }

    func saveCurrentRequest(asNew: Bool = false) async {
        do {
            let activeId = asNew ? nil : composer.snapshot.activeSavedRequestId
            let saved: SavedRequest
            if let activeId, collections.savedRequests.contains(where: { $0.id == activeId && $0.isTemplate != true }) {
                saved = try await collections.updateSavedRequest(
                    activeId, name: saveName, provider: providers.selectedProvider,
                    modelId: providers.selectedModelId, snapshot: snapshotForSave())
                toasts.show(L10n.string("collections.savedRequestUpdated"))
                composer.snapshot.activeSavedRequestId = saved.id
                showSaveDialog = false
                return
            } else {
                saved = try await collections.saveRequest(
                    collectionId: saveCollectionId, name: saveName,
                    provider: providers.selectedProvider,
                    modelId: providers.selectedModelId, snapshot: snapshotForSave())
                toasts.show(L10n.string("collections.requestSaved"))
            }
            composer.snapshot.activeSavedRequestId = saved.id
            composer.snapshot.activeCollectionId = saveCollectionId
            showSaveDialog = false
        } catch {
            toasts.show(error.localizedDescription)
        }
    }

    func forgetDeletedSavedRequests(_ ids: Set<String>, collectionId: String? = nil) {
        let savedId = composer.snapshot.activeSavedRequestId
        let activeCollection = composer.snapshot.activeCollectionId
        let requestGone = savedId.map { ids.contains($0) } ?? false
        let folderGone = collectionId != nil && activeCollection == collectionId
        if requestGone || folderGone {
            composer.snapshot.activeSavedRequestId = nil
            composer.snapshot.activeCollectionId = nil
        }
        tabs.clearSavedRequestContext(deletedRequestIds: ids, deletedCollectionId: collectionId)
        persistActiveTab()
    }

    var canSaveCurrentRequest: Bool {
        !response.isLoading
            && (response.sentRequest != nil || composer.snapshot.activeSavedRequestId != nil)
    }

    func moveSavedRequest(_ id: String, to collectionId: String?) async {
        do {
            _ = try await collections.moveSavedRequest(id, to: collectionId)
            let name =
                collectionId.flatMap { target in collections.collections.first { $0.id == target }?.name }
                ?? L10n.string("collections.ungrouped")
            toasts.show(L10n.string("collections.movedToToast", ["name": name]))
        } catch {
            toasts.show(error.localizedDescription)
        }
    }

    func beginSaveRequest() {
        guard canSaveCurrentRequest else { return }
        if let id = composer.snapshot.activeSavedRequestId,
            let saved = collections.savedRequests.first(where: { $0.id == id && $0.isTemplate != true })
        {
            saveName = saved.name
            saveCollectionId = saved.collectionId
        } else {
            saveName = ""
            saveCollectionId = composer.snapshot.activeCollectionId
        }
        showSaveDialog = true
    }

    func applyNamePrompt(_ prompt: NamePrompt, name: String) async {
        do {
            switch prompt {
            case .newFolder:
                _ = try await collections.addCollection(name: name)
                toasts.show(L10n.string("collections.folderCreated"))
            case .renameFolder(let id):
                try await collections.renameCollection(id, name: name)
                toasts.show(L10n.string("collections.folderRenamed"))
            case .renameRequest(let id):
                try await collections.renameSavedRequest(id, name: name)
                toasts.show(L10n.string("collections.requestRenamed"))
            case .newEvalFolder:
                _ = try await evalRuns.addCollection(name: name)
                toasts.show(L10n.string("eval.folderCreatedToast"))
            case .renameEvalFolder(let id):
                try await evalRuns.renameCollection(id, name: name)
                toasts.show(L10n.string("eval.folderRenamedToast"))
            case .renameEvalRun(let id):
                try await evalRuns.rename(id, name: name)
                toasts.show(L10n.string("eval.runRenamedToast"))
            }
            namePrompt = nil
        } catch {
            toasts.show(error.localizedDescription)
        }
    }
}
