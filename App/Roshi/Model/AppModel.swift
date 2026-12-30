import Foundation
import RoshiKit
import SwiftUI

@MainActor @Observable
final class AppModel {
    let database: AppDatabase
    let secrets: any SecretStore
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
    /// The environment open in Settings, kept here so closing Settings can check it for unsaved edits.
    var environmentDraft: EnvironmentDraft?
    var namePrompt: NamePrompt?
    var nameDraft = ""
    var lastSavedEvalId: String?
    var pendingEvalRecord: EvalRunRecord?
    var showEvalSaveDialog = false
    var evalSaveName = ""
    var evalSaveCollectionId: String?
    var discardAction: DiscardAction?
    var windowConfirm: WindowConfirm?
    var closeTabFromPalette = false
    var historyCompareMode = false
    var historyCompareIds: [String] = []
    var historyFiltersOpen = false
    var evalCompareIds: [String] = []
    var draftStatus: DraftPersistenceStatus = .idle
    /// Keyboard tab moves keep focus on the tab strip instead of the composer.
    var preserveTabKeyboardFocus = false
    var sendTask: Task<Void, Never>?
    var evalTask: Task<Void, Never>?
    var persistTask: Task<Void, Never>?
    var persistGeneration = 0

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

    var modalPresented: Bool {
        ui.settingsOpen || ui.commandPaletteOpen || ui.shortcutsOpen || ui.aboutOpen || historyFiltersOpen
            || showSaveDialog || showEvalSaveDialog || environmentPreviewOpen || namePrompt != nil
            || discardAction != nil || windowConfirm != nil
    }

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

    func importLegacyLibrary() async {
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

    func loadStore(_ resourceKey: String, _ load: () async throws -> Void) async {
        do {
            try await load()
        } catch {
            reportLoadFailure(resourceKey, error)
        }
    }

    func reportLoadFailure(_ resourceKey: String, _ error: Error) {
        toasts.show(
            L10n.string(
                "common.loadFailed",
                ["resource": L10n.string(resourceKey), "detail": error.localizedDescription]),
            duration: 6)
    }
}
