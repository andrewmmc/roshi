import Foundation
import Testing

@testable import RoshiKit

func provider(
    type: ProviderType = .openAICompatible, proto: ProviderProtocol? = .openAIChatCompletions,
    base: String = "https://api.openai.com/v1", name: String = "OpenAI", auth: ProviderAuthType = .bearer
) -> ProviderConfig {
    ProviderConfig(
        id: "p", name: name, type: type, protocol: proto, baseUrl: base, auth: ProviderAuth(type: auth), apiKey: "sk",
        endpoints: ProviderEndpoints(
            chat: type == .anthropic ? "/messages" : type == .googleGemini ? "/v1beta/models" : "/chat/completions",
            responses: "/responses"))
}

func request(model: String, stream: Bool = false) -> NormalizedRequest {
    NormalizedRequest(
        messages: [NormalizedMessage(role: .user, content: "hi")], model: model, temperature: 0.5, maxTokens: 100,
        stream: stream, systemPrompt: "sys")
}

@Suite struct ModelRoutingTests {
    @Test func responsesRouting() {
        let openai = provider()
        #expect(usesOpenAIResponsesApi(openai, model: "gpt-5"))
        #expect(usesOpenAIResponsesApi(openai, model: "gpt-6.1-terra"))
        #expect(!usesOpenAIResponsesApi(openai, model: "gpt-4o"))
        #expect(usesOpenAIResponsesApi(provider(proto: .openAIResponses), model: "gpt-4o"))
        #expect(
            !usesOpenAIResponsesApi(
                provider(proto: .openAICompatibleChat, base: "https://example.com/v1", name: "Custom"), model: "gpt-5"))
        #expect(normalizeModelIdForCapabilities("openai/gpt-5.1:free") == "gpt-5.1")
        #expect(normalizeModelIdForCapabilities("~anthropic/claude-opus-5.5") == "claude-opus-5-5")
        #expect(usesAnthropicAdaptiveThinking("claude-opus-4-6"))
        #expect(!usesAnthropicAdaptiveThinking("claude-opus-4-5"))
        #expect(anthropicRejectsSamplingParams("claude-opus-4-7"))
        #expect(getAnthropicDefaultMaxTokens("claude-sonnet-4-6") == anthropicAdaptiveDefaultMaxTokens)
        #expect(usesGeminiThinkingLevel("gemini-3-flash-preview"))
        #expect(!usesGeminiThinkingLevel("gemini-2.5-pro"))
    }

    @Test func capabilityResolution() {
        let openai = provider()
        let gpt = resolveModelCapabilities(openai, modelId: "gpt-5")
        #expect(gpt.params.verbosity != nil)
        #expect(gpt.params.maxTokens?.wireName == .maxCompletionTokens)
        let pro = resolveModelCapabilities(openai, modelId: "gpt-5.5-pro")
        #expect(!pro.streaming)
        let compatible = provider(proto: .openAICompatibleChat, base: "https://api.example.com/v1", name: "Custom")
        let stripped = resolveModelCapabilities(compatible, modelId: "gpt-5")
        #expect(stripped.params.verbosity == nil)
        #expect(stripped.params.reasoningMode == nil)
        let claude = resolveModelCapabilities(
            provider(type: .anthropic, proto: .anthropicMessages, name: "Anthropic"), modelId: "claude-opus-4-7")
        #expect(claude.params.temperature?.isSupported == false)
    }

    @Test func filtersUnsupportedParams() {
        L10n.language = .en
        let caps = resolveModelCapabilities(provider(), modelId: "gpt-5")
        let filtered = filterRequestByCapabilities(request(model: "gpt-5"), capabilities: caps)
        #expect(filtered.request.temperature == nil)
        #expect(filtered.omittedParams.contains { $0.param == .temperature })
        #expect(!filtered.warnings.isEmpty)

        var streaming = request(model: "gpt-5.5-pro", stream: true)
        let blocked = filterRequestByCapabilities(
            streaming, capabilities: resolveModelCapabilities(provider(), modelId: "gpt-5.5-pro"))
        #expect(!blocked.request.stream)
        streaming.thinking = ThinkingConfig(enabled: true, budgetTokens: 10)
        let anthropic = resolveModelCapabilities(
            provider(type: .anthropic, proto: .anthropicMessages, name: "Anthropic"), modelId: "claude-3-5-sonnet")
        let budget = filterRequestByCapabilities(streaming, capabilities: anthropic)
        #expect(!budget.blockingErrors.isEmpty)
    }
}

@Suite struct AdapterBodyTests {
    @Test func openAIChatBody() {
        let body = OpenAIChatAdapter().buildRequestBody(request(model: "gpt-4o", stream: true), provider: provider())
        #expect(body["messages"]?[0]?["role"]?.stringValue == "system")
        #expect(body["max_tokens"]?.intValue == 100)
        #expect(body["stream_options"]?["include_usage"]?.boolValue == true)
        let reasoning = OpenAIChatAdapter().buildRequestBody(request(model: "gpt-5"), provider: provider())
        #expect(reasoning["max_completion_tokens"]?.intValue == 100)
        #expect(reasoning["temperature"] == nil)
        let url = OpenAIChatAdapter().buildRequestUrl(
            provider(auth: .queryParam), request: nil)
        #expect(url.contains("key=sk"))
    }

    @Test func responsesBodyAndParse() {
        let body = OpenAIResponsesAdapter().buildRequestBody(
            NormalizedRequest(
                messages: [NormalizedMessage(role: .user, content: "hi")], model: "gpt-5", stream: false, effort: "low",
                verbosity: "high"),
            provider: provider())
        #expect(body["reasoning"]?["effort"]?.stringValue == "low")
        #expect(body["text"]?["verbosity"]?.stringValue == "high")
        let raw: JSONValue = [
            "id": "r1", "model": "gpt-5", "status": "completed", "output_text": "hello",
            "usage": ["input_tokens": 2, "output_tokens": 3, "total_tokens": 5],
        ]
        let parsed = OpenAIResponsesAdapter().parseResponse(raw)
        #expect(parsed.content == "hello")
        #expect(parsed.usage?.totalTokens == 5)
        let delta = OpenAIResponsesAdapter().parseStreamChunk(#"{"type":"response.output_text.delta","delta":"ab"}"#)
        #expect(delta?.content == "ab")
        #expect(
            OpenAIResponsesAdapter().parseResponseError([
                "status": "incomplete", "incomplete_details": ["reason": "max_output_tokens"],
            ]) == "Response incomplete: max_output_tokens")
    }

    @Test func anthropicBodyAndThinking() {
        let anthropic = provider(
            type: .anthropic, proto: .anthropicMessages, base: "https://api.anthropic.com/v1", name: "Anthropic",
            auth: .apiKeyHeader)
        var req = request(model: "claude-sonnet-4-5")
        req.topP = 0.9
        req.thinking = ThinkingConfig(enabled: true, budgetTokens: 2048)
        let body = AnthropicAdapter().buildRequestBody(req, provider: anthropic)
        #expect(body["thinking"]?["type"]?.stringValue == "enabled")
        #expect(body["temperature"] == nil)
        #expect(body["system"]?.stringValue == "sys")
        let adaptive = AnthropicAdapter().buildRequestBody(request(model: "claude-opus-4-7"), provider: anthropic)
        #expect(adaptive["temperature"] == nil)
        #expect(adaptive["max_tokens"]?.intValue == 100)
        let headers = AnthropicAdapter().buildRequestHeaders(anthropic, customHeaders: nil)
        #expect(headers["anthropic-version"] == "2023-06-01")
        let parsed = AnthropicAdapter().parseResponse([
            "id": "m", "model": "claude", "content": [["type": "text", "text": "ok"]], "stop_reason": "end_turn",
            "usage": ["input_tokens": 1, "output_tokens": 2],
        ])
        #expect(parsed.content == "ok")
        #expect(parsed.usage?.totalTokens == 3)
        #expect(
            AnthropicAdapter().parseStreamChunk(
                #"{"type":"content_block_delta","delta":{"type":"text_delta","text":"x"}}"#)?.content == "x")
    }

    @Test func geminiBodyAndStreamUrl() {
        let gemini = provider(
            type: .googleGemini, proto: .geminiGenerateContent, base: "https://generativelanguage.googleapis.com",
            name: "Google Gemini", auth: .apiKeyHeader)
        var req = request(model: "gemini-2.5-pro", stream: true)
        req.thinking = ThinkingConfig(enabled: true, budgetTokens: 128)
        let body = GeminiAdapter().buildRequestBody(req, provider: gemini)
        #expect(body["contents"]?[0]?["role"]?.stringValue == "user")
        #expect(body["generationConfig"]?["thinkingConfig"]?["thinkingBudget"]?.intValue == 128)
        let url = GeminiAdapter().buildRequestUrl(gemini, request: req)
        #expect(url.hasSuffix("/gemini-2.5-pro:streamGenerateContent?alt=sse"))
        let parsed = GeminiAdapter().parseResponse([
            "responseId": "g", "modelVersion": "gemini-2.5-pro",
            "candidates": [
                ["content": ["parts": [["text": "no", "thought": true], ["text": "yes"]]], "finishReason": "STOP"]
            ],
            "usageMetadata": [
                "promptTokenCount": 1, "candidatesTokenCount": 2, "thoughtsTokenCount": 3, "totalTokenCount": 6,
            ],
        ])
        #expect(parsed.content == "yes")
        #expect(parsed.usage?.completionTokens == 5)
        L10n.language = .en
        #expect(
            GeminiAdapter().parseStreamError(#"{"candidates":[{"finishReason":"SAFETY"}]}"#)?.contains("SAFETY") == true
        )
    }

    @Test func adapterSelection() {
        #expect(adapter(for: provider(), model: "gpt-5") is OpenAIResponsesAdapter)
        #expect(adapter(for: provider(), model: "gpt-4o") is OpenAIChatAdapter)
        #expect(adapter(for: provider(type: .anthropic, proto: nil, name: "Anthropic")) is AnthropicAdapter)
        #expect(adapter(for: provider(type: .googleGemini, proto: nil, name: "Google Gemini")) is GeminiAdapter)
    }
}
