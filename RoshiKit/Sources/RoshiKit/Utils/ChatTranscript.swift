import Foundation

/// The chat pane renders the request that was sent, not later composer edits.
public struct ChatTranscript: Sendable, Equatable {
    public var systemPrompt: String
    public var messages: [NormalizedMessage]
    public var assistantContent: String
    public var showLoading: Bool
    public var interrupted: Bool

    public init(
        systemPrompt: String, messages: [NormalizedMessage], assistantContent: String, showLoading: Bool,
        interrupted: Bool
    ) {
        self.systemPrompt = systemPrompt
        self.messages = messages
        self.assistantContent = assistantContent
        self.showLoading = showLoading
        self.interrupted = interrupted
    }
}

public func isInterruptedResponse(rawResponse: JSONValue?, content: String) -> Bool {
    rawResponse?["interrupted"]?.boolValue == true && !content.isEmpty
}

public func buildChatTranscript(
    sentRequest: NormalizedRequest?, response: NormalizedResponse?, streamingContent: String, isStreaming: Bool,
    isLoading: Bool, rawResponse: JSONValue?
) -> ChatTranscript {
    let completed = response?.content ?? ""
    let display = completed.isEmpty ? streamingContent : completed
    let messages = (sentRequest?.messages ?? []).filter {
        !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.hasAttachments
    }
    return ChatTranscript(
        systemPrompt: sentRequest?.systemPrompt ?? "", messages: messages, assistantContent: display,
        showLoading: isLoading && display.isEmpty,
        interrupted: isInterruptedResponse(rawResponse: rawResponse, content: display))
}

public enum RequestTabOpenBlock: Equatable, Sendable {
    case limit
    case running
}

/// Matches the web tab store: the tab cap is checked before an in-flight request.
public func requestTabOpenBlock(
    tabCount: Int, isLoading: Bool, maxTabs: Int = maxRequestTabs
) -> RequestTabOpenBlock? {
    if tabCount >= maxTabs { return .limit }
    if isLoading { return .running }
    return nil
}

public func formatContextTokens(_ tokens: Int?) -> String? {
    guard let tokens, tokens > 0 else { return nil }
    if tokens >= 1_000_000 {
        if tokens % 1_000_000 == 0 { return "\(tokens / 1_000_000)M" }
        return String(format: "%.1fM", Double(tokens) / 1_000_000)
    }
    if tokens >= 1_000 { return "\(Int((Double(tokens) / 1_000).rounded()))K" }
    return String(tokens)
}

public func marketModalityLabelKey(_ modality: ModelModality) -> String? {
    switch modality {
    case .text: nil
    case .image: "models.modalityImage"
    case .pdf: "models.modalityPdf"
    case .audio: "models.modalityAudio"
    case .video: "models.modalityVideo"
    }
}

/// Catalog rows are not on the provider until the user adds them, so resolve
/// capabilities as if that catalog model were already listed.
public func marketModelCapabilities(provider: ProviderConfig, model: ProviderModel) -> ModelCapabilities {
    var provider = provider
    if !provider.models.contains(where: { $0.id == model.id }) {
        provider.models.append(model)
    }
    return resolveModelCapabilities(provider, modelId: model.id)
}

public func maskSecretForDisplay(_ secret: String) -> String {
    if secret.isEmpty { return secret }
    if secret.count <= 8 { return "••••••••" }
    return "\(secret.prefix(4))••••••••\(secret.suffix(2))"
}

/// Mask a header value for the response inspector. Bearer tokens and credential headers keep a short prefix and suffix.
public func maskHeaderValueForDisplay(_ key: String, _ value: String) -> String {
    if value.isEmpty { return value }
    if value.hasPrefix("Bearer ") {
        let token = String(value.dropFirst(7))
        return token.isEmpty ? value : "Bearer \(maskSecretForDisplay(token))"
    }
    if isSensitiveHeaderName(key) { return maskSecretForDisplay(value) }
    return value
}

/// Provider message shown beside an HTTP error, matching the web response pane.
public func providerErrorDetail(_ rawResponse: JSONValue?) -> String? {
    guard let rawResponse else { return nil }
    if let error = rawResponse["error"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !error.isEmpty {
        return error
    }
    if let message = rawResponse["error"]?["message"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
        !message.isEmpty
    {
        return message
    }
    if let message = rawResponse["message"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
        !message.isEmpty
    {
        return message
    }
    return nil
}

/// Read-only composer display for provider auth headers. Empty when no API key is set.
public func maskComposerHeaderValue(_ key: String, _ value: String, apiKey: String?) -> String {
    let lower = key.lowercased()
    if lower == "authorization" || lower == "x-api-key", apiKey == nil || apiKey?.isEmpty == true {
        return ""
    }
    if value.hasPrefix("Bearer ") {
        let token = String(value.dropFirst(7))
        if token.isEmpty { return "Bearer " }
        return "Bearer " + (token.count > 8 ? String(token.prefix(4)) + "••••••••" : "••••••••")
    }
    if let apiKey, !apiKey.isEmpty, value == apiKey {
        return value.count > 8 ? String(value.prefix(4)) + "••••••••" : "••••••••"
    }
    return value
}
