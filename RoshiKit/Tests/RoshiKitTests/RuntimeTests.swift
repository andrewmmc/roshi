import Foundation
import Testing

@testable import RoshiKit

@Suite struct RuntimeLogicTests {
    @Test @MainActor func streamRecordsTimeToFirstToken() {
        let store = ResponseStore()
        store.startRequest(
            NormalizedRequest(messages: [NormalizedMessage(role: .user, content: "hi")], model: "gpt", stream: true))
        store.appendStream("")
        #expect(store.ttftMs == nil)
        store.appendStream("hello")
        #expect(store.ttftMs != nil)
        let first = store.ttftMs
        store.appendStream(" world")
        #expect(store.ttftMs == first)
    }

    @Test func composerRequestOmitsDisabledParams() {
        let snapshot = ComposerSnapshot.initial()
        let request = buildNormalizedRequestFromComposer(snapshot.requestFields, modelId: "gpt-4o")
        #expect(request.temperature == nil)
        #expect(request.maxTokens == nil)
        #expect(request.stream)
        var enabled = snapshot
        enabled.paramEnabled.temperature = true
        enabled.messages = [NormalizedMessage(role: .user, content: "hello")]
        let sent = buildCompatibleRequestFromComposer(
            composer: enabled.requestFields, messages: filterComposerMessages(enabled.messages), model: nil,
            provider: provider(), selectedModelId: "gpt-4o")
        #expect(sent.request.temperature == Defaults.temperature)
        #expect(sent.blockingErrors.isEmpty)
    }

    @Test func judgeParserAcceptsFencedJSON() {
        L10n.language = .en
        let content = """
            ```json
            {"scores":{"a":{"helpfulness":5,"accuracy":4,"clarity":5,"overall":5,"rationale":"best"},"b":{"helpfulness":3,"accuracy":3,"clarity":3,"overall":3,"rationale":"ok"}},"winner":"a"}
            ```
            """
        let parsed = parseJudgeContent(content, candidateIds: ["a", "b"])
        #expect(parsed.error == nil)
        #expect(parsed.winnerRunnerId == "a")
        #expect(parsed.scores["b"]?.overall == 3)
        let bad = parseJudgeContent("nope", candidateIds: ["a"])
        #expect(bad.error != nil)
    }

    @Test func codegenUsesAdapterBody() {
        let code = generateCode(
            language: .python, provider: provider(), request: request(model: "gpt-4o"), customHeaders: nil)
        #expect(code.contains("gpt-4o"))
        #expect(code.contains("API_KEY"))
        #expect(!code.contains("Bearer sk"))
        let curl = generateCode(
            language: .curl, provider: provider(), request: request(model: "gpt-4o"), customHeaders: nil)
        #expect(curl.contains("curl"))
    }

    @Test func providerStoreSeedsBuiltinsAndKeepsKeysOutOfFiles() async throws {
        let database = AppDatabase.inMemory()
        let secrets = InMemorySecretStore()
        let store = await ProviderStore(database: database, secrets: secrets)
        try await store.load()
        let names = await store.providers.map(\.name)
        #expect(names == ["OpenAI", "Anthropic", "Google Gemini", "OpenRouter"])
        try await store.updateProvider(await store.providers[0].id) { $0.apiKey = "secret-key" }
        let stored = try await database.all(ProviderConfig.self)
        #expect(stored.allSatisfy { $0.apiKey.isEmpty })
        #expect(secrets.secret(for: await store.providers[0].id) == "secret-key")
        #expect(await store.providers[0].apiKey == "secret-key")
    }
}
