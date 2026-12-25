import AppKit
import Foundation
import RoshiKit
import SwiftUI
import UniformTypeIdentifiers

enum CodeGenerationState {
    case snippet(String)
    case unavailable(String)
}

@MainActor @Observable
final class AppModel {
    let database: AppDatabase
    private let secrets: any SecretStore
    var providers: ProviderStore
    var composer = ComposerStore()
    var evalComposer = ComposerStore()
    var response = ResponseStore()
    var history: HistoryStore
    var collections: CollectionStore
    var environments: EnvironmentStore
    var evalRuns: EvalRunsStore
    var catalog: ModelCatalogStore
    var proxy: ProxyStore
    var tabs: TabStore
    var ui = UIStore()
    var theme = ThemeStore()
    var language = LanguageStore()
    var toasts = ToastStore()

    var workspaceReady = false
    var historyFilters = HistoryFilters()
    var responseTab: ResponseTab = .chat
    var codeLanguage: CodeLanguage = .python
    var codeStreamOverride: Bool?
    var evalRunners: [EvalRunner] = []
    var evalResults: [String: EvalRunResult] = [:]
    /// Runners and request captured when an eval starts, kept if a runner is removed afterward.
    var evalResultRunners: [EvalRunner] = []
    var evalExecutionRequest: EvalSharedRequest?
    var judgeConfig = JudgeConfig(enabled: false, runner: nil, rubric: defaultJudgeRubric)
    var judgeResult: JudgeResult?
    var evalRunning = false
    var evalJudging = false
    var evalError: String?
    var saveName = ""
    var showSaveDialog = false
    var saveCollectionId: String?
    var collectionSearch = ""
    var evalSearch = ""
    var modelMarketSearch = ""
    var modelMarketAddedOnly = false
    var environmentPreviewOpen = false
    var namePrompt: NamePrompt?
    var nameDraft = ""
    var lastSavedEvalId: String?
    var pendingEvalRecord: EvalRunRecord?
    var showEvalSaveDialog = false
    var evalSaveName = ""
    var evalSaveCollectionId: String?
    var discardAction: DiscardAction?
    var closeTabFromPalette = false
    var historyCompareMode = false
    var historyCompareIds: [String] = []
    var historyFiltersOpen = false
    var evalCompareIds: [String] = []
    var draftStatus: DraftPersistenceStatus = .idle
    /// Keyboard tab moves keep focus on the tab strip instead of the composer.
    var preserveTabKeyboardFocus = false

    private var sendTask: Task<Void, Never>?
    private var evalTask: Task<Void, Never>?
    private var persistTask: Task<Void, Never>?
    private var persistGeneration = 0

    init(
        database: AppDatabase = AppDatabase(directory: AppDatabase.defaultDirectory),
        secrets: any SecretStore = KeychainSecretStore()
    ) {
        self.database = database
        self.secrets = secrets
        providers = ProviderStore(database: database, secrets: secrets)
        history = HistoryStore(database: database)
        collections = CollectionStore(database: database)
        environments = EnvironmentStore(database: database)
        evalRuns = EvalRunsStore(database: database)
        proxy = ProxyStore(database: database)
        tabs = TabStore(database: database)
        catalog = ModelCatalogStore(api: ModelsAPI(database: database))
    }

    var workspaceComposer: ComposerStore {
        ui.mainView == .eval ? evalComposer : composer
    }

    var sendDisabledReason: String? {
        if providers.selectedProvider == nil { return L10n.string("request.selectAProvider") }
        if providers.selectedModel == nil { return L10n.string("request.selectAModel") }
        if providers.selectedProvider?.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true {
            return L10n.string("request.addApiKey")
        }
        return nil
    }

    var modalPresented: Bool {
        ui.settingsOpen || ui.commandPaletteOpen || ui.shortcutsOpen || ui.aboutOpen || historyFiltersOpen
            || showSaveDialog || showEvalSaveDialog || environmentPreviewOpen || namePrompt != nil
            || discardAction != nil
    }

    var discardTitle: String {
        switch discardAction {
        case .closeTab:
            return L10n.string("navigation.closeTabQuestion")
        case .newRequest where ui.mainView == .eval:
            return L10n.string("navigation.discardEvalQuestion")
        default:
            return L10n.string("common.discardUnsentChanges")
        }
    }

    var discardDescription: String {
        switch discardAction {
        case .closeTab:
            return L10n.string(
                closeTabFromPalette ? "navigation.closeTabDescription" : "navigation.closeTabUnsavedDescription")
        case .newRequest where ui.mainView == .eval:
            return L10n.string("navigation.discardEvalDescription")
        default:
            return L10n.string("common.discardUnsentChangesDescription")
        }
    }

    func cancelActiveWork() {
        guard !modalPresented else { return }
        if evalRunning || evalJudging {
            cancelEval()
        } else if response.isLoading {
            cancelSend()
        }
    }

    var client: LLMClient { LLMClient(proxy: proxy.config) }

    func bootstrap() async {
        defer { workspaceReady = true }
        await importLegacyLibrary()
        await loadStore("common.resourceProxy") { try await self.proxy.load() }
        catalog = makeCatalogStore()
        await loadStore("common.resourceProviders") { try await self.providers.load() }
        await loadStore("common.resourceHistory") { try await self.history.load() }
        await loadStore("common.resourceCollections") { try await self.collections.load() }
        await loadStore("common.resourceEnvironments") { try await self.environments.load() }
        await loadStore("common.resourceEvalRuns") { try await self.evalRuns.load() }
        let selection = RequestSelection(
            providerId: providers.selectedProviderId, modelId: providers.selectedModelId,
            environmentId: environments.selectedEnvironmentId)
        do {
            try await tabs.load(selection: selection)
        } catch {
            reportLoadFailure("common.unknown", error)
            tabs.seedBlankIfEmpty(selection: selection)
        }
        if let tab = tabs.activeTab {
            composer.apply(tab.composer)
            response.apply(tab.response)
            restoreSelection(tab.selection)
        }
        await catalog.load()
    }

    private func importLegacyLibrary() async {
        do {
            guard
                let imported = try await LegacyWebImport.importIfNeeded(
                    database: database, secrets: secrets)
            else { return }
            theme.adoptImportedPreference(imported.theme)
            language.adoptImportedLanguage(imported.language)
            if imported.importedRecords > 0 {
                toasts.show(L10n.string("common.importedLegacyData"), duration: 6)
            }
        } catch {
            reportLoadFailure("common.resourceLibrary", error)
        }
    }

    private func loadStore(_ resourceKey: String, _ load: () async throws -> Void) async {
        do {
            try await load()
        } catch {
            reportLoadFailure(resourceKey, error)
        }
    }

    private func reportLoadFailure(_ resourceKey: String, _ error: Error) {
        toasts.show(
            L10n.string(
                "common.loadFailed",
                ["resource": L10n.string(resourceKey), "detail": error.localizedDescription]),
            duration: 6)
    }

    func send() {
        guard workspaceReady else { return }
        guard sendTask == nil else { return }
        if let reason = sendDisabledReason {
            toasts.show(reason)
            return
        }
        let session = SendSession(
            providers: providers, composer: composer, response: response, history: history, environments: environments,
            toasts: toasts, client: client)
        sendTask = Task {
            await session.send()
            sendTask = nil
            persistActiveTab()
        }
    }

    func cancelSend() {
        sendTask?.cancel()
    }

    func requestNewRequest() {
        guard workspaceReady else { return }
        if response.isLoading || evalRunning || evalJudging {
            toasts.show(L10n.string("navigation.cmdTaskBusy"))
            return
        }
        if activeWorkspaceHasUnsavedChanges {
            discardAction = .newRequest
            return
        }
        performNewRequest()
    }

    func newRequest() {
        requestNewRequest()
    }

    func confirmDiscard() {
        let action = discardAction
        discardAction = nil
        switch action {
        case .newRequest:
            performNewRequest()
        case .closeTab(let id):
            closeTab(id)
        case .restoreHistory(let id):
            if let entry = history.entries.first(where: { $0.id == id }) { restoreHistory(entry) }
        case .loadSavedRequest(let id):
            if let saved = collections.savedRequests.first(where: { $0.id == id }) { loadSavedRequest(saved) }
        case nil:
            break
        }
    }

    private func performNewRequest() {
        if ui.mainView == .eval {
            cancelEval()
            evalComposer.reset()
            response.reset()
            evalRunners = []
            evalResults = [:]
            evalResultRunners = []
            evalExecutionRequest = nil
            judgeConfig = JudgeConfig(enabled: false, runner: nil, rubric: defaultJudgeRubric)
            judgeResult = nil
            evalError = nil
            evalCompareIds = []
            lastSavedEvalId = nil
            pendingEvalRecord = nil
            return
        }
        composer.reset()
        response.reset()
        persistActiveTab()
    }

    private var activeWorkspaceHasUnsavedChanges: Bool {
        if ui.mainView == .eval { return evalHasUnsavedChanges }
        return composer.hasUnsavedChanges(sentRequest: response.sentRequest)
    }

    private var evalHasUnsavedChanges: Bool {
        let snapshot = evalComposer.snapshot
        let initial = ComposerSnapshot.initial()
        if !snapshot.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if snapshot.messages.count != 1 || snapshot.messages[0].role != .user
            || !snapshot.messages[0].content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || snapshot.messages[0].hasAttachments
        {
            return true
        }
        if snapshot.temperature != initial.temperature || snapshot.maxTokens != initial.maxTokens
            || snapshot.topP != initial.topP || snapshot.topK != initial.topK
            || snapshot.frequencyPenalty != initial.frequencyPenalty
            || snapshot.presencePenalty != initial.presencePenalty || snapshot.paramEnabled != initial.paramEnabled
            || snapshot.stream != initial.stream
        {
            return true
        }
        if snapshot.customHeaders.contains(where: {
            !$0.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) {
            return true
        }
        if !evalRunners.isEmpty || !evalResults.isEmpty || judgeResult != nil { return true }
        if lastSavedEvalId != nil || !evalCompareIds.isEmpty { return true }
        return judgeConfig.enabled || judgeConfig.runner != nil || judgeConfig.rubric != defaultJudgeRubric
    }

    private func tabHasStoredWork(_ id: String) -> Bool {
        let snapshot: ComposerSnapshot
        if id == tabs.activeTabId {
            snapshot = composer.snapshot
            if response.response != nil || response.error != nil || !response.streamingContent.isEmpty
                || response.rawResponse != nil
            {
                return true
            }
        } else if let tab = tabs.tabs.first(where: { $0.id == id }) {
            snapshot = tab.composer
            let stored = tab.response
            if stored.response != nil || stored.error != nil || !stored.streamingContent.isEmpty
                || stored.rawResponse != nil
            {
                return true
            }
        } else {
            return false
        }
        if !snapshot.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if snapshot.messages.contains(where: {
            !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.hasAttachments
        }) {
            return true
        }
        return snapshot.customHeaders.contains {
            !$0.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    func addTab() {
        guard workspaceReady else { return }
        switch requestTabOpenBlock(tabCount: tabs.tabs.count, isLoading: response.isLoading) {
        case .limit:
            toasts.show(L10n.string("request.maxTabsReached", ["count": String(maxRequestTabs)]))
            return
        case .running:
            toasts.show(L10n.string("request.newTabWhileRunning"))
            return
        case nil:
            break
        }
        persistActiveTab()
        guard tabs.addTab(composer: .initial(), selection: currentSelection()) != nil else {
            toasts.show(L10n.string("request.maxTabsReached", ["count": String(maxRequestTabs)]))
            return
        }
        composer.reset()
        response.reset()
    }

    func selectTab(_ id: String) {
        guard id != tabs.activeTabId else { return }
        if response.isLoading {
            toasts.show(L10n.string("request.switchTabWhileRunning"))
            return
        }
        persistActiveTab()
        tabs.select(id)
        if let tab = tabs.activeTab {
            composer.apply(tab.composer)
            restoreSelection(tab.selection)
            response.apply(tab.response)
        }
    }

    func closeTab(_ id: String) {
        let closingActive = tabs.activeTabId == id
        tabs.close(id)
        guard closingActive, let tab = tabs.activeTab else { return }
        composer.apply(tab.composer)
        restoreSelection(tab.selection)
        response.apply(tab.response)
    }

    func requestCloseTab(_ id: String, fromPalette: Bool = false) {
        if tabs.tabs.count <= 1 {
            toasts.show(L10n.string("navigation.cmdMinOneTab"))
            return
        }
        if id == tabs.activeTabId && response.isLoading {
            toasts.show(L10n.string("request.closeTabWhileRunning"))
            return
        }
        if tabHasStoredWork(id) {
            closeTabFromPalette = fromPalette
            discardAction = .closeTab(id)
            return
        }
        closeTab(id)
    }

    func closeActiveTab(fromPalette: Bool = false) {
        guard workspaceReady else { return }
        guard let id = tabs.activeTab?.id else { return }
        requestCloseTab(id, fromPalette: fromPalette)
    }

    func duplicateTab() {
        guard workspaceReady else { return }
        switch requestTabOpenBlock(tabCount: tabs.tabs.count, isLoading: response.isLoading) {
        case .limit:
            toasts.show(L10n.string("request.maxTabsReached", ["count": String(maxRequestTabs)]))
            return
        case .running:
            toasts.show(L10n.string("request.duplicateTabWhileRunning"))
            return
        case nil:
            break
        }
        persistActiveTab()
        guard tabs.duplicateActive() != nil else {
            toasts.show(L10n.string("request.maxTabsReached", ["count": String(maxRequestTabs)]))
            return
        }
        if let tab = tabs.activeTab {
            composer.apply(tab.composer)
            restoreSelection(tab.selection)
            response.apply(tab.response)
        }
    }

    func selectAdjacentTab(_ delta: Int) {
        if response.isLoading {
            toasts.show(L10n.string("request.switchTabWhileRunning"))
            return
        }
        let previous = tabs.activeTabId
        persistActiveTab()
        tabs.selectAdjacent(delta)
        guard tabs.activeTabId != previous, let tab = tabs.activeTab else { return }
        composer.apply(tab.composer)
        restoreSelection(tab.selection)
        response.apply(tab.response)
    }

    func insertSamplePrompt() {
        let sample = L10n.string("onboarding.samplePrompt")
        let target = composer
        if let index = target.messages.firstIndex(where: { $0.role == .user }) {
            var message = target.messages[index]
            message.content = sample
            target.updateMessage(at: index, message)
        } else {
            target.addMessage(NormalizedMessage(role: .user, content: sample))
        }
    }

    func copyActiveResponse() {
        let text: String
        if ui.mainView == .eval {
            let runners = evalRunners
            let parts = runners.compactMap { runner -> (String, String)? in
                let content = evalResults[runner.id]?.content.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return content.isEmpty ? nil : (runner.label, content)
            }
            if parts.count == 1 {
                text = parts[0].1
            } else {
                text = parts.map { "## \($0.0)\n\n\($0.1)" }.joined(separator: "\n\n")
            }
        } else {
            let streamed = response.streamingContent.trimmingCharacters(in: .whitespacesAndNewlines)
            text = streamed.isEmpty ? (response.response?.content ?? "") : streamed
        }
        guard !text.isEmpty else {
            toasts.show(L10n.string("navigation.cmdNoResponseToCopy"))
            return
        }
        copyText(text)
    }

    func copyText(_ text: String) {
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        toasts.show(L10n.string("common.copiedToClipboard"))
    }

    func toggleTheme() {
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        theme.toggle(currentlyDark: dark)
    }

    func exportCurrentRequest() {
        let data = CurrentRequestExport(
            sentRequest: response.sentRequest, response: response.response, rawRequest: response.rawRequest,
            rawResponse: response.rawResponse, requestUrl: response.requestUrl, requestHeaders: response.requestHeaders,
            responseHeaders: response.responseHeaders, error: response.error,
            durationMs: response.durationMs.map(Double.init), statusCode: response.statusCode)
        if let file = try? currentRequestExportFile(data, providers: providers.providers) { export(file) }
    }

    func toggleHistoryCompare(_ id: String) {
        if let index = historyCompareIds.firstIndex(of: id) {
            historyCompareIds.remove(at: index)
        } else if historyCompareIds.count < 2 {
            historyCompareIds.append(id)
        } else {
            historyCompareIds = [historyCompareIds[1], id]
        }
    }

    func toggleEvalCompare(_ id: String) {
        if let index = evalCompareIds.firstIndex(of: id) {
            evalCompareIds.remove(at: index)
        } else if evalCompareIds.count < 2 {
            evalCompareIds.append(id)
        } else {
            evalCompareIds = [evalCompareIds[1], id]
        }
    }

    func loadEvalRun(_ record: EvalRunRecord) {
        guard !evalRunning, !evalJudging else {
            toasts.show(L10n.string("eval.stopActiveEvalToast"))
            return
        }
        let request = record.request
        evalComposer.loadFromHistory(
            messages: request.messages, systemPrompt: request.systemPrompt, temperature: request.temperature,
            maxTokens: request.maxTokens, topP: request.topP, topK: request.topK,
            frequencyPenalty: request.frequencyPenalty, presencePenalty: request.presencePenalty,
            paramEnabled: request.paramEnabled ?? PartialParamEnabledState(), stream: request.stream,
            thinkingEnabled: request.thinkingEnabled ?? evalComposer.snapshot.thinkingEnabled,
            thinkingBudgetTokens: request.thinkingBudgetTokens ?? evalComposer.snapshot.thinkingBudgetTokens,
            effort: request.effort ?? evalComposer.snapshot.effort,
            reasoningMode: request.reasoningMode ?? evalComposer.snapshot.reasoningMode,
            verbosity: request.verbosity ?? evalComposer.snapshot.verbosity,
            customHeaders: request.customHeaders)
        evalRunners = record.runners
        evalResults = Dictionary(uniqueKeysWithValues: record.results.map { ($0.runnerId, $0) })
        evalResultRunners = record.runners
        evalExecutionRequest = record.request
        lastSavedEvalId = record.id
        pendingEvalRecord = record
        judgeConfig = record.judgeConfig
        judgeResult = record.judgeResult
        evalCompareIds = []
        ui.mainView = .eval
    }

    var hasComposerDraft: Bool {
        let snapshot = composer.snapshot
        if !snapshot.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if snapshot.messages.contains(where: {
            !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.hasAttachments
        }) {
            return true
        }
        return snapshot.customHeaders.contains {
            !$0.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    var compatibilityPreviewWarnings: [String] {
        guard let provider = providers.selectedProvider else { return [] }
        let source = composer
        let messages = filterComposerMessages(source.messages)
        guard !messages.isEmpty else { return [] }
        let compatibility = buildCompatibleRequestFromComposer(
            composer: source.snapshot.requestFields, messages: messages, model: providers.selectedModel,
            provider: provider, selectedModelId: providers.selectedModelId)
        return compatibility.blockingErrors + compatibility.warnings
    }

    func persistActiveTab() {
        guard tabs.loaded else { return }
        persistTask?.cancel()
        persistTask = nil
        persistGeneration += 1
        let generation = persistGeneration
        let showDraft = hasComposerDraft
        if showDraft { draftStatus = .saving }
        tabs.updateActive(
            composer: composer.snapshot, selection: currentSelection(), label: requestTabLabel(composer.messages),
            response: response.snapshot())
        Task {
            do {
                try await tabs.persist()
                guard generation == persistGeneration else { return }
                draftStatus = showDraft ? .saved : .idle
            } catch {
                guard generation == persistGeneration else { return }
                draftStatus = .failed
            }
        }
    }

    func schedulePersist() {
        guard tabs.loaded else { return }
        persistTask?.cancel()
        if hasComposerDraft { draftStatus = .saving }
        persistTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            persistActiveTab()
        }
    }

    func currentSelection() -> RequestSelection {
        RequestSelection(
            providerId: providers.selectedProviderId, modelId: providers.selectedModelId,
            environmentId: environments.selectedEnvironmentId)
    }

    func restoreSelection(_ selection: RequestSelection) {
        Task {
            // Match the web tab restore: a deleted or cleared provider, model, or
            // environment stays empty instead of falling back to the first model.
            try? await providers.applyRequestSelection(
                providerId: selection.providerId, modelId: selection.modelId)
            environments.restoreEnvironment(selection.environmentId)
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

    private func restoreHistorySelection(_ entry: HistoryEntry) {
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

    func attachFile(to index: Int) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = supportedFileAccept.compactMap { UTType(filenameExtension: $0) }
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard isSupportedAttachmentFilename(url.lastPathComponent) else { continue }
            let byteCount = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if byteCount > maxAttachmentBytes {
                toasts.show(L10n.string("request.attachmentTooLarge"))
                continue
            }
            guard let data = try? Data(contentsOf: url) else {
                toasts.show(L10n.string("request.attachmentReadError"))
                continue
            }
            if data.count > maxAttachmentBytes {
                toasts.show(L10n.string("request.attachmentTooLarge"))
                continue
            }
            let mime = guessMimeType(url.lastPathComponent)
            let uri = "data:\(mime);base64,\(data.base64EncodedString())"
            workspaceComposer.addAttachment(
                messageIndex: index,
                MessageAttachment(filename: url.lastPathComponent, mimeType: mime, data: uri))
        }
    }

    func attachURL(_ raw: String, to index: Int, composer: ComposerStore) {
        guard let attachment = urlMessageAttachment(raw) else { return }
        composer.addAttachment(messageIndex: index, attachment)
    }

    func export(_ file: ExportFile) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = file.filename
        panel.allowedContentTypes = [UTType(filenameExtension: file.fileExtension) ?? .json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? file.contents.write(to: url, atomically: true, encoding: .utf8)
    }

    func resetProvidersOnly() async {
        do {
            try await providers.resetAllProviders()
            toasts.show(L10n.string("settings.resetProvidersOnly"))
        } catch {
            toasts.show(error.localizedDescription)
        }
    }

    func resetEntireApplication() async {
        cancelSend()
        cancelEval()
        do {
            try secrets.removeAll()
            try await database.deleteEverything()
            theme.setTheme(.light)
            providers = ProviderStore(database: database, secrets: secrets)
            history = HistoryStore(database: database)
            collections = CollectionStore(database: database)
            environments = EnvironmentStore(database: database)
            evalRuns = EvalRunsStore(database: database)
            proxy = ProxyStore(database: database)
            tabs = TabStore(database: database)
            catalog = makeCatalogStore()
            composer.reset()
            evalComposer.reset()
            response.reset()
            historyFilters = HistoryFilters()
            evalRunners = []
            evalResults = [:]
            evalResultRunners = []
            evalExecutionRequest = nil
            judgeResult = nil
            evalCompareIds = []
            lastSavedEvalId = nil
            pendingEvalRecord = nil
            historyCompareMode = false
            historyCompareIds = []
            draftStatus = .idle
            await bootstrap()
            if let tab = tabs.activeTab {
                composer.apply(tab.composer)
                response.apply(tab.response)
            }
            toasts.show(L10n.string("settings.resetEntireApplication"))
        } catch {
            reportLoadFailure("common.resourceProviders", error)
        }
    }

    func importProviders() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let json: JSONValue
        do {
            json = try JSONValue.parse(data: Data(contentsOf: url))
        } catch {
            let detail = (error as? JSONParseError)?.description ?? error.localizedDescription
            toasts.show(L10n.string("common.importFailed", ["detail": detail]))
            return
        }
        let items = json["data"]?.arrayValue ?? json.arrayValue ?? []
        Task {
            var imported = 0
            var failure: String?
            for item in items {
                guard let encoded = try? JSONEncoder().encode(item),
                    var provider = try? RoshiJSON.decode(ProviderConfig.self, from: encoded)
                else { continue }
                provider.id = makeID()
                provider.isBuiltIn = false
                if provider.apiKey == redactedValue { provider.apiKey = "" }
                do {
                    _ = try await providers.addProvider(provider)
                    imported += 1
                } catch {
                    failure =
                        error.localizedDescription == "MAX_CUSTOM_PROVIDERS"
                        ? L10n.string("providers.customLimit", ["count": String(maxCustomProviders)])
                        : error.localizedDescription
                    break
                }
            }
            if let failure {
                toasts.show(failure)
            } else if imported == 0 {
                toasts.show(L10n.string("common.importFailed", ["detail": L10n.string("common.unknown")]))
            } else {
                toasts.show(L10n.string("common.import"))
            }
        }
    }

    func generatedCode() -> String {
        switch codeGeneration() {
        case .snippet(let code): return code
        case .unavailable: return ""
        }
    }

    func codeGeneration() -> CodeGenerationState {
        guard let provider = providers.selectedProvider, providers.selectedModel != nil else {
            return .unavailable(L10n.string("response.codeNoProvider"))
        }
        let source = workspaceComposer
        let messages = filterComposerMessages(source.messages)
        if messages.isEmpty { return .unavailable(L10n.string("response.codeEnterMessage")) }
        if messages.contains(where: { ($0.attachments?.isEmpty == false) }) {
            return .unavailable(
                L10n.string("response.codegenAttachmentsUnavailable") + "\n"
                    + L10n.string("response.codegenAttachmentsHint"))
        }
        var fields = source.snapshot.requestFields
        fields.messages = messages
        fields.systemPrompt = source.snapshot.systemPrompt
        let stream = codeStreamOverride ?? source.snapshot.stream
        let compatibility = buildCompatibleRequestFromComposer(
            composer: fields, messages: messages, model: providers.selectedModel, provider: provider,
            selectedModelId: providers.selectedModelId, streamOverride: stream)
        if !compatibility.blockingErrors.isEmpty {
            return .unavailable(compatibility.blockingErrors.joined(separator: "\n"))
        }
        return .snippet(
            generateCode(
                language: codeLanguage, provider: provider, request: compatibility.request,
                customHeaders: headersToRecord(source.snapshot.customHeaders)))
    }

    func exportGeneratedCode() {
        guard case .snippet(let code) = codeGeneration(), !code.isEmpty else { return }
        let label = codeLanguage == .python ? "Python" : codeLanguage == .node ? "Node" : "cURL"
        export(codeSnippetExportFile(code: code, label: label))
    }

    func refreshCatalog() async {
        catalog = makeCatalogStore()
        await catalog.load(force: true)
    }

    /// Rebuilds the catalog client after proxy settings change, keeping the loaded model list.
    func reloadCatalogSession() {
        let models = catalog.models
        let status = catalog.status
        let error = catalog.error
        let lastLoadedAt = catalog.lastLoadedAt
        catalog = makeCatalogStore()
        catalog.adopt(models: models, status: status, error: error, lastLoadedAt: lastLoadedAt)
    }

    private func makeCatalogStore() -> ModelCatalogStore {
        let session = proxy.config.makeSession()
        return ModelCatalogStore(api: ModelsAPI(session: session, database: database))
    }

    func runEval() {
        guard workspaceReady else { return }
        guard !evalRunning, !evalJudging else { return }
        evalError = nil
        if evalRunners.isEmpty {
            evalError = L10n.string("eval.noRunnersError")
            return
        }
        let shared = EvalSharedRequest(
            messages: filterComposerMessages(evalComposer.messages), systemPrompt: evalComposer.snapshot.systemPrompt,
            temperature: evalComposer.snapshot.temperature, maxTokens: evalComposer.snapshot.maxTokens,
            topP: evalComposer.snapshot.topP,
            topK: evalComposer.snapshot.topK, frequencyPenalty: evalComposer.snapshot.frequencyPenalty,
            presencePenalty: evalComposer.snapshot.presencePenalty,
            paramEnabled: PartialParamEnabledState(evalComposer.snapshot.paramEnabled),
            stream: evalComposer.snapshot.stream,
            customHeaders: headersToHistoryEntries(evalComposer.snapshot.customHeaders),
            thinkingEnabled: false, thinkingBudgetTokens: 0, effort: "", reasoningMode: "", verbosity: "")
        let prepared: EvalSharedRequest
        switch prepareEvalSharedRequest(shared, environment: environments.selectedEnvironment) {
        case .ready(let request):
            prepared = request
        case .missingVariables(let names):
            let notice = missingEnvironmentVariablesNotice(
                names: names, hasEnvironment: environments.selectedEnvironment != nil)
            evalError = notice.message
            return
        case .noMessages:
            evalError = L10n.string("eval.noMessagesError")
            return
        }
        let runners = evalRunners
        let providers = providers.providers
        let engine = EvalRunnerEngine(client: client)
        evalRunning = true
        lastSavedEvalId = nil
        pendingEvalRecord = nil
        evalResultRunners = runners
        evalExecutionRequest = prepared
        evalResults = Dictionary(uniqueKeysWithValues: runners.map { ($0.id, EvalRunResult(runnerId: $0.id)) })
        evalTask = Task {
            let results = await engine.run(runners: runners, providers: providers, request: prepared) { result in
                await MainActor.run { self.evalResults[result.runnerId] = result }
            }
            for result in results { evalResults[result.runnerId] = result }
            evalRunning = false
            if judgeConfig.enabled {
                evalJudging = true
                judgeResult = await engine.judge(
                    config: judgeConfig, providers: providers, request: prepared, runners: runners, results: results)
                evalJudging = false
            }
            let finished = EvalRunRecord(
                request: prepared, runners: runners, results: results, judgeConfig: judgeConfig,
                judgeResult: judgeResult)
            pendingEvalRecord =
                (try? redactedEvalRunRecord(
                    finished, providers: providers,
                    secrets: executionRedactionSecrets(environments.selectedEnvironment))) ?? finished
            lastSavedEvalId = nil
            evalRunning = false
            evalJudging = false
            evalTask = nil
        }
    }

    func cancelEval() { evalTask?.cancel() }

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

    var canSaveCurrentEvalRun: Bool {
        !evalRunning && !evalJudging && !evalRecordRunners.isEmpty
    }

    private var evalRecordRunners: [EvalRunner] {
        evalResultRunners.isEmpty ? evalRunners : evalResultRunners
    }

    func beginSaveEvalRun() {
        guard canSaveCurrentEvalRun else { return }
        if let id = lastSavedEvalId, let record = evalRuns.records.first(where: { $0.id == id }) {
            evalSaveName = record.name ?? ""
            evalSaveCollectionId = record.collectionId
        } else {
            evalSaveName = pendingEvalRecord?.name ?? ""
            evalSaveCollectionId = pendingEvalRecord?.collectionId
        }
        showEvalSaveDialog = true
    }

    func saveFinishedEvalRun() async {
        guard var record = currentEvalExportRecord() else {
            showEvalSaveDialog = false
            return
        }
        let name = evalSaveName.trimmingCharacters(in: .whitespacesAndNewlines)
        record.name = name.isEmpty ? nil : name
        record.collectionId = evalSaveCollectionId
        do {
            record = try redactedEvalRunRecord(
                record, providers: providers.providers,
                secrets: executionRedactionSecrets(environments.selectedEnvironment))
            let saved = try await evalRuns.save(record)
            lastSavedEvalId = saved.id
            pendingEvalRecord = saved
            showEvalSaveDialog = false
            toasts.show(L10n.string("eval.savedToast"))
        } catch {
            toasts.show(error.localizedDescription)
        }
    }

    func exportCurrentEvalRun(csv: Bool) {
        guard !evalRunning, let record = currentEvalExportRecord() else { return }
        if csv {
            if let file = try? evalRunCSVExportFile(record, providers: providers.providers) { export(file) }
        } else if let file = try? evalRunJSONExportFile(record, providers: providers.providers) {
            export(file)
        }
    }

    var canExportCurrentEvalRun: Bool {
        !evalRunning && currentEvalExportRecord() != nil
    }

    private func currentEvalExportRecord() -> EvalRunRecord? {
        if let pendingEvalRecord { return pendingEvalRecord }
        if let id = lastSavedEvalId, let record = evalRuns.records.first(where: { $0.id == id }) { return record }
        let runners = evalRecordRunners
        guard !runners.isEmpty else { return nil }
        let request = evalExecutionRequest ?? evalComposerSharedRequest()
        return EvalRunRecord(
            request: request, runners: runners,
            results: runners.map { evalResults[$0.id] ?? EvalRunResult(runnerId: $0.id) },
            judgeConfig: judgeConfig, judgeResult: judgeResult)
    }

    private func evalComposerSharedRequest() -> EvalSharedRequest {
        let snapshot = evalComposer.snapshot
        return EvalSharedRequest(
            messages: filterComposerMessages(evalComposer.messages), systemPrompt: snapshot.systemPrompt,
            temperature: snapshot.temperature, maxTokens: snapshot.maxTokens, topP: snapshot.topP, topK: snapshot.topK,
            frequencyPenalty: snapshot.frequencyPenalty, presencePenalty: snapshot.presencePenalty,
            paramEnabled: PartialParamEnabledState(snapshot.paramEnabled), stream: snapshot.stream,
            customHeaders: headersToHistoryEntries(snapshot.customHeaders))
    }

    enum DiscardAction: Equatable {
        case newRequest
        case closeTab(String)
        case restoreHistory(String)
        case loadSavedRequest(String)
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

    func moveEvalRun(_ id: String, to collectionId: String?) async {
        do {
            try await evalRuns.moveRun(id, to: collectionId)
            let name =
                collectionId.flatMap { target in evalRuns.collections.first { $0.id == target }?.name }
                ?? L10n.string("collections.ungrouped")
            toasts.show(L10n.string("eval.movedToToast", ["name": name]))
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

    func updateEvalResult(_ runnerId: String, _ update: (inout EvalRunResult) -> Void) {
        guard var result = evalResults[runnerId] else { return }
        update(&result)
        evalResults[runnerId] = result
        if var pending = pendingEvalRecord,
            let index = pending.results.firstIndex(where: { $0.runnerId == runnerId })
        {
            pending.results[index] = result
            pendingEvalRecord = pending
        }
        guard let id = lastSavedEvalId, var record = evalRuns.records.first(where: { $0.id == id }),
            let index = record.results.firstIndex(where: { $0.runnerId == runnerId })
        else { return }
        record.results[index] = result
        pendingEvalRecord = record
        Task { try? await evalRuns.save(record) }
    }

    func comparePromptAcrossModels() {
        evalComposer.apply(composer.snapshot)
        if let providerId = providers.selectedProviderId, let modelId = providers.selectedModelId {
            addEvalRunner(providerId: providerId, modelId: modelId)
        }
        evalError = nil
        evalCompareIds = []
        // A finished run keeps its judge scores when the request prompt is copied over, matching the web eval store.
        if evalExecutionRequest == nil && lastSavedEvalId == nil { judgeResult = nil }
        ui.mainView = .eval
        toasts.show(L10n.string("request.compareToast"))
    }

    func addEvalRunner(providerId: String, modelId: String) {
        guard let provider = providers.providers.first(where: { $0.id == providerId }) else { return }
        guard provider.models.contains(where: { $0.id == modelId }) else { return }
        guard !evalRunners.contains(where: { $0.providerId == provider.id && $0.modelId == modelId }) else { return }
        evalRunners.append(
            EvalRunner(
                providerId: provider.id, providerName: provider.name, modelId: modelId,
                label: "\(provider.name) / \(modelId)"))
    }
}

enum ResponseTab: String, CaseIterable, Identifiable {
    case chat, raw, headers, code
    var id: String { rawValue }
}

enum DraftPersistenceStatus: Equatable {
    case idle, saving, saved, failed
}

enum NamePrompt: Identifiable, Equatable {
    case newFolder
    case renameFolder(String)
    case renameRequest(String)
    case newEvalFolder
    case renameEvalFolder(String)
    case renameEvalRun(String)

    var id: String {
        switch self {
        case .newFolder: "new-folder"
        case .renameFolder(let id): "rename-folder-\(id)"
        case .renameRequest(let id): "rename-request-\(id)"
        case .newEvalFolder: "new-eval-folder"
        case .renameEvalFolder(let id): "rename-eval-folder-\(id)"
        case .renameEvalRun(let id): "rename-eval-run-\(id)"
        }
    }

    var titleKey: String {
        switch self {
        case .newFolder, .newEvalFolder: "collections.newFolder"
        case .renameFolder: "collections.renameFolder"
        case .renameEvalFolder: "eval.renameFolderTitle"
        case .renameRequest: "collections.renameRequest"
        case .renameEvalRun: "eval.renameRunTitle"
        }
    }

    var placeholderKey: String {
        switch self {
        case .newFolder, .renameFolder: "collections.folderName"
        case .renameRequest: "collections.requestName"
        case .newEvalFolder, .renameEvalFolder: "eval.folderName"
        case .renameEvalRun: "eval.runName"
        }
    }

    var submitKey: String {
        switch self {
        case .newFolder: "common.create"
        case .newEvalFolder: "eval.create"
        case .renameFolder, .renameRequest: "common.rename"
        case .renameEvalFolder, .renameEvalRun: "eval.rename"
        }
    }
}
