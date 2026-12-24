import Foundation
import Testing

@testable import RoshiKit

@MainActor @Suite struct BasicStoreTests {
    @Test func toastsQueueAndRemove() {
        let store = ToastStore()
        let toast = store.show("Saved")
        #expect(store.toasts.map(\.message) == ["Saved"])
        #expect(toast.duration == ToastStore.defaultDuration)
        store.remove(toast.id)
        #expect(store.toasts.isEmpty)
    }

    @Test func themePersistsInDefaults() throws {
        let defaults = try #require(UserDefaults(suiteName: "roshi-theme-\(makeID())"))
        let store = ThemeStore(defaults: defaults)
        #expect(store.theme == .light)
        store.toggle(currentlyDark: false)
        #expect(ThemeStore(defaults: defaults).theme == .dark)
        defaults.set(ThemePreference.system.rawValue, forKey: ThemeStore.storageKey)
        #expect(ThemeStore(defaults: defaults).theme == .light)
    }

    @Test func historyIsNewestFirstAndPersists() async throws {
        let database = AppDatabase.inMemory()
        let store = HistoryStore(database: database)
        try await store.load()
        let request = NormalizedRequest(messages: [], model: "m", stream: false)
        let first = try await store.addEntry(
            HistoryEntry(providerId: "p", providerName: "P", modelId: "m", request: request, rawRequest: [:]))
        let second = try await store.addEntry(
            HistoryEntry(providerId: "p", providerName: "P", modelId: "m", request: request, rawRequest: [:]))
        #expect(store.entries.map(\.id) == [second.id, first.id])
        try await store.deleteEntry(first.id)
        #expect(try await database.all(HistoryEntry.self).map(\.id) == [second.id])
        try await store.clearAll()
        #expect(store.entries.isEmpty)
    }

    @Test func environmentsSortSelectAndNormalize() async throws {
        let database = AppDatabase.inMemory()
        let store = EnvironmentStore(database: database)
        try await store.load()
        await #expect(throws: AppError("ENVIRONMENT_NAME_REQUIRED")) { try await store.addEnvironment(name: "  ") }
        let prod = try await store.addEnvironment(name: "Prod")
        let dev = try await store.addEnvironment(name: " dev ")
        #expect(store.environments.map(\.name) == ["dev", "Prod"])
        #expect(store.selectedEnvironmentId == prod.id)

        try await store.updateEnvironment(
            dev.id, name: "Dev",
            variables: [EnvironmentVariable(key: " host ", value: "x"), EnvironmentVariable(key: "", value: "y")])
        #expect(store.selectedEnvironment?.name == "Prod")
        #expect(store.environments.first?.variables.map(\.key) == ["host"])

        try await store.deleteEnvironment(prod.id)
        #expect(store.selectedEnvironmentId == dev.id)

        let reloaded = EnvironmentStore(database: database)
        try await reloaded.load()
        #expect(reloaded.selectedEnvironmentId == dev.id)
        #expect(reloaded.environments.count == 1)
    }
}
