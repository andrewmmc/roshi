import AppKit
import Foundation
import RoshiKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable
final class AppModel {
    let database: AppDatabase
    private let secrets: any SecretStore
    var providers: ProviderStore
    var composer = ComposerStore()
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

    var loadError: String?
    var historyFilters = HistoryFilters()
    var responseTab: ResponseTab = .chat
    var codeLanguage: CodeLanguage = .python
    var evalRunners: [EvalRunner] = []
    var evalResults: [String: EvalRunResult] = [:]
    var judgeConfig = JudgeConfig(enabled: false, runner: nil, rubric: defaultJudgeRubric)
    var judgeResult: JudgeResult?
    var evalRunning = false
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
    var historyCompareMode = false
    var historyCompareIds: [String] = []
    var historyFiltersOpen = false
    var evalCompareIds: [String] = []
    var draftStatus: DraftPersistenceStatus = .idle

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

    var sendDisabledReason: String? {
        if providers.selectedProvider == nil { return L10n.string("request.selectAProvider") }
        if providers.selectedModelId == nil { return L10n.string("request.selectAModel") }
        if providers.selectedProvider?.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true {
            return L10n.string("request.addApiKey")
        }
        return nil
    }

    var modalPresented: Bool {
        ui.settingsOpen || ui.commandPaletteOpen || ui.shortcutsOpen || ui.aboutOpen || historyFiltersOpen
            || showSaveDialog || environmentPreviewOpen || namePrompt != nil
    }

    func cancelActiveWork() {
        guard !modalPresented else { return }
        if evalRunning {
            cancelEval()
        } else if response.isLoading {
            cancelSend()
        }
    }

    var client: LLMClient { LLMClient(proxy: proxy.config) }

    func bootstrap() async {
        do {
            try await proxy.load()
            catalog = makeCatalogStore()
            try await providers.load()
            try await history.load()
            try await collections.load()
            try await environments.load()
            try await evalRuns.load()
            try await tabs.load(
                selection: RequestSelection(
                    providerId: providers.selectedProviderId, modelId: providers.selectedModelId,
                    environmentId: environments.selectedEnvironmentId))
            if let tab = tabs.activeTab { composer.apply(tab.composer) }
            await catalog.load()
        } catch {
            loadError = error.localizedDescription
        }
    }

    func send() {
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

    func newRequest() {
        composer.reset()
        response.reset()
        persistActiveTab()
    }

    func addTab() {
        persistActiveTab()
        guard tabs.addTab(composer: .initial(), selection: currentSelection()) != nil else {
            toasts.show(L10n.string("request.newTabWhileRunning"))
            return
        }
        composer.reset()
        response.reset()
    }

    func selectTab(_ id: String) {
        persistActiveTab()
        tabs.select(id)
        if let tab = tabs.activeTab {
            composer.apply(tab.composer)
            restoreSelection(tab.selection)
        }
        response.reset()
    }

    func closeTab(_ id: String) {
        tabs.close(id)
        if let tab = tabs.activeTab {
            composer.apply(tab.composer)
            restoreSelection(tab.selection)
        }
    }

    func closeActiveTab() {
        guard let id = tabs.activeTab?.id else { return }
        closeTab(id)
    }

    func duplicateTab() {
        persistActiveTab()
        guard tabs.duplicateActive() != nil else {
            toasts.show(L10n.string("navigation.cmdTabLimit", ["count": String(maxRequestTabs)]))
            return
        }
        if let tab = tabs.activeTab {
            composer.apply(tab.composer)
            restoreSelection(tab.selection)
        }
        response.reset()
    }

    func selectAdjacentTab(_ delta: Int) {
        persistActiveTab()
        tabs.selectAdjacent(delta)
        if let tab = tabs.activeTab {
            composer.apply(tab.composer)
            restoreSelection(tab.selection)
        }
        response.reset()
    }

    func insertSamplePrompt() {
        let sample = L10n.string("onboarding.samplePrompt")
        if let index = composer.messages.firstIndex(where: { $0.role == .user }) {
            var message = composer.messages[index]
            message.content = sample
            composer.updateMessage(at: index, message)
        } else {
            composer.addMessage(NormalizedMessage(role: .user, content: sample))
        }
    }

    func copyActiveResponse() {
        let text: String
        if ui.mainView == .eval {
            text = evalRunners.compactMap {
                evalResults[$0.id]?.content.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }.joined(separator: "\n\n")
        } else {
            let streamed = response.streamingContent.trimmingCharacters(in: .whitespacesAndNewlines)
            text = streamed.isEmpty ? (response.response?.content ?? "") : streamed
        }
        guard !text.isEmpty else {
            toasts.show(L10n.string("navigation.cmdNoResponseToCopy"))
            return
        }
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
        let request = record.request
        composer.loadFromHistory(
            messages: request.messages, systemPrompt: request.systemPrompt, temperature: request.temperature,
            maxTokens: request.maxTokens, topP: request.topP, topK: request.topK,
            frequencyPenalty: request.frequencyPenalty, presencePenalty: request.presencePenalty,
            paramEnabled: request.paramEnabled ?? PartialParamEnabledState(), stream: request.stream,
            thinkingEnabled: request.thinkingEnabled ?? composer.snapshot.thinkingEnabled,
            thinkingBudgetTokens: request.thinkingBudgetTokens ?? composer.snapshot.thinkingBudgetTokens,
            effort: request.effort ?? composer.snapshot.effort,
            reasoningMode: request.reasoningMode ?? composer.snapshot.reasoningMode,
            verbosity: request.verbosity ?? composer.snapshot.verbosity,
            customHeaders: request.customHeaders)
        evalRunners = record.runners
        evalResults = Dictionary(uniqueKeysWithValues: record.results.map { ($0.runnerId, $0) })
        lastSavedEvalId = record.id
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
        let messages = filterComposerMessages(composer.messages)
        guard !messages.isEmpty else { return [] }
        let compatibility = buildCompatibleRequestFromComposer(
            composer: composer.snapshot.requestFields, messages: messages, model: providers.selectedModel,
            provider: provider, selectedModelId: providers.selectedModelId)
        return compatibility.blockingErrors + compatibility.warnings
    }

    func persistActiveTab() {
        persistTask?.cancel()
        persistTask = nil
        persistGeneration += 1
        let generation = persistGeneration
        let showDraft = hasComposerDraft
        if showDraft { draftStatus = .saving }
        tabs.updateActive(composer: composer.snapshot, selection: currentSelection(), label: providers.selectedModelId)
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
            if let providerId = selection.providerId { try? await providers.selectProvider(providerId) }
            if let modelId = selection.modelId { try? await providers.selectModel(modelId) }
            environments.selectEnvironment(selection.environmentId)
        }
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
        restoreSelection(
            RequestSelection(
                providerId: entry.providerId, modelId: entry.modelId, environmentId: environments.selectedEnvironmentId)
        )
        ui.mainView = .request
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

    func saveCurrentRequest() async {
        do {
            let activeId = composer.snapshot.activeSavedRequestId
            let saved: SavedRequest
            if let activeId, collections.savedRequests.contains(where: { $0.id == activeId && $0.isTemplate != true }) {
                saved = try await collections.updateSavedRequest(
                    activeId, name: saveName, provider: providers.selectedProvider,
                    modelId: providers.selectedModelId, snapshot: snapshotForSave())
                if saved.collectionId != saveCollectionId {
                    _ = try await collections.moveSavedRequest(saved.id, to: saveCollectionId)
                }
                toasts.show(L10n.string("collections.savedRequestUpdated"))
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
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let data = try? Data(contentsOf: url) else { continue }
            let mime = guessMimeType(url.lastPathComponent)
            let uri = "data:\(mime);base64,\(data.base64EncodedString())"
            composer.addAttachment(
                messageIndex: index,
                MessageAttachment(filename: url.lastPathComponent, mimeType: mime, data: uri))
        }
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
            theme.setTheme(.system)
            language.setLanguage(AppLanguage.detect())
            providers = ProviderStore(database: database, secrets: secrets)
            history = HistoryStore(database: database)
            collections = CollectionStore(database: database)
            environments = EnvironmentStore(database: database)
            evalRuns = EvalRunsStore(database: database)
            proxy = ProxyStore(database: database)
            tabs = TabStore(database: database)
            catalog = makeCatalogStore()
            composer.reset()
            response.reset()
            historyFilters = HistoryFilters()
            evalRunners = []
            evalResults = [:]
            judgeResult = nil
            evalCompareIds = []
            historyCompareMode = false
            historyCompareIds = []
            draftStatus = .idle
            loadError = nil
            await bootstrap()
            if let tab = tabs.activeTab { composer.apply(tab.composer) }
            toasts.show(L10n.string("settings.resetEntireApplication"))
        } catch {
            loadError = error.localizedDescription
        }
    }

    func importProviders() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url),
            let json = try? JSONValue.parse(data: data)
        else { return }
        let items = json["data"]?.arrayValue ?? json.arrayValue ?? []
        Task {
            for item in items {
                guard let encoded = try? JSONEncoder().encode(item),
                    var provider = try? RoshiJSON.decode(ProviderConfig.self, from: encoded)
                else { continue }
                provider.id = makeID()
                provider.isBuiltIn = false
                if provider.apiKey == redactedValue { provider.apiKey = "" }
                _ = try? await providers.addProvider(provider)
            }
            toasts.show(L10n.string("common.save"))
        }
    }

    func generatedCode() -> String {
        guard let provider = providers.selectedProvider else { return "" }
        let interpolated = interpolateComposerFields(
            messages: filterComposerMessages(composer.messages), systemPrompt: composer.snapshot.systemPrompt,
            customHeaders: composer.snapshot.customHeaders, environment: environments.selectedEnvironment)
        var fields = composer.snapshot.requestFields
        fields.messages = interpolated.messages
        fields.systemPrompt = interpolated.systemPrompt
        let compatibility = buildCompatibleRequestFromComposer(
            composer: fields, messages: interpolated.messages, model: providers.selectedModel, provider: provider,
            selectedModelId: providers.selectedModelId)
        return generateCode(
            language: codeLanguage, provider: provider, request: compatibility.request,
            customHeaders: headersToRecord(interpolated.customHeaders))
    }

    func refreshCatalog() async {
        catalog = makeCatalogStore()
        await catalog.load(force: true)
    }

    private func makeCatalogStore() -> ModelCatalogStore {
        let session = URLSession(configuration: proxy.config.sessionConfiguration())
        return ModelCatalogStore(api: ModelsAPI(session: session, database: database))
    }

    func runEval() {
        guard !evalRunning else { return }
        evalError = nil
        if evalRunners.isEmpty {
            evalError = L10n.string("eval.noRunnersError")
            return
        }
        let shared = EvalSharedRequest(
            messages: filterComposerMessages(composer.messages), systemPrompt: composer.snapshot.systemPrompt,
            temperature: composer.snapshot.temperature, maxTokens: composer.snapshot.maxTokens,
            topP: composer.snapshot.topP,
            topK: composer.snapshot.topK, frequencyPenalty: composer.snapshot.frequencyPenalty,
            presencePenalty: composer.snapshot.presencePenalty,
            paramEnabled: PartialParamEnabledState(composer.snapshot.paramEnabled), stream: composer.snapshot.stream,
            customHeaders: headersToHistoryEntries(composer.snapshot.customHeaders),
            thinkingEnabled: composer.snapshot.thinkingEnabled,
            thinkingBudgetTokens: composer.snapshot.thinkingBudgetTokens, effort: composer.snapshot.effort,
            reasoningMode: composer.snapshot.reasoningMode, verbosity: composer.snapshot.verbosity)
        let prepared: EvalSharedRequest
        switch prepareEvalSharedRequest(shared, environment: environments.selectedEnvironment) {
        case .ready(let request):
            prepared = request
        case .missingVariables(let names):
            evalError = L10n.string(
                "environments.missingVariables", ["list": names.joined(separator: ", ")])
            return
        case .noMessages:
            evalError = L10n.string("eval.noMessagesError")
            return
        }
        let runners = evalRunners
        let providers = providers.providers
        let engine = EvalRunnerEngine(client: client)
        evalRunning = true
        evalResults = Dictionary(uniqueKeysWithValues: runners.map { ($0.id, EvalRunResult(runnerId: $0.id)) })
        evalTask = Task {
            let results = await engine.run(runners: runners, providers: providers, request: prepared) { result in
                Task { @MainActor in self.evalResults[result.runnerId] = result }
            }
            for result in results { evalResults[result.runnerId] = result }
            if judgeConfig.enabled {
                judgeResult = await engine.judge(
                    config: judgeConfig, providers: providers, request: prepared, runners: runners, results: results)
            }
            let record = EvalRunRecord(
                request: prepared, runners: runners, results: results, judgeConfig: judgeConfig,
                judgeResult: judgeResult)
            if let saved = try? await evalRuns.save(record) {
                lastSavedEvalId = saved.id
                nameDraft = saved.name ?? ""
                namePrompt = .renameEvalRun(saved.id)
            }
            evalRunning = false
            evalTask = nil
        }
    }

    func cancelEval() { evalTask?.cancel() }

    func beginSaveRequest() {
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

    func applyNamePrompt() async {
        guard let prompt = namePrompt else { return }
        do {
            switch prompt {
            case .newFolder:
                _ = try await collections.addCollection(name: nameDraft)
                toasts.show(L10n.string("collections.folderCreated"))
            case .renameFolder(let id):
                try await collections.renameCollection(id, name: nameDraft)
                toasts.show(L10n.string("collections.folderRenamed"))
            case .renameRequest(let id):
                try await collections.renameSavedRequest(id, name: nameDraft)
                toasts.show(L10n.string("collections.requestRenamed"))
            case .newEvalFolder:
                _ = try await evalRuns.addCollection(name: nameDraft)
            case .renameEvalFolder(let id):
                try await evalRuns.renameCollection(id, name: nameDraft)
            case .renameEvalRun(let id):
                try await evalRuns.rename(id, name: nameDraft)
                toasts.show(L10n.string("eval.savedToast"))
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
        guard let id = lastSavedEvalId, var record = evalRuns.records.first(where: { $0.id == id }),
            let index = record.results.firstIndex(where: { $0.runnerId == runnerId })
        else { return }
        record.results[index] = result
        Task { try? await evalRuns.save(record) }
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
        case .renameFolder, .renameEvalFolder: "collections.renameFolder"
        case .renameRequest: "collections.renameRequest"
        case .renameEvalRun: "eval.renameRunTitle"
        }
    }
}
