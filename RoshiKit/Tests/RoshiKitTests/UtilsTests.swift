import Foundation
import Testing

@testable import RoshiKit

@Suite struct LocalizationTests {
    @Test func looksUpEnglishAndTraditionalChinese() {
        #expect(L10n.string("common.close", language: .en) == "Close")
        #expect(L10n.string("common.close", language: .zhTW) == "關閉")
        #expect(L10n.string("missing.key", language: .en) == "missing.key")
    }

    @Test func substitutesPlaceholders() {
        let text = L10n.string("common.relativeSeconds", language: .en, ["count": "4"])
        #expect(text.contains("4"))
        #expect(!text.contains("{count}"))
    }

    @Test func detectsLanguageFromPreferredLocales() {
        #expect(AppLanguage.detect(preferredLanguages: ["zh-Hant-TW", "en"]) == .zhTW)
        #expect(AppLanguage.detect(preferredLanguages: ["zh-HK"]) == .zhTW)
        #expect(AppLanguage.detect(preferredLanguages: ["fr-FR", "en-US"]) == .en)
        #expect(AppLanguage.detect(preferredLanguages: ["ja-JP"]) == .en)
    }
}

@Suite struct VariableTests {
    @Test func extractsAndInterpolates() {
        #expect(extractVariableReferences("Hi {{ name }} and {{name}} {{other}}") == ["name", "other"])
        let result = interpolateVariables("Hello {{name}} {{missing}}", variables: ["name": "Ada"])
        #expect(result.value == "Hello Ada {{missing}}")
        #expect(result.missingVariables == ["missing"])
    }

    @Test func masksSecretKeys() {
        #expect(isSecretVariableKey("OPENAI_API_KEY"))
        #expect(!isSecretVariableKey("host"))
        #expect(maskSecretValue("secret") == "••••••")
        #expect(maskSecretValue("") == "")
    }
}

@Suite struct RedactTests {
    @Test func redactsSensitiveHeadersAndKeys() {
        let headers: OrderedHeaders = ["Authorization": "Bearer abc", "X-Trace": "1"]
        #expect(redactHeaders(headers)?["Authorization"] == "REDACTED")
        #expect(redactHeaders(headers)?["X-Trace"] == "1")
        #expect(redactUrlQueryParams("https://x.test/v1?key=secret&foo=1") == "https://x.test/v1?key=REDACTED&foo=1")
        #expect(redactApiKeyInString("url?key=abc%201", apiKey: "abc 1") == "url?key=REDACTED")
    }

    @Test func exportRedactionScrubsNestedSecrets() {
        let provider = ProviderConfig(
            id: "p", name: "OpenAI", type: .openAICompatible, baseUrl: "https://api.openai.com/v1",
            auth: ProviderAuth(type: .bearer), apiKey: "sk-secret", endpoints: ProviderEndpoints(chat: "/chat"))
        let payload: JSONValue = [
            "apiKey": "sk-secret",
            "url": "https://user:pass@api.example/v1?api_key=sk-secret",
            "headers": [["key": "Authorization", "value": "Bearer sk-secret"]],
        ]
        let redacted = redactExportData(payload, providers: [provider])
        #expect(redacted["apiKey"]?.stringValue == "REDACTED")
        #expect(redacted["url"]?.stringValue?.contains("sk-secret") == false)
        #expect(redacted["headers"]?[0]?["value"]?.stringValue == "REDACTED")
    }
}

@Suite struct DiffAndFilterTests {
    @Test func wordDiffAndSimilarity() {
        let segments = diffWords("hello world", "hello there")
        #expect(segments.map(\.op) == [.equal, .insert, .delete])
        #expect(segments.map(\.value) == ["hello ", "there", "world"])
        #expect(jaccardSimilarity("a b", "a b") == 1)
        #expect(jaccardSimilarity("", "") == 1)
    }

    @Test func jsonTokenizerMarksKeys() {
        let tokens = tokenizeJson(#"{ "a": "b", "n": 1 }"#)
        #expect(tokens.contains { $0.type == .key && $0.value == "\"a\"" })
        #expect(tokens.contains { $0.type == .string && $0.value == "\"b\"" })
        #expect(tokens.contains { $0.type == .number })
        let limited = tokenizeJsonWithLimit("{ \"a\": 1, \"b\": 2 }", maxTokens: 2)
        #expect(limited.truncated)
    }

    @Test func historyFilters() {
        let request = NormalizedRequest(
            messages: [NormalizedMessage(role: .user, content: "Find me")], model: "gpt", stream: false)
        let ok = HistoryEntry(
            providerId: "p", providerName: "OpenAI", modelId: "gpt", request: request, rawRequest: [:],
            createdAt: Date())
        var bad = ok
        bad.id = "bad"
        bad.error = "boom"
        bad.statusCode = 500
        let filters = HistoryFilters(searchQuery: "find", status: .success)
        #expect(filterHistoryEntries([ok, bad], filters: filters).map(\.id) == [ok.id])
        #expect(buildHistoryModelOptions([ok, bad]) == ["gpt"])
    }
}

@Suite struct ExportAndFormatTests {
    @Test func formatsCountsAndCosts() {
        #expect(formatCount(1500) == "1.5k")
        #expect(formatCostUsd(nil) == "—")
        #expect(formatCostUsd(0) == "$0")
        #expect(formatCostUsd(1.2) == "$1.20")
        #expect(formatCostUsd(0.00003) == "$3.00e-5")
        #expect(
            estimateCostUsd(
                pricing: ModelPricing(inputPerMTokens: 1, outputPerMTokens: 2), promptTokens: 1_000_000,
                completionTokens: 500_000) == 2)
    }

    @Test func manualModelsDropBlanksAndDuplicates() {
        let models = sanitizedManualModels([
            ProviderModel(id: "  llama  ", name: "", displayName: "  ", supportsStreaming: true),
            ProviderModel(id: "", name: "blank", displayName: "blank", supportsStreaming: true),
            ProviderModel(id: "llama", name: "dup", displayName: "dup", supportsStreaming: true),
            ProviderModel(id: "mistral", name: "Mistral", displayName: "Mistral", supportsStreaming: true),
        ])
        #expect(models.map(\.id) == ["llama", "mistral"])
        #expect(models[0].displayName == "llama")
        #expect(models[0].source == .manual)
        #expect(models[1].displayName == "Mistral")
    }

    @Test func customProviderSaveKeepsStoredModelMetadata() {
        let existing = ProviderModel(
            id: "local", name: "Local", displayName: "Local", maxTokens: 2048, supportsStreaming: false,
            source: .modelsDev, capabilities: nil, lastSyncedAt: 42,
            pricing: ModelPricing(inputPerMTokens: 1, outputPerMTokens: 2))
        let saved = preservedCustomModels(
            drafts: [(" local ", "Renamed"), ("new-model", ""), ("local", "Duplicate")], existing: [existing])
        #expect(saved.map(\.id) == ["local", "new-model"])
        #expect(saved[0].displayName == "Renamed")
        #expect(saved[0].maxTokens == 2048)
        #expect(saved[0].supportsStreaming == false)
        #expect(saved[0].source == .modelsDev)
        #expect(saved[0].lastSyncedAt == 42)
        #expect(saved[0].pricing?.outputPerMTokens == 2)
        #expect(saved[1].source == .manual)
        #expect(saved[1].displayName == "new-model")
    }

    @Test func curlAndMime() {
        let curl = buildCurlCommand(url: "https://x", headers: ["A": "b"], body: ["k": "v"])
        #expect(curl?.contains("curl -X POST 'https://x'") == true)
        let redactedCurl = rawRequestCurlCommand(
            url: "https://api.example.com/v1?api_key=secret",
            headers: ["Authorization": "Bearer secret", "Content-Type": "application/json"],
            body: ["model": "gpt"])
        #expect(redactedCurl?.contains("api_key=REDACTED") == true)
        #expect(redactedCurl?.contains("Bearer secret") == false)
        #expect(redactedCurl?.contains("Authorization: REDACTED") == true)
        #expect(guessMimeType("photo.PNG") == "image/png")
        #expect(isImageMimeType("image/png"))
        #expect(urlMessageAttachment("  ") == nil)
        let attached = urlMessageAttachment(" https://cdn.example.com/photo.PNG?raw=1 ")
        #expect(attached?.filename == "photo.PNG")
        #expect(attached?.mimeType == "image/png")
        #expect(attached?.data == "https://cdn.example.com/photo.PNG?raw=1")
        #expect(urlMessageAttachment("https://cdn.example.com/")?.filename == "file")
        #expect(maxAttachmentBytes == 5 * 1024 * 1024)
        #expect(isSupportedAttachmentFilename("photo.PNG"))
        #expect(isSupportedAttachmentFilename("notes.pdf"))
        #expect(!isSupportedAttachmentFilename("notes.txt"))
        #expect(!isSupportedAttachmentFilename("photo"))
        #expect(
            sortProvidersByName([
                ProviderConfig(
                    id: "2", name: "zeta", type: .anthropic, baseUrl: "", auth: ProviderAuth(type: .none), apiKey: "",
                    endpoints: ProviderEndpoints(chat: "")),
                ProviderConfig(
                    id: "1", name: "Alpha", type: .anthropic, baseUrl: "", auth: ProviderAuth(type: .none), apiKey: "",
                    endpoints: ProviderEndpoints(chat: "")),
            ]).map(\.name) == ["Alpha", "zeta"])
    }

    @Test func providerExportRedactsKeys() throws {
        let provider = ProviderConfig(
            id: "p", name: "OpenAI", type: .openAICompatible, baseUrl: "https://api.openai.com",
            auth: ProviderAuth(type: .bearer), apiKey: "sk-live", endpoints: ProviderEndpoints(chat: "/c"))
        let file = try providersExportFile([provider], now: Date(timeIntervalSince1970: 0))
        #expect(file.filename == "roshi-providers-1970-01-01.json")
        #expect(!file.contents.contains("sk-live"))
        #expect(file.contents.contains("REDACTED"))
    }

    @Test func firstRunSetupTracksApiKeyAndModels() {
        let bare = ProviderConfig(
            id: "p", name: "OpenAI", type: .openAICompatible, baseUrl: "", auth: ProviderAuth(type: .bearer),
            apiKey: "  ", endpoints: ProviderEndpoints(chat: ""))
        #expect(isFirstRunSetupIncomplete([bare]))
        var ready = bare
        ready.apiKey = "sk"
        ready.models = [ProviderModel(id: "gpt", name: "gpt", displayName: "GPT")]
        #expect(!isFirstRunSetupIncomplete([ready]))
        #expect(hasConfiguredApiKey([ready]))
        #expect(hasPickedModel([ready]))
    }

    @Test func historyPromptIncludesSystemAndRoles() {
        let entry = HistoryEntry(
            id: "h", providerId: "p", providerName: "OpenAI", modelId: "gpt",
            request: NormalizedRequest(
                messages: [NormalizedMessage(role: .user, content: "Hi")], model: "gpt", stream: false,
                systemPrompt: "Be brief"),
            rawRequest: [:], createdAt: Date(timeIntervalSince1970: 0))
        #expect(formatHistoryPrompt(entry) == "[system]\nBe brief\n\n[user]\nHi")
    }

    @Test func tokenEstimateMatchesO200kChatCounts() {
        #expect(estimateTokenCount(messages: [], systemPrompt: "") == 0)
        #expect(
            estimateTokenCount(messages: [NormalizedMessage(role: .user, content: "   ")], systemPrompt: "") == 0)
        #expect(
            estimateTokenCount(messages: [NormalizedMessage(role: .user, content: "Hello, world!")], systemPrompt: "")
                == 11)
        #expect(estimateTokenCount(messages: [NormalizedMessage(role: .user, content: "Hi")], systemPrompt: "") == 8)
        #expect(
            estimateTokenCount(
                messages: [NormalizedMessage(role: .user, content: "Hi")],
                systemPrompt: "You are a helpful assistant that speaks only in haiku.") == 24)
        #expect(
            estimateTokenCount(
                messages: [
                    NormalizedMessage(role: .user, content: "Hello"),
                    NormalizedMessage(role: .assistant, content: "Hi there! How can I help you today?"),
                    NormalizedMessage(role: .user, content: "Tell me a joke."),
                ], systemPrompt: "") == 31)
        #expect(
            estimateTokenCount(
                messages: [
                    NormalizedMessage(role: .user, content: "The quick brown fox jumps over the lazy dog.")
                ], systemPrompt: "") == 17)
        #expect(
            estimateTokenCount(messages: [NormalizedMessage(role: .user, content: "Hello world")], systemPrompt: "")
                == 9)
        #expect(
            estimateTokenCount(messages: [NormalizedMessage(role: .assistant, content: "")], systemPrompt: "") == 7)
        #expect(
            estimateTokenCount(
                messages: [NormalizedMessage(role: .user, content: "日本語のテキストです。")], systemPrompt: "") == 15)
        #expect(
            estimateTokenCount(
                messages: [NormalizedMessage(role: .user, content: "Summarize {{topic}}")], systemPrompt: "Be brief")
                == 19)
        #expect(estimateTokens(in: "Hello") == 1)
        #expect(estimateTokens(in: "The quick brown fox jumps over the lazy dog.") == 10)
    }

    @Test func modelCompatibilitySummaryReportsUnknownAndSupportedCapabilities() {
        let unknown = buildModelCompatibilitySummary(nil)
        #expect(unknown.count == 5)
        #expect(unknown.allSatisfy { $0.valueKey == "common.unknown" })

        let capabilities = resolveModelCapabilities(provider(), modelId: "gpt-4o")
        let summary = buildModelCompatibilitySummary(capabilities)
        #expect(
            summary.map(\.labelKey) == [
                "request.paramLabelStream", "request.paramLabelImages", "request.thinking", "request.paramLabelContext",
                "request.paramLabelMaxOutput",
            ])
        #expect(summary[0].valueKey == (capabilities.streaming ? "request.supported" : "request.notSupported"))
        #expect(
            summary[1].supported == capabilities.inputModalities.contains(.image))
        #expect(
            summary[2].supported
                == (capabilities.params.thinking != nil || capabilities.params.effort != nil))
        if let context = capabilities.tokenLimits?.context {
            #expect(summary[3].value == context.formatted(.number.grouping(.automatic)))
        } else {
            #expect(summary[3].value == nil)
        }
    }

    @Test func chatTranscriptUsesTheSentRequestInsteadOfLaterComposerEdits() {
        let sent = NormalizedRequest(
            messages: [
                NormalizedMessage(role: .user, content: "Original prompt"),
                NormalizedMessage(role: .assistant, content: "Earlier reply"),
                NormalizedMessage(role: .user, content: "   "),
            ],
            model: "gpt", stream: true, systemPrompt: "Be brief")
        let transcript = buildChatTranscript(
            sentRequest: sent,
            response: NormalizedResponse(
                id: "r", model: "gpt", content: "Final reply", finishReason: "stop", usage: nil),
            streamingContent: "partial", isStreaming: false, isLoading: false, rawResponse: nil)
        #expect(transcript.systemPrompt == "Be brief")
        #expect(transcript.messages.map(\.content) == ["Original prompt", "Earlier reply"])
        #expect(transcript.assistantContent == "Final reply")
        #expect(!transcript.showLoading)
        #expect(!transcript.interrupted)

        let streaming = buildChatTranscript(
            sentRequest: sent, response: nil, streamingContent: "", isStreaming: true, isLoading: true, rawResponse: nil
        )
        #expect(streaming.showLoading)
        #expect(streaming.assistantContent.isEmpty)
    }

    @Test func interruptedResponsesNeedPartialContentAndTheInterruptedFlag() {
        let raw: JSONValue = ["interrupted": true, "streamError": "closed"]
        #expect(isInterruptedResponse(rawResponse: raw, content: "partial"))
        #expect(!isInterruptedResponse(rawResponse: raw, content: ""))
        #expect(!isInterruptedResponse(rawResponse: ["interrupted": false], content: "partial"))
        let transcript = buildChatTranscript(
            sentRequest: nil,
            response: NormalizedResponse(id: "", model: "gpt", content: "partial", finishReason: nil, usage: nil),
            streamingContent: "", isStreaming: false, isLoading: false, rawResponse: raw)
        #expect(transcript.interrupted)
    }

    @Test func tabOpenChecksTheTabCapBeforeAnInFlightRequest() {
        #expect(requestTabOpenBlock(tabCount: 8, isLoading: true) == .limit)
        #expect(requestTabOpenBlock(tabCount: 7, isLoading: true) == .running)
        #expect(requestTabOpenBlock(tabCount: 7, isLoading: false) == nil)
    }

    @Test func modelMarketBadgesAndHeaderMaskingMatchTheWebClient() {
        #expect(formatContextTokens(nil) == nil)
        #expect(formatContextTokens(0) == nil)
        #expect(formatContextTokens(512) == "512")
        #expect(formatContextTokens(128_000) == "128K")
        #expect(formatContextTokens(1_000_000) == "1M")
        #expect(formatContextTokens(1_050_000) == "1.1M")
        #expect(marketModalityLabelKey(.text) == nil)
        #expect(marketModalityLabelKey(.image) == "models.modalityImage")
        #expect(
            maskComposerHeaderValue("Authorization", "Bearer sk-secret-key", apiKey: "sk-secret-key")
                == "Bearer sk-s••••••••")
        #expect(maskComposerHeaderValue("Authorization", "Bearer sk-secret-key", apiKey: nil) == "")
        #expect(maskComposerHeaderValue("x-api-key", "short", apiKey: "short") == "••••••••")
        #expect(maskComposerHeaderValue("Content-Type", "application/json", apiKey: "sk") == "application/json")
        #expect(maskSecretForDisplay("sk-secret-key") == "sk-s••••••••ey")
        #expect(maskHeaderValueForDisplay("Authorization", "Bearer sk-secret-key") == "Bearer sk-s••••••••ey")
        #expect(maskHeaderValueForDisplay("x-api-key", "short") == "••••••••")
        #expect(maskHeaderValueForDisplay("Content-Type", "application/json") == "application/json")
        #expect(
            providerErrorDetail(["error": ["message": "Incorrect API key"]]) == "Incorrect API key")
        #expect(providerErrorDetail(["error": "blocked"]) == "blocked")
        #expect(providerErrorDetail(["message": "nope"]) == "nope")
        #expect(providerErrorDetail(["ok": true]) == nil)
    }

    @Test func historyListPreviewUsesTheLatestUserMessage() {
        let entry = HistoryEntry(
            id: "h", providerId: "p", providerName: "OpenAI", modelId: "gpt",
            request: NormalizedRequest(
                messages: [
                    NormalizedMessage(role: .user, content: "First question"),
                    NormalizedMessage(role: .assistant, content: "Answer"),
                    NormalizedMessage(role: .user, content: "Second question"),
                ], model: "gpt", stream: false),
            rawRequest: [:], createdAt: Date(timeIntervalSince1970: 0))
        #expect(historyListPreview(entry) == "Second question")
        let empty = HistoryEntry(
            id: "empty", providerId: "p", providerName: "OpenAI", modelId: "gpt",
            request: NormalizedRequest(
                messages: [NormalizedMessage(role: .user, content: "  ")], model: "gpt", stream: false),
            rawRequest: [:], createdAt: Date(timeIntervalSince1970: 0))
        #expect(["No message", "沒有訊息"].contains(historyListPreview(empty)))
    }

    @Test func missingEnvironmentVariablesNoticeNamesTheVariablesAndTheFix() {
        let previous = L10n.language
        defer { L10n.language = previous }
        L10n.language = .en
        let withEnvironment = missingEnvironmentVariablesNotice(names: ["topic", "tone"], hasEnvironment: true)
        #expect(withEnvironment.message == "Missing environment variables: topic, tone")
        #expect(
            withEnvironment.detail
                == "Add these variables to the selected environment or remove the placeholders before sending.")
        let withoutEnvironment = missingEnvironmentVariablesNotice(names: ["topic"], hasEnvironment: false)
        #expect(withoutEnvironment.message == "Missing environment variables: topic")
        #expect(
            withoutEnvironment.detail
                == "Select an environment with these variables or remove the placeholders before sending.")
    }

    @Test func requestTabListWrapsArrowsAndHonorsHomeAndEnd() {
        #expect(nextRequestTabIndex(current: 2, count: 3, key: .right) == 0)
        #expect(nextRequestTabIndex(current: 0, count: 3, key: .left) == 2)
        #expect(nextRequestTabIndex(current: 1, count: 3, key: .right) == 2)
        #expect(nextRequestTabIndex(current: 1, count: 3, key: .left) == 0)
        #expect(nextRequestTabIndex(current: 2, count: 3, key: .home) == 0)
        #expect(nextRequestTabIndex(current: 0, count: 3, key: .end) == 2)
        #expect(nextRequestTabIndex(current: 0, count: 0, key: .right) == nil)
        #expect(nextRequestTabIndex(current: -1, count: 3, key: .left) == nil)
        #expect(nextRequestTabIndex(current: 3, count: 3, key: .end) == nil)
    }

    @Test func requestTabLabelUsesTheFirstUserMessage() {
        #expect(
            ["New Request", "新增請求"].contains(
                requestTabLabel([NormalizedMessage(role: .user, content: "")])))
        #expect(requestTabLabel([NormalizedMessage(role: .user, content: "Hello")]) == "Hello")
        let long = String(repeating: "a", count: 30)
        #expect(
            requestTabLabel([NormalizedMessage(role: .user, content: long)]) == String(repeating: "a", count: 22) + "…")
        let padded = String(repeating: "b", count: 20) + "   extra"
        #expect(
            requestTabLabel([NormalizedMessage(role: .user, content: padded)]) == String(repeating: "b", count: 20)
                + "…")
    }

    @Test func marketAddedOnlyListsSavedModelsMissingFromTheCatalog() {
        let saved = ProviderModel(id: "local-only", name: "local-only", displayName: "Local")
        let catalog = ProviderModel(id: "gpt", name: "gpt", displayName: "GPT")
        let provider = ProviderConfig(
            id: "openai", name: "OpenAI", type: .openAICompatible, baseUrl: "https://api.openai.com/v1",
            auth: ProviderAuth(type: .bearer), apiKey: "", endpoints: ProviderEndpoints(chat: "/chat/completions"),
            models: [saved], isBuiltIn: true)
        #expect(
            marketModels(provider: provider, catalog: [catalog], addedOnly: true, query: "").map(\.id) == ["local-only"]
        )
        #expect(marketModels(provider: provider, catalog: [catalog], addedOnly: false, query: "").map(\.id) == ["gpt"])
    }

    @Test func providerConfigurationSummaryReportsModelsAndKey() {
        let provider = ProviderConfig(
            id: "openai", name: "OpenAI", type: .openAICompatible, baseUrl: "https://api.openai.com/v1",
            auth: ProviderAuth(type: .bearer), apiKey: "sk", endpoints: ProviderEndpoints(chat: "/chat/completions"),
            models: [ProviderModel(id: "gpt", name: "gpt", displayName: "GPT")], isBuiltIn: true)
        let summary = providerConfigurationSummary(provider)
        #expect(summary.contains("1 model") || summary.contains("1 個模型"))
        #expect(summary.contains("API key configured") || summary.contains("已設定 API 金鑰"))
    }

    @Test func transportErrorsUseTheWebTimeoutAndNetworkMessages() {
        let timeout = NSError(domain: NSURLErrorDomain, code: URLError.timedOut.rawValue)
        #expect(classifiedTransportError(timeout)?.message == L10n.string("request.timedOut"))
        let offline = NSError(domain: NSURLErrorDomain, code: URLError.notConnectedToInternet.rawValue)
        #expect(classifiedTransportError(offline)?.message == L10n.string("request.networkError"))
        #expect(classifiedTransportError(AppError("request.blocked")) == nil)
    }

    @Test func environmentDraftDirtyMatchesNameAndVariables() {
        let original = Environment(
            name: "topic", variables: [EnvironmentVariable(id: "v1", key: "topic", value: "latency")])
        #expect(
            !environmentDraftIsDirty(
                original: original, name: "topic",
                variables: [EnvironmentVariable(id: "v1", key: "topic", value: "latency")]))
        #expect(environmentDraftIsDirty(original: original, name: "other", variables: original.variables))
        #expect(
            environmentDraftIsDirty(
                original: original, name: "topic",
                variables: [EnvironmentVariable(id: "v1", key: "topic", value: "latency-draft")]))
        #expect(environmentDraftIsDirty(original: original, name: "topic", variables: []))
    }
}
