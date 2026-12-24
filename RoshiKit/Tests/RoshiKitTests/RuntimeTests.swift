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
        #expect(code.contains("from openai import OpenAI"))
        #expect(code.contains("gpt-4o"))
        #expect(code.contains("chat.completions.create"))
        #expect(!code.contains("Bearer sk"))
        let responses = generateCode(
            language: .node, provider: provider(), request: request(model: "gpt-5", stream: true), customHeaders: nil)
        #expect(responses.contains("client.responses.create"))
        #expect(responses.contains("response.output_text.delta"))
        let anthropic = generateCode(
            language: .python, provider: provider(type: .anthropic, proto: .anthropicMessages),
            request: request(model: "claude-sonnet-4-6"), customHeaders: nil)
        #expect(anthropic.contains("import anthropic"))
        #expect(anthropic.contains("max_tokens="))
        let geminiSnippet = generateCode(
            language: .node, provider: provider(type: .googleGemini, proto: .geminiGenerateContent),
            request: request(model: "gemini-2.5-pro"), customHeaders: nil)
        #expect(geminiSnippet.contains("GoogleGenAI"))
        #expect(geminiSnippet.contains("generateContent"))
        let curl = generateCode(
            language: .curl, provider: provider(), request: request(model: "gpt-4o"), customHeaders: nil)
        #expect(curl.contains("curl"))
        var gemini = provider()
        gemini.auth = ProviderAuth(type: .queryParam)
        gemini.apiKey = "gemini-secret-key"
        gemini.baseUrl = "https://generativelanguage.googleapis.com/v1beta"
        let geminiCode = generateCode(
            language: .curl, provider: gemini, request: request(model: "gemini-2.0-flash"), customHeaders: nil)
        #expect(!geminiCode.contains("gemini-secret-key"))
        #expect(geminiCode.contains("REDACTED"))
    }

    @Test func evalRequestInterpolatesVariablesAndOmitsThinkingControls() throws {
        L10n.language = .en
        let environment = Environment(
            name: "dev", variables: [EnvironmentVariable(key: "topic", value: "latency")])
        let shared = EvalSharedRequest(
            messages: [NormalizedMessage(role: .user, content: "Summarize {{topic}}")], systemPrompt: "",
            temperature: 1, maxTokens: 10, topP: 1, topK: 0, frequencyPenalty: 0, presencePenalty: 0,
            paramEnabled: nil, stream: true, customHeaders: [], thinkingEnabled: true, thinkingBudgetTokens: 2048,
            effort: "high", reasoningMode: "standard", verbosity: "low")
        guard case .ready(let prepared) = prepareEvalSharedRequest(shared, environment: environment) else {
            Issue.record("expected interpolated eval request")
            return
        }
        #expect(prepared.messages.first?.content == "Summarize latency")
        #expect(prepared.effort == "high")
        let request = buildNormalizedRequestForRunner(prepared, modelId: "gpt-5")
        #expect(request.effort == nil)
        #expect(request.thinking == nil)
        #expect(request.reasoningMode == nil)
        #expect(request.verbosity == nil)

        let missing = prepareEvalSharedRequest(shared, environment: nil)
        #expect(missing == .missingVariables(["topic"]))
        let empty = EvalSharedRequest(
            messages: [], systemPrompt: "", temperature: 1, maxTokens: 10, topP: 1, topK: 0, frequencyPenalty: 0,
            presencePenalty: 0, paramEnabled: nil, stream: true, customHeaders: [])
        #expect(prepareEvalSharedRequest(empty, environment: nil) == .noMessages)
        let emptyWithVariable = EvalSharedRequest(
            messages: [], systemPrompt: "Be brief about {{topic}}", temperature: 1, maxTokens: 10, topP: 1, topK: 0,
            frequencyPenalty: 0, presencePenalty: 0, paramEnabled: nil, stream: true, customHeaders: [])
        #expect(prepareEvalSharedRequest(emptyWithVariable, environment: nil) == .noMessages)

        let legacy = """
            {"messages":[],"systemPrompt":"","temperature":1,"maxTokens":10,"topP":1,"topK":0,\
            "frequencyPenalty":0,"presencePenalty":0,"stream":true,"customHeaders":[]}
            """
        let decoded = try JSONDecoder().decode(EvalSharedRequest.self, from: Data(legacy.utf8))
        #expect(decoded.effort == nil)
        #expect(decoded.thinkingEnabled == nil)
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
        try await store.updateProvider(await store.providers[0].id) {
            $0.name = "Renamed"
            $0.type = .anthropic
            $0.baseUrl = "https://example.test/v1"
        }
        #expect(await store.providers[0].name == "OpenAI")
        #expect(await store.providers[0].type == .openAICompatible)
        #expect(await store.providers[0].baseUrl == "https://example.test/v1")
    }

    @Test func tabRestoreKeepsAValidSelectionAndClearsAMissingOne() async throws {
        let database = AppDatabase.inMemory()
        let store = await ProviderStore(database: database, secrets: InMemorySecretStore())
        try await store.load()
        let providerId = await store.providers[0].id
        try await store.addModel(
            providerId: providerId, model: ProviderModel(id: "gpt-a", name: "gpt-a", displayName: "GPT A"))
        try await store.addModel(
            providerId: providerId, model: ProviderModel(id: "gpt-b", name: "gpt-b", displayName: "GPT B"))
        try await store.selectProvider(providerId)
        try await store.selectModel("gpt-b")

        try await store.applyRequestSelection(providerId: providerId, modelId: "gpt-b")
        #expect(await store.selectedProviderId == providerId)
        #expect(await store.selectedModelId == "gpt-b")

        try await store.applyRequestSelection(providerId: providerId, modelId: nil)
        #expect(await store.selectedProviderId == providerId)
        #expect(await store.selectedModelId == nil)

        try await store.selectModel("gpt-a")
        try await store.applyRequestSelection(providerId: providerId, modelId: "missing-model")
        #expect(await store.selectedProviderId == providerId)
        #expect(await store.selectedModelId == nil)

        try await store.applyRequestSelection(providerId: "deleted-provider", modelId: "gpt-a")
        #expect(await store.selectedProviderId == nil)
        #expect(await store.selectedModelId == nil)

        try await store.selectProvider(providerId)
        try await store.selectModel("gpt-b")
        try await store.removeModel(providerId: providerId, modelId: "gpt-b")
        #expect(await store.selectedModelId == "gpt-a")
        try await store.removeModel(providerId: providerId, modelId: "gpt-a")
        #expect(await store.selectedModelId == nil)
    }

    @Test func environmentRestoreClearsADeletedEnvironment() async throws {
        let database = AppDatabase.inMemory()
        let store = await EnvironmentStore(database: database)
        try await store.load()
        let kept = try await store.addEnvironment(name: "Kept")
        let removed = try await store.addEnvironment(name: "Removed")
        await store.selectEnvironment(kept.id)
        try await store.deleteEnvironment(removed.id)
        await store.restoreEnvironment(removed.id)
        #expect(await store.selectedEnvironmentId == nil)
        await store.restoreEnvironment(kept.id)
        #expect(await store.selectedEnvironmentId == kept.id)
        await store.restoreEnvironment(nil)
        #expect(await store.selectedEnvironmentId == nil)
    }

    @Test @MainActor func requestTabsRestoreResponsesAndLegacySessions() async throws {
        let response = ResponseStore()
        response.response = NormalizedResponse(
            id: "r1", model: "gpt", content: "hello", finishReason: "stop", usage: nil)
        response.sentRequest = NormalizedRequest(
            messages: [NormalizedMessage(role: .user, content: "hi")], model: "gpt", stream: false)
        response.statusCode = 200
        let snapshot = response.snapshot()
        let restored = ResponseStore()
        restored.apply(snapshot)
        #expect(restored.response?.content == "hello")
        #expect(restored.sentRequest?.messages.first?.content == "hi")
        #expect(restored.statusCode == 200)
        #expect(restored.isLoading == false)

        let database = AppDatabase.inMemory()
        let tabs = TabStore(database: database)
        try await tabs.load(selection: RequestSelection())
        tabs.updateActive(
            composer: .initial(), selection: RequestSelection(), label: "gpt", response: snapshot)
        #expect(tabs.addTab(composer: .initial(), selection: RequestSelection()) != nil)
        try await tabs.persist()

        let reloaded = TabStore(database: database)
        try await reloaded.load(selection: RequestSelection())
        #expect(reloaded.tabs.allSatisfy { $0.response == .empty })
        #expect(reloaded.tabs.contains { $0.label == "gpt" })

        let premature = TabStore(database: database)
        try await premature.persist()
        let afterPrematurePersist = TabStore(database: database)
        try await afterPrematurePersist.load(selection: RequestSelection())
        #expect(afterPrematurePersist.tabs.contains { $0.label == "gpt" })

        let blank = TabStore(database: AppDatabase.inMemory())
        blank.seedBlankIfEmpty(selection: RequestSelection())
        #expect(blank.tabs.count == 1)
        #expect(blank.activeTab != nil)
        blank.seedBlankIfEmpty(selection: RequestSelection())
        #expect(blank.tabs.count == 1)

        let legacy = """
            {"id":"tab-1","label":"Draft","composer":\(String(decoding: try JSONEncoder().encode(ComposerSnapshot.initial()), as: UTF8.self)),"selection":{}}
            """
        let decoded = try JSONDecoder().decode(RequestTab.self, from: Data(legacy.utf8))
        #expect(decoded.response == .empty)
        #expect(decoded.label == "Draft")

        var linked = ComposerSnapshot.initial()
        linked.activeSavedRequestId = "saved-1"
        linked.activeCollectionId = "folder-1"
        tabs.updateActive(composer: linked, selection: RequestSelection(), label: "gpt", response: snapshot)
        tabs.clearSavedRequestContext(deletedRequestIds: ["saved-1"], deletedCollectionId: nil)
        #expect(tabs.activeTab?.composer.activeSavedRequestId == nil)
        #expect(tabs.activeTab?.composer.activeCollectionId == nil)
    }

    @Test @MainActor func resetParametersRestoresSamplingAndModelDefaults() {
        let store = ComposerStore()
        store.snapshot.messages = [NormalizedMessage(role: .user, content: "keep")]
        store.snapshot.systemPrompt = "system"
        store.snapshot.temperature = 0.2
        store.snapshot.paramEnabled.temperature = true
        store.snapshot.stream = false
        store.snapshot.thinkingEnabled = true
        store.snapshot.effort = "low"
        store.snapshot.customHeaders = [HeaderEntry(key: "X-Test", value: "1")]

        store.resetParameters(capabilities: nil, resetReasoning: false)
        #expect(store.snapshot.temperature == Defaults.temperature)
        #expect(store.snapshot.paramEnabled.temperature == false)
        #expect(store.snapshot.stream)
        #expect(store.snapshot.thinkingEnabled)
        #expect(store.snapshot.effort == "low")
        #expect(store.snapshot.messages.first?.content == "keep")
        #expect(store.snapshot.systemPrompt == "system")
        #expect(store.snapshot.customHeaders.first?.key == "X-Test")

        let openai = ProviderConfig(
            id: "openai", name: "OpenAI", type: .openAICompatible, protocol: .openAIChatCompletions,
            baseUrl: "https://api.openai.com/v1", auth: ProviderAuth(type: .bearer), apiKey: "",
            endpoints: ProviderEndpoints(chat: "/chat/completions", responses: "/responses"))
        let capabilities = resolveModelCapabilities(openai, modelId: "gpt-5")
        store.resetParameters(capabilities: capabilities, resetReasoning: true)
        #expect(store.snapshot.thinkingEnabled == Defaults.thinkingEnabled)
        #expect(store.snapshot.effort == (capabilities.params.effort?.defaultLevel ?? Defaults.effort))
        #expect(
            store.snapshot.thinkingBudgetTokens
                == (capabilities.params.thinking?.budget?.min ?? Defaults.thinkingBudgetTokens))
    }

    @Test @MainActor func composerContinuesTurnsAndAlternatesNewMessages() {
        let store = ComposerStore()
        store.snapshot.messages = [NormalizedMessage(role: .user, content: "hello")]
        store.addAlternatingMessage()
        #expect(store.messages.map(\.role) == [.user, .assistant])
        store.addAlternatingMessage()
        #expect(store.messages.map(\.role) == [.user, .assistant, .user])
        let generation = store.snapshot.scrollGeneration
        store.appendAssistantTurn("reply")
        #expect(store.messages.suffix(2).map(\.role) == [.assistant, .user])
        #expect(store.messages[store.messages.count - 2].content == "reply")
        #expect(store.messages.last?.content == "")
        #expect(store.snapshot.scrollGeneration == generation + 1)
    }

    @Test func historyRestoreRecreatesAMissingModelAndWarns() {
        L10n.language = .en
        let request = NormalizedRequest(messages: [], model: "gone-model", stream: false)
        let entry = HistoryEntry(
            providerId: "openai", providerName: "OpenAI", modelId: "gone-model", request: request, rawRequest: [:])
        var configured = provider()
        configured.id = "openai"
        configured.name = "OpenAI"
        configured.models = [ProviderModel(id: "gpt-4o", name: "gpt-4o", displayName: "GPT-4o")]
        let missingModel = resolveHistorySelection(entry, providers: [configured])
        #expect(missingModel.modelMissing)
        #expect(missingModel.restoredModel?.id == "gone-model")
        #expect(missingModel.restoredModel?.source == .manual)
        #expect(historyRestoreWarning(missingModel)?.key == "history.restoreModelMissing")

        let present = HistoryEntry(
            providerId: "openai", providerName: "OpenAI", modelId: "gpt-4o", request: request, rawRequest: [:])
        let kept = resolveHistorySelection(present, providers: [configured])
        #expect(kept.modelId == "gpt-4o")
        #expect(kept.restoredModel == nil)
        #expect(historyRestoreWarning(kept) == nil)

        let missingProvider = resolveHistorySelection(entry, providers: [])
        #expect(missingProvider.providerMissing)
        #expect(missingProvider.providerId == nil)
        #expect(historyRestoreWarning(missingProvider)?.key == "history.restoreProviderMissing")
    }

    @Test func sendDropsAMessageThatInterpolatesToBlank() {
        let environment = Environment(
            name: "dev",
            variables: [
                EnvironmentVariable(key: "blank", value: "  "),
                EnvironmentVariable(key: "customer", value: "Acme"),
            ])
        let blank = prepareComposerSend(
            messages: [NormalizedMessage(role: .user, content: "{{blank}}")], systemPrompt: "",
            customHeaders: [HeaderEntry(key: "X-Customer", value: "{{customer}}")], environment: environment)
        #expect(blank.messages.isEmpty)
        #expect(blank.customHeaders.first?.value == "Acme")
        #expect(blank.missingVariables.isEmpty)

        let kept = prepareComposerSend(
            messages: [
                NormalizedMessage(role: .user, content: "{{blank}}"),
                NormalizedMessage(role: .user, content: "Hello {{customer}}"),
            ], systemPrompt: "Use {{customer}}", customHeaders: [], environment: environment)
        #expect(kept.messages.map(\.content) == ["Hello Acme"])
        #expect(kept.systemPrompt == "Use Acme")
    }

    @Test func historyStoresTheCombinedProviderError() {
        #expect(
            historyErrorText(summary: "Provider returned HTTP 401", detail: "invalid key")
                == "Provider returned HTTP 401: invalid key")
        #expect(historyErrorText(summary: "Provider returned HTTP 500", detail: nil) == "Provider returned HTTP 500")
        #expect(historyErrorText(summary: "Provider returned HTTP 500", detail: "") == "Provider returned HTTP 500")
        #expect(historyErrorText(summary: nil, detail: "offline") == "offline")
    }

    @Test func savedEvalRunsRedactSecretEnvironmentValues() throws {
        let environment = Environment(
            name: "dev",
            variables: [
                EnvironmentVariable(key: "OPENAI_API_KEY", value: "sk-eval-secret"),
                EnvironmentVariable(key: "topic", value: "latency"),
                EnvironmentVariable(key: "token", value: ""),
            ])
        #expect(executionRedactionSecrets(environment) == ["sk-eval-secret"])
        var configured = provider()
        configured.apiKey = "sk-provider"
        let record = EvalRunRecord(
            request: EvalSharedRequest(
                messages: [NormalizedMessage(role: .user, content: "Use sk-eval-secret for latency")],
                systemPrompt: "key sk-provider", temperature: 1, maxTokens: 16, topP: 1, topK: 0,
                frequencyPenalty: 0, presencePenalty: 0, paramEnabled: nil, stream: false,
                customHeaders: [HistoryHeaderEntry(key: "Authorization", value: "Bearer sk-provider")]),
            runners: [], results: [EvalRunResult(runnerId: "r", content: "echo sk-eval-secret")],
            judgeConfig: JudgeConfig(enabled: false, runner: nil, rubric: ""))
        let redacted = try redactedEvalRunRecord(
            record, providers: [configured], secrets: executionRedactionSecrets(environment))
        #expect(redacted.request.messages.first?.content.contains("sk-eval-secret") == false)
        #expect(redacted.request.messages.first?.content.contains("latency") == true)
        #expect(redacted.request.systemPrompt.contains("sk-provider") == false)
        #expect(redacted.request.customHeaders.first?.value == "REDACTED")
        #expect(redacted.results.first?.content.contains("sk-eval-secret") == false)
    }

    @Test func evalTTFTRoundsToWholeMilliseconds() {
        #expect(roundedEvalTTFT(0.1504) == 150)
        #expect(roundedEvalTTFT(0.1506) == 151)
        #expect(roundedEvalTTFT(-0.2) == 0)
    }

    @Test func evalCSVWritesWholeNumbersWithoutTrailingZeros() throws {
        let record = EvalRunRecord(
            request: EvalSharedRequest(
                messages: [NormalizedMessage(role: .user, content: "Hi")], systemPrompt: "", temperature: 1,
                maxTokens: 16, topP: 1, topK: 0, frequencyPenalty: 0, presencePenalty: 0, paramEnabled: nil,
                stream: false, customHeaders: []),
            runners: [
                EvalRunner(id: "r", providerId: "p", providerName: "OpenAI", modelId: "gpt", label: "OpenAI / gpt")
            ],
            results: [
                EvalRunResult(
                    runnerId: "r", status: .success, content: "Hello",
                    metrics: EvalMetrics(
                        durationMs: 1500, ttftMs: 120, tokensPerSec: 12.345, promptTokens: 4, completionTokens: 8,
                        totalTokens: 12, costUsd: 0.001234, responseChars: 5, statusCode: 200))
            ],
            judgeConfig: JudgeConfig(enabled: true, runner: nil, rubric: ""),
            judgeResult: JudgeResult(
                scores: [
                    "r": JudgeCriterionScore(helpfulness: 4, accuracy: 5, clarity: 3, overall: 4, rationale: "ok")
                ], winnerRunnerId: "r", rawContent: "", error: nil))
        let csv = try buildEvalRunCsv(record, providers: [])
        let row = csv.split(separator: "\n").dropFirst().first.map(String.init) ?? ""
        #expect(row.contains(",1500,120,12.35,"))
        #expect(!row.contains("1500.0"))
        #expect(!row.contains("120.0"))
        #expect(row.contains(",4,5,3,4,true,"))
        #expect(!row.contains("4.0"))
    }

    @Test @MainActor func catalogKeepsLoadedModelsWhenTheSessionIsReplaced() {
        let store = ModelCatalogStore(api: ModelsAPI())
        let model = ProviderModel(id: "gpt", name: "gpt", displayName: "GPT")
        store.adopt(
            models: ["OpenAI": [model]], status: .ready, error: nil, lastLoadedAt: Date(timeIntervalSince1970: 0))
        #expect(store.status == .ready)
        #expect(store.models(forProvider: "OpenAI").map(\.id) == ["gpt"])
    }
}
