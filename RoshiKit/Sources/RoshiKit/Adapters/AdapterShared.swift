import Foundation

public func joinBaseUrlAndEndpoint(_ baseUrl: String, _ endpoint: String) -> String {
    (baseUrl.hasSuffix("/") ? String(baseUrl.dropLast()) : baseUrl) + endpoint
}

/// Percent-encodes like JS `encodeURIComponent`.
public func encodeURIComponent(_ value: String) -> String {
    var allowed = CharacterSet.alphanumerics
    allowed.insert(charactersIn: "-_.!~*'()")
    return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
}

public func appendApiKeyQueryParam(_ url: String, apiKey: String, paramName: String = "key") -> String {
    guard !apiKey.isEmpty else { return url }
    let separator = url.contains("?") ? "&" : "?"
    return "\(url)\(separator)\(paramName)=\(encodeURIComponent(apiKey))"
}

public func buildJsonRequestHeaders(
    _ provider: ProviderConfig, customHeaders: OrderedHeaders?, defaultApiKeyHeader: String,
    baseHeaders: OrderedHeaders = OrderedHeaders()
) -> OrderedHeaders {
    var headers: OrderedHeaders = ["Content-Type": "application/json"]
    for entry in baseHeaders { headers[entry.key] = entry.value }
    switch provider.auth.type {
    case .bearer:
        headers["Authorization"] = "Bearer \(provider.apiKey)"
    case .apiKeyHeader:
        let name = provider.auth.headerName.flatMap { $0.isEmpty ? nil : $0 } ?? defaultApiKeyHeader
        headers[name] = provider.apiKey
    case .queryParam, .none:
        break
    }
    return mergeHeaderRecords(headers, customHeaders)
}

/// Normalize a provider error value (string or `{ message | type }` object)
/// into a human-readable message.
public func extractErrorMessage(_ error: JSONValue?, fallback: String = "Provider returned an error") -> String {
    guard let error else { return fallback }
    switch error {
    case .string(let value) where !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty:
        return value
    case .object:
        if let message = error["message"]?.stringValue,
            !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            return message
        }
        if let type = error["type"]?.stringValue, !type.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return type
        }
        return error.serialized()
    case .array:
        return error.serialized()
    default:
        return fallback
    }
}

/// Detect the common OpenAI/Gemini-style top-level `{ "error": ... }` payload
/// that some providers emit as an SSE `data:` line after a 200 OK.
public func parseTopLevelStreamError(_ data: String) -> String? {
    guard let parsed = try? JSONValue.parse(data), case .object = parsed,
        let error = parsed["error"], !error.isNull
    else { return nil }
    return extractErrorMessage(error)
}

public func extractDataUriBase64(_ dataUri: String) -> (mediaType: String, data: String)? {
    guard dataUri.hasPrefix("data:"), let marker = dataUri.range(of: ";base64,") else { return nil }
    let mediaType = String(dataUri[dataUri.index(dataUri.startIndex, offsetBy: 5)..<marker.lowerBound])
    let data = String(dataUri[marker.upperBound...])
    guard !mediaType.isEmpty, !mediaType.contains(";"), !data.isEmpty else { return nil }
    return (mediaType, data)
}

public func mapOpenAIUsage(_ usage: JSONValue?) -> TokenUsage? {
    guard let usage, case .object = usage else { return nil }
    return TokenUsage(
        promptTokens: usage["prompt_tokens"]?.intValue ?? 0,
        completionTokens: usage["completion_tokens"]?.intValue ?? 0,
        totalTokens: usage["total_tokens"]?.intValue ?? 0)
}

public func mapAnthropicUsage(_ usage: JSONValue?) -> TokenUsage? {
    guard let usage, case .object = usage else { return nil }
    // Anthropic splits usage across stream events: `message_start` carries
    // `input_tokens` (with `output_tokens: 0`), while `message_delta` carries
    // only the final `output_tokens`. Tolerate either field being absent so the
    // stream loop can merge the two into a correct total.
    let prompt = usage["input_tokens"]?.intValue ?? 0
    let completion = usage["output_tokens"]?.intValue ?? 0
    return TokenUsage(promptTokens: prompt, completionTokens: completion, totalTokens: prompt + completion)
}

/// Merge usage across streamed chunks. Prefer the latest non-zero value for each
/// field, and keep the largest reported total (which may exceed prompt+completion
/// when a provider counts reasoning/thinking tokens).
public func mergeUsage(_ prev: TokenUsage?, _ next: TokenUsage?) -> TokenUsage? {
    guard let next else { return prev }
    guard let prev else { return next }
    let prompt = next.promptTokens != 0 ? next.promptTokens : prev.promptTokens
    let completion = next.completionTokens != 0 ? next.completionTokens : prev.completionTokens
    let total = max(next.totalTokens, prev.totalTokens, prompt + completion)
    return TokenUsage(promptTokens: prompt, completionTokens: completion, totalTokens: total)
}

public func mapGeminiUsage(_ usage: JSONValue?) -> TokenUsage? {
    guard let usage, case .object = usage else { return nil }
    let prompt = usage["promptTokenCount"]?.intValue ?? 0
    let completion = (usage["candidatesTokenCount"]?.intValue ?? 0) + (usage["thoughtsTokenCount"]?.intValue ?? 0)
    return TokenUsage(
        promptTokens: prompt, completionTokens: completion,
        totalTokens: usage["totalTokenCount"]?.intValue ?? prompt + completion)
}
