import Foundation
import Testing

@testable import RoshiKit

@MainActor @Suite struct CollectionStoreTests {
    let provider = ProviderConfig(
        id: "p1", name: "OpenAI", type: .openAICompatible, baseUrl: "https://api.openai.com/v1",
        auth: ProviderAuth(type: .bearer), apiKey: "", endpoints: ProviderEndpoints(chat: "/chat/completions"),
        models: [ProviderModel(id: "gpt", name: "gpt", displayName: "GPT")])

    let snapshot = SavedRequestSnapshot(
        messages: [NormalizedMessage(role: .user, content: "Hi")], systemPrompt: "", temperature: 1, maxTokens: 10,
        topP: 1, frequencyPenalty: 0, presencePenalty: 0, stream: true)

    @Test func collectionsAndSavedRequestsLifecycle() async throws {
        let database = AppDatabase.inMemory()
        let store = CollectionStore(database: database)
        try await store.load()
        await #expect(throws: AppError("COLLECTION_NAME_REQUIRED")) { try await store.addCollection(name: " ") }
        let a = try await store.addCollection(name: "A")
        let b = try await store.addCollection(name: "B")
        #expect(store.collections.map(\.name) == ["A", "B"])

        await #expect(throws: AppError("PROVIDER_REQUIRED")) {
            try await store.saveRequest(collectionId: a.id, name: "x", provider: nil, modelId: nil, snapshot: snapshot)
        }
        let saved = try await store.saveRequest(
            collectionId: a.id, name: " Greeting ", provider: provider, modelId: nil, snapshot: snapshot)
        #expect(saved.name == "Greeting")
        #expect(saved.modelId == "gpt")
        var updatedSnapshot = snapshot
        updatedSnapshot.messages = [NormalizedMessage(role: .user, content: "Updated")]
        let updated = try await store.updateSavedRequest(
            saved.id, name: "Updated greeting", provider: provider, modelId: "gpt", snapshot: updatedSnapshot)
        #expect(updated.name == "Updated greeting")
        #expect(updated.request.messages.first?.content == "Updated")
        #expect(store.savedRequests.count == 1)

        #expect(try await store.moveSavedRequest(saved.id, to: b.id))
        #expect(try await !store.moveSavedRequest(saved.id, to: b.id))
        await #expect(throws: AppError("COLLECTION_NOT_FOUND")) {
            try await store.moveSavedRequest(saved.id, to: "missing")
        }
        try await store.renameSavedRequest(saved.id, name: "Renamed")
        try await store.renameCollection(a.id, name: "Z")
        #expect(store.collections.map(\.name) == ["Z", "B"])

        let deleted = try await store.deleteCollection(b.id)
        #expect(deleted == [saved.id])
        #expect(store.savedRequests.isEmpty)
        #expect(try await database.all(SavedRequest.self).isEmpty)
    }

    @Test func loadHidesTemplates() async throws {
        let database = AppDatabase.inMemory()
        let templates = Collection(name: "Templates", sortOrder: 0, kind: .templates)
        try await database.put(templates)
        try await database.put(
            SavedRequest(
                collectionId: templates.id, name: "t", providerId: "p", providerName: "P", modelId: "m",
                request: snapshot))
        try await database.put(
            SavedRequest(
                name: "legacy", providerId: "p", providerName: "P", modelId: "m", request: snapshot,
                isTemplate: true))
        try await database.put(
            SavedRequest(name: "visible", providerId: "p", providerName: "P", modelId: "m", request: snapshot))
        let store = CollectionStore(database: database)
        try await store.load()
        #expect(store.collections.isEmpty)
        #expect(store.savedRequests.map(\.name) == ["visible"])
    }

    @Test func evalRunsLifecycle() async throws {
        let database = AppDatabase.inMemory()
        let store = EvalRunsStore(database: database)
        try await store.load()
        let shared = EvalSharedRequest(
            messages: [], systemPrompt: "", temperature: 1, maxTokens: 10, topP: 1, topK: 0, frequencyPenalty: 0,
            presencePenalty: 0, paramEnabled: nil, stream: true, customHeaders: [])
        let older = EvalRunRecord(
            createdAt: Date(timeIntervalSince1970: 1), request: shared, runners: [], results: [],
            judgeConfig: JudgeConfig(enabled: false, runner: nil, rubric: ""))
        let newer = EvalRunRecord(
            createdAt: Date(timeIntervalSince1970: 2), request: shared, runners: [], results: [],
            judgeConfig: JudgeConfig(enabled: false, runner: nil, rubric: ""))
        try await store.save(older)
        try await store.save(newer)
        #expect(store.records.map(\.id) == [newer.id, older.id])

        try await store.rename(older.id, name: "  ")
        #expect(store.records.last?.name == nil)
        let folder = try await store.addCollection(name: "Folder")
        try await store.moveRun(older.id, to: folder.id)
        await #expect(throws: AppError("EVAL_COLLECTION_NOT_FOUND")) { try await store.moveRun(older.id, to: "x") }
        try await store.deleteCollection(folder.id)
        #expect(store.records.map(\.id) == [newer.id])
        try await store.clearAll()
        #expect(try await database.all(EvalRunRecord.self).isEmpty)
    }
}
