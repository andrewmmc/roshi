import Foundation

public func adapter(for provider: ProviderConfig, model: String? = nil) -> any ProviderAdapter {
    if let model, usesOpenAIResponsesApi(provider, model: model) { return OpenAIResponsesAdapter() }
    switch resolveProviderProtocol(provider) {
    case .openAIResponses: return OpenAIResponsesAdapter()
    case .anthropicMessages: return AnthropicAdapter()
    case .geminiGenerateContent: return GeminiAdapter()
    case .openAIChatCompletions, .openAICompatibleChat: return OpenAIChatAdapter()
    }
}

func jsonNumber(_ value: Double) -> JSONValue { .number(value) }

func truthyString(_ value: JSONValue?) -> String? {
    guard let string = value?.stringValue, !string.isEmpty else { return nil }
    return string
}

public struct OpenAIChatAdapter: ProviderAdapter {
    public init() {}

    public func buildRequestBody(_ request: NormalizedRequest, provider: ProviderConfig) -> JSONValue {
        var messages: [JSONValue] = []
        if let system = request.systemPrompt, !system.isEmpty {
            messages.append(["role": "system", "content": .string(system)])
        }
        for message in request.messages {
            if message.hasAttachments {
                var content: [JSONValue] = []
                if !message.content.isEmpty { content.append(["type": "text", "text": .string(message.content)]) }
                for attachment in message.attachments ?? [] {
                    if isImageMimeType(attachment.mimeType) {
                        content.append(["type": "image_url", "image_url": ["url": .string(attachment.data)]])
                    } else {
                        content.append([
                            "type": "file",
                            "file": ["filename": .string(attachment.filename), "file_data": .string(attachment.data)],
                        ])
                    }
                }
                messages.append(["role": .string(message.role.rawValue), "content": .array(content)])
            } else {
                messages.append(["role": .string(message.role.rawValue), "content": .string(message.content)])
            }
        }

        var body: JSONObject = [
            "model": .string(request.model), "messages": .array(messages), "stream": .bool(request.stream),
        ]
        let openRouter = isOpenRouterProvider(provider)
        if !openRouter, isOpenAIReasoningModel(request.model) {
            if let effort = request.effort { body["reasoning_effort"] = .string(effort) }
            if supportsOpenAINonReasoningSampling(request.model, effort: request.effort) {
                if let temperature = request.temperature { body["temperature"] = jsonNumber(temperature) }
                if let topP = request.topP { body["top_p"] = jsonNumber(topP) }
            }
            if let maxTokens = request.maxTokens { body["max_completion_tokens"] = .int(maxTokens) }
        } else {
            if openRouter, let effort = request.effort { body["reasoning"] = ["effort": .string(effort)] }
            if let temperature = request.temperature { body["temperature"] = jsonNumber(temperature) }
            if let maxTokens = request.maxTokens { body["max_tokens"] = .int(maxTokens) }
            if let topP = request.topP { body["top_p"] = jsonNumber(topP) }
            if let penalty = request.frequencyPenalty { body["frequency_penalty"] = jsonNumber(penalty) }
            if let penalty = request.presencePenalty { body["presence_penalty"] = jsonNumber(penalty) }
        }
        if request.stream { body["stream_options"] = ["include_usage": true] }
        return .object(body)
    }

    public func buildRequestHeaders(_ provider: ProviderConfig, customHeaders: OrderedHeaders?) -> OrderedHeaders {
        buildJsonRequestHeaders(provider, customHeaders: customHeaders, defaultApiKeyHeader: "x-api-key")
    }

    public func buildRequestUrl(_ provider: ProviderConfig, request: NormalizedRequest?) -> String {
        let url = joinBaseUrlAndEndpoint(provider.baseUrl, provider.endpoints.chat)
        if provider.auth.type == .queryParam, !provider.apiKey.isEmpty {
            return appendApiKeyQueryParam(url, apiKey: provider.apiKey)
        }
        return url
    }

    public func parseResponse(_ raw: JSONValue) -> NormalizedResponse {
        let choice = raw["choices"]?[0]
        let content = truthyString(choice?["message"]?["content"]) ?? truthyString(choice?["message"]?["refusal"]) ?? ""
        return NormalizedResponse(
            id: truthyString(raw["id"]) ?? "", model: truthyString(raw["model"]) ?? "", content: content,
            finishReason: truthyString(choice?["finish_reason"]), usage: mapOpenAIUsage(raw["usage"]))
    }

    public func parseStreamChunk(_ data: String) -> NormalizedStreamChunk? {
        if data == "[DONE]" { return nil }
        guard let parsed = try? JSONValue.parse(data) else { return nil }
        let choice = parsed["choices"]?[0]
        if choice == nil, parsed["usage"] == nil || parsed["usage"]?.isNull == true { return nil }
        let content = truthyString(choice?["delta"]?["content"]) ?? truthyString(choice?["delta"]?["refusal"]) ?? ""
        return NormalizedStreamChunk(
            content: content, finishReason: truthyString(choice?["finish_reason"]),
            model: parsed["model"]?.stringValue, id: parsed["id"]?.stringValue,
            usage: parsed["usage"].flatMap { $0.isNull ? nil : mapOpenAIUsage($0) })
    }

    public func parseStreamError(_ data: String) -> String? {
        if data == "[DONE]" { return nil }
        return parseTopLevelStreamError(data)
    }
}

public struct OpenAIResponsesAdapter: ProviderAdapter {
    public init() {}

    public func buildRequestBody(_ request: NormalizedRequest, provider: ProviderConfig) -> JSONValue {
        let input = request.messages.map { message -> JSONValue in
            guard message.hasAttachments else {
                return ["role": .string(message.role.rawValue), "content": .string(message.content)]
            }
            var content: [JSONValue] = []
            if !message.content.isEmpty { content.append(["type": "input_text", "text": .string(message.content)]) }
            for attachment in message.attachments ?? [] {
                if isImageMimeType(attachment.mimeType) {
                    content.append(["type": "input_image", "image_url": .string(attachment.data)])
                } else {
                    content.append([
                        "type": "input_file", "filename": .string(attachment.filename),
                        "file_data": .string(attachment.data),
                    ])
                }
            }
            return ["role": .string(message.role.rawValue), "content": .array(content)]
        }
        var body: JSONObject = [
            "model": .string(request.model), "input": .array(input), "stream": .bool(request.stream),
        ]
        if let system = request.systemPrompt, !system.isEmpty { body["instructions"] = .string(system) }
        if let temperature = request.temperature { body["temperature"] = jsonNumber(temperature) }
        if let maxTokens = request.maxTokens { body["max_output_tokens"] = .int(maxTokens) }
        if let topP = request.topP { body["top_p"] = jsonNumber(topP) }
        if request.effort != nil || request.reasoningMode != nil {
            var reasoning = JSONObject()
            if let effort = request.effort { reasoning["effort"] = .string(effort) }
            if let mode = request.reasoningMode { reasoning["mode"] = .string(mode) }
            body["reasoning"] = .object(reasoning)
        }
        if let verbosity = request.verbosity { body["text"] = ["verbosity": .string(verbosity)] }
        return .object(body)
    }

    public func buildRequestHeaders(_ provider: ProviderConfig, customHeaders: OrderedHeaders?) -> OrderedHeaders {
        buildJsonRequestHeaders(provider, customHeaders: customHeaders, defaultApiKeyHeader: "x-api-key")
    }

    public func buildRequestUrl(_ provider: ProviderConfig, request: NormalizedRequest?) -> String {
        let url = joinBaseUrlAndEndpoint(provider.baseUrl, provider.endpoints.responses ?? "/responses")
        if provider.auth.type == .queryParam, !provider.apiKey.isEmpty {
            return appendApiKeyQueryParam(url, apiKey: provider.apiKey)
        }
        return url
    }

    public func parseResponseError(_ raw: JSONValue) -> String? {
        let status = raw["status"]?.stringValue
        if status == "failed" { return extractErrorMessage(raw["error"], fallback: "Response generation failed") }
        if status == "incomplete" {
            if let reason = truthyString(raw["incomplete_details"]?["reason"]) {
                return "Response incomplete: \(reason)"
            }
            return "Response incomplete"
        }
        return nil
    }

    public func parseResponse(_ raw: JSONValue) -> NormalizedResponse {
        NormalizedResponse(
            id: truthyString(raw["id"]) ?? "", model: truthyString(raw["model"]) ?? "",
            content: responseOutputText(raw), finishReason: truthyString(raw["status"]),
            usage: mapResponsesUsage(raw["usage"]))
    }

    public func parseStreamChunk(_ data: String) -> NormalizedStreamChunk? {
        guard let parsed = try? JSONValue.parse(data) else { return nil }
        let type = parsed["type"]?.stringValue
        if type == "response.output_text.delta" || type == "response.refusal.delta" {
            return NormalizedStreamChunk(content: parsed["delta"]?.stringValue ?? "")
        }
        if type == "response.completed", let response = parsed["response"], case .object = response {
            return NormalizedStreamChunk(
                content: "", finishReason: response["status"]?.stringValue, model: response["model"]?.stringValue,
                id: response["id"]?.stringValue, usage: mapResponsesUsage(response["usage"]))
        }
        return nil
    }

    public func parseStreamError(_ data: String) -> String? {
        guard let parsed = try? JSONValue.parse(data) else { return nil }
        let type = parsed["type"]?.stringValue
        if type == "error" {
            let error = parsed["error"]?.isNull == false && parsed["error"] != nil ? parsed["error"] : nil
            let message = error ?? parsed["message"].flatMap { $0.isTruthy ? $0 : nil }
            return extractErrorMessage(message, fallback: "Responses stream error")
        }
        if type == "response.failed" {
            return extractErrorMessage(parsed["response"]?["error"], fallback: "Response generation failed")
        }
        if type == "response.incomplete" {
            if let reason = truthyString(parsed["response"]?["incomplete_details"]?["reason"]) {
                return "Response incomplete: \(reason)"
            }
            return "Response incomplete"
        }
        return nil
    }
}

func mapResponsesUsage(_ usage: JSONValue?) -> TokenUsage? {
    guard let usage, case .object = usage else { return nil }
    let prompt = usage["input_tokens"]?.intValue ?? 0
    let completion = usage["output_tokens"]?.intValue ?? 0
    return TokenUsage(
        promptTokens: prompt, completionTokens: completion,
        totalTokens: usage["total_tokens"]?.intValue ?? prompt + completion)
}

func responseOutputText(_ raw: JSONValue) -> String {
    if let text = raw["output_text"]?.stringValue { return text }
    guard let output = raw["output"]?.arrayValue else { return "" }
    return output.flatMap { item -> [JSONValue] in
        item["content"]?.arrayValue ?? []
    }.map { block in
        if block["type"]?.stringValue == "output_text", let text = block["text"]?.stringValue { return text }
        if block["type"]?.stringValue == "refusal", let refusal = block["refusal"]?.stringValue { return refusal }
        return ""
    }.joined()
}

public struct AnthropicAdapter: ProviderAdapter {
    public init() {}

    public func buildRequestBody(_ request: NormalizedRequest, provider: ProviderConfig) -> JSONValue {
        let messages = request.messages.map { message -> JSONValue in
            guard message.hasAttachments else {
                return ["role": .string(message.role.rawValue), "content": .string(message.content)]
            }
            var content: [JSONValue] = []
            if !message.content.isEmpty { content.append(["type": "text", "text": .string(message.content)]) }
            for attachment in message.attachments ?? [] {
                let kind = isImageMimeType(attachment.mimeType) ? "image" : "document"
                if let parsed = extractDataUriBase64(attachment.data) {
                    content.append([
                        "type": .string(kind),
                        "source": [
                            "type": "base64", "media_type": .string(parsed.mediaType), "data": .string(parsed.data),
                        ],
                    ])
                } else {
                    content.append(["type": .string(kind), "source": ["type": "url", "url": .string(attachment.data)]])
                }
            }
            return ["role": .string(message.role.rawValue), "content": .array(content)]
        }
        var body: JSONObject = [
            "model": .string(request.model),
            "max_tokens": .int(request.maxTokens ?? getAnthropicDefaultMaxTokens(request.model)),
            "messages": .array(messages),
            "stream": .bool(request.stream),
        ]
        if let system = request.systemPrompt, !system.isEmpty { body["system"] = .string(system) }
        let adaptive = usesAnthropicAdaptiveThinking(request.model)
        let rejects = anthropicRejectsSamplingParams(request.model)
        if !rejects, request.thinking?.enabled != true {
            if let temperature = request.temperature, request.topP != nil {
                body["temperature"] = jsonNumber(min(temperature, 1))
            } else {
                if let temperature = request.temperature { body["temperature"] = jsonNumber(min(temperature, 1)) }
                if let topP = request.topP { body["top_p"] = jsonNumber(topP) }
            }
            if let topK = request.topK, topK > 0 { body["top_k"] = .int(topK) }
        }
        if request.thinking?.enabled == true {
            if adaptive {
                body["thinking"] = ["type": "adaptive"]
            } else {
                body["thinking"] = ["type": "enabled", "budget_tokens": .int(request.thinking!.budgetTokens)]
            }
        }
        if let effort = request.effort { body["output_config"] = ["effort": .string(effort)] }
        return .object(body)
    }

    public func buildRequestHeaders(_ provider: ProviderConfig, customHeaders: OrderedHeaders?) -> OrderedHeaders {
        buildJsonRequestHeaders(
            provider, customHeaders: customHeaders, defaultApiKeyHeader: "x-api-key",
            baseHeaders: ["anthropic-version": "2023-06-01"])
    }

    public func buildRequestUrl(_ provider: ProviderConfig, request: NormalizedRequest?) -> String {
        joinBaseUrlAndEndpoint(provider.baseUrl, provider.endpoints.chat)
    }

    public func parseResponseError(_ raw: JSONValue) -> String? {
        let reason = raw["stop_reason"]?.stringValue
        if reason == "refusal" {
            return L10n.string("response.generationStopped", ["reason": reason!])
        }
        if reason == "max_tokens", !hasAnthropicText(raw) {
            return L10n.string("response.generationStopped", ["reason": "max_tokens"])
        }
        return nil
    }

    public func parseResponse(_ raw: JSONValue) -> NormalizedResponse {
        let text = (raw["content"]?.arrayValue ?? []).filter { $0["type"]?.stringValue == "text" }
            .map { $0["text"]?.stringValue ?? "" }.joined()
        return NormalizedResponse(
            id: truthyString(raw["id"]) ?? "", model: truthyString(raw["model"]) ?? "", content: text,
            finishReason: truthyString(raw["stop_reason"]), usage: mapAnthropicUsage(raw["usage"]))
    }

    public func parseStreamChunk(_ data: String) -> NormalizedStreamChunk? {
        guard let parsed = try? JSONValue.parse(data) else { return nil }
        switch parsed["type"]?.stringValue {
        case "message_start":
            let message = parsed["message"]
            return NormalizedStreamChunk(
                content: "", model: message?["model"]?.stringValue, id: message?["id"]?.stringValue,
                usage: message?["usage"].flatMap { $0.isNull ? nil : mapAnthropicUsage($0) })
        case "content_block_delta":
            let deltaType = parsed["delta"]?["type"]?.stringValue
            if deltaType == "text_delta" {
                return NormalizedStreamChunk(content: parsed["delta"]?["text"]?.stringValue ?? "")
            }
            if deltaType == "thinking_delta" { return NormalizedStreamChunk(content: "") }
            return nil
        case "message_delta":
            return NormalizedStreamChunk(
                content: "", finishReason: truthyString(parsed["delta"]?["stop_reason"]),
                usage: parsed["usage"].flatMap { $0.isNull ? nil : mapAnthropicUsage($0) })
        default:
            return nil
        }
    }

    public func parseStreamError(_ data: String) -> String? {
        guard let parsed = try? JSONValue.parse(data), parsed["type"]?.stringValue == "error" else { return nil }
        return extractErrorMessage(parsed["error"], fallback: "Anthropic stream error")
    }
}

func hasAnthropicText(_ raw: JSONValue) -> Bool {
    (raw["content"]?.arrayValue ?? []).contains {
        $0["type"]?.stringValue == "text" && !($0["text"]?.stringValue ?? "").isEmpty
    }
}

public struct GeminiAdapter: ProviderAdapter {
    public init() {}

    public func buildRequestUrl(_ provider: ProviderConfig, request: NormalizedRequest?) -> String {
        let base = provider.baseUrl.hasSuffix("/") ? String(provider.baseUrl.dropLast()) : provider.baseUrl
        let endpoint =
            provider.endpoints.chat.hasSuffix("/")
            ? String(provider.endpoints.chat.dropLast()) : provider.endpoints.chat
        let model = request?.model ?? ""
        let action = request?.stream == true ? ":streamGenerateContent?alt=sse" : ":generateContent"
        let segment = model.isEmpty ? "" : "/\(model)"
        var url = "\(base)\(endpoint)\(segment)\(action)"
        if provider.auth.type == .queryParam, !provider.apiKey.isEmpty {
            url = appendApiKeyQueryParam(url, apiKey: provider.apiKey)
        }
        return url
    }

    public func buildRequestHeaders(_ provider: ProviderConfig, customHeaders: OrderedHeaders?) -> OrderedHeaders {
        buildJsonRequestHeaders(provider, customHeaders: customHeaders, defaultApiKeyHeader: "x-goog-api-key")
    }

    public func buildRequestBody(_ request: NormalizedRequest, provider: ProviderConfig) -> JSONValue {
        var contents: [JSONValue] = []
        for message in request.messages where message.role != .system {
            let role = message.role == .assistant ? "model" : "user"
            var parts: [JSONValue] = []
            if !message.content.isEmpty { parts.append(["text": .string(message.content)]) }
            for attachment in message.attachments ?? [] {
                if let parsed = extractDataUriBase64(attachment.data) {
                    parts.append(["inlineData": ["mimeType": .string(parsed.mediaType), "data": .string(parsed.data)]])
                } else {
                    parts.append(["text": .string("[attachment: \(attachment.filename)]")])
                }
            }
            contents.append(["role": .string(role), "parts": .array(parts)])
        }
        var body: JSONObject = ["contents": .array(contents)]
        if let system = request.systemPrompt, !system.isEmpty {
            body["systemInstruction"] = ["parts": [["text": .string(system)]]]
        }
        var config = JSONObject()
        if let temperature = request.temperature { config["temperature"] = jsonNumber(temperature) }
        if let topP = request.topP { config["topP"] = jsonNumber(topP) }
        if let topK = request.topK, topK > 0 { config["topK"] = .int(topK) }
        if let maxTokens = request.maxTokens { config["maxOutputTokens"] = .int(maxTokens) }
        if let penalty = request.frequencyPenalty { config["frequencyPenalty"] = jsonNumber(penalty) }
        if let penalty = request.presencePenalty { config["presencePenalty"] = jsonNumber(penalty) }
        if let thinking = getGeminiThinkingConfig(
            model: request.model, thinking: request.thinking, effort: request.effort)
        {
            switch thinking {
            case .level(let level): config["thinkingConfig"] = ["thinkingLevel": .string(level)]
            case .budget(let budget): config["thinkingConfig"] = ["thinkingBudget": .int(budget)]
            }
        }
        if !config.isEmpty { body["generationConfig"] = .object(config) }
        return .object(body)
    }

    public func parseResponseError(_ raw: JSONValue) -> String? {
        guard let feedback = raw["promptFeedback"], case .object = feedback else {
            return candidateFinishError(raw)
        }
        if let message = feedback["blockReasonMessage"]?.stringValue { return message }
        let promptError = feedback["blockReason"]?.stringValue.map {
            L10n.string("response.promptBlocked", ["reason": $0])
        }
        return promptError ?? candidateFinishError(raw)
    }

    public func parseResponse(_ raw: JSONValue) -> NormalizedResponse {
        let candidate = raw["candidates"]?[0]
        let content = geminiText(candidate)
        return NormalizedResponse(
            id: truthyString(raw["responseId"]) ?? "", model: truthyString(raw["modelVersion"]) ?? "",
            content: content, finishReason: truthyString(candidate?["finishReason"]),
            usage: mapGeminiUsage(raw["usageMetadata"]))
    }

    public func parseStreamChunk(_ data: String) -> NormalizedStreamChunk? {
        guard let parsed = try? JSONValue.parse(data) else { return nil }
        let candidate = parsed["candidates"]?[0]
        return NormalizedStreamChunk(
            content: geminiText(candidate), finishReason: truthyString(candidate?["finishReason"]),
            model: parsed["modelVersion"]?.stringValue, id: parsed["responseId"]?.stringValue,
            usage: parsed["usageMetadata"].flatMap { $0.isNull ? nil : mapGeminiUsage($0) })
    }

    public func parseStreamError(_ data: String) -> String? {
        if let top = parseTopLevelStreamError(data) { return top }
        guard let parsed = try? JSONValue.parse(data) else { return nil }
        return candidateFinishError(parsed)
    }
}

func geminiText(_ candidate: JSONValue?) -> String {
    (candidate?["content"]?["parts"]?.arrayValue ?? []).filter { $0["thought"]?.boolValue != true }
        .map { $0["text"]?.stringValue ?? "" }.joined()
}

func candidateFinishError(_ raw: JSONValue) -> String? {
    guard let reason = raw["candidates"]?[0]?["finishReason"]?.stringValue, !reason.isEmpty else { return nil }
    if reason == "STOP" || reason == "MAX_TOKENS" { return nil }
    return L10n.string("response.generationStopped", ["reason": reason])
}
