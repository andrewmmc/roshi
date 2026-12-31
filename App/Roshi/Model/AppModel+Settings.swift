import Foundation
import RoshiKit

extension AppModel {
    func toggleTheme() {
        theme.toggle(currentlyDark: theme.theme == .dark)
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

    func makeCatalogStore() -> ModelCatalogStore {
        let session = proxy.config.makeSession()
        return ModelCatalogStore(api: ModelsAPI(session: session, database: database))
    }
}
