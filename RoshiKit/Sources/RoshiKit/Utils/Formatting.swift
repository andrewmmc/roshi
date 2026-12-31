import Foundation

public func historyListPreview(_ entry: HistoryEntry) -> String {
    let lastUser = entry.request.messages.reversed().first {
        $0.role == .user && !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    let preview = lastUser?.content ?? ""
    if preview.isEmpty { return L10n.string("history.noMessage") }
    return String(preview.prefix(80))
}

/// Keyboard commands for the request tab strip, matching the web tab list.
public enum RequestTabListKey: Sendable {
    case left, right, home, end
}

/// Next tab index for arrow, Home, and End navigation. Arrow keys wrap.
public func nextRequestTabIndex(current: Int, count: Int, key: RequestTabListKey) -> Int? {
    guard count > 0, current >= 0, current < count else { return nil }
    switch key {
    case .home: return 0
    case .end: return count - 1
    case .right: return (current + 1) % count
    case .left: return (current - 1 + count) % count
    }
}

/// Tab label from the first user message, matching the web tab bar.
public func requestTabLabel(_ messages: [NormalizedMessage]) -> String {
    let text = messages.first { $0.role == .user }?.content.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if text.isEmpty { return L10n.string("navigation.cmdNewRequest") }
    if text.count > 22 {
        let clipped = String(text.prefix(22))
        let trimmed = clipped.replacingOccurrences(of: #"\s+$"#, with: "", options: .regularExpression)
        return trimmed + "…"
    }
    return text
}

public func savedRequestPreview(_ saved: SavedRequest) -> String {
    if let content = saved.request.messages.first(where: { $0.role == .user })?.content, !content.isEmpty {
        return content
    }
    if !saved.request.systemPrompt.isEmpty { return saved.request.systemPrompt }
    return L10n.string("collections.noPromptText")
}

public func providerConfigurationSummary(_ provider: ProviderConfig) -> String {
    let builtin = builtinProviders.first { $0.name == provider.name }
    let modelCount = provider.models.count
    let modelsLabel =
        modelCount == 0
        ? L10n.string("providers.noModelsAdded")
        : L10n.string(
            modelCount == 1 ? "providers.modelCountSingular" : "providers.modelCountPlural",
            ["count": String(modelCount)])
    var parts = [
        modelsLabel,
        provider.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? L10n.string("providers.noApiKey") : L10n.string("providers.apiKeyConfigured"),
    ]
    if provider.customHeaders?.isEmpty == false {
        parts.append(L10n.string("providers.customHeadersConfigured"))
    }
    if let builtin,
        provider.endpoints.chat != builtin.endpoints.chat || provider.endpoints.responses != builtin.endpoints.responses
    {
        parts.append(L10n.string("providers.customEndpointConfigured"))
    }
    if let builtin, provider.baseUrl != builtin.baseUrl {
        parts.append(L10n.string("providers.customBaseUrlConfigured"))
    }
    return parts.joined(separator: " · ")
}

/// Models listed in the market. Added-only uses the provider's saved models, including ones dropped from the catalog.
public func marketModels(
    provider: ProviderConfig, catalog: [ProviderModel], addedOnly: Bool, query: String
) -> [ProviderModel] {
    let source = addedOnly || !provider.isBuiltIn ? provider.models : catalog
    return filterModelsBySearch(source, query: query)
}

public func classifiedTransportError(_ error: Error) -> (message: String, detail: String)? {
    let nsError = error as NSError
    let message = error.localizedDescription
    if nsError.domain == NSURLErrorDomain, nsError.code == URLError.timedOut.rawValue {
        return (L10n.string("request.timedOut"), L10n.string("request.timeoutDetail"))
    }
    let networkCodes: Set<Int> = [
        URLError.notConnectedToInternet.rawValue, URLError.networkConnectionLost.rawValue,
        URLError.cannotFindHost.rawValue, URLError.cannotConnectToHost.rawValue, URLError.dnsLookupFailed.rawValue,
        URLError.secureConnectionFailed.rawValue,
    ]
    let lowered = message.lowercased()
    let likelyNetwork =
        (nsError.domain == NSURLErrorDomain && networkCodes.contains(nsError.code))
        || ["network connection was lost", "could not connect", "hostname could not be found", "not connected"]
            .contains { lowered.contains($0) }
    if likelyNetwork {
        return (
            L10n.string("request.networkError"),
            [message, L10n.string("request.networkErrorDetail")].joined(separator: " ")
        )
    }
    return nil
}

public func formatCount(_ n: Int) -> String {
    if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000) }
    if n >= 1_000 { return String(format: "%.1fk", Double(n) / 1_000) }
    return String(n)
}

public func formatRelativeTime(_ date: Date, now: Date = Date()) -> String {
    let diff = max(0, now.timeIntervalSince(date))
    let sec = Int(diff)
    if sec < 60 { return L10n.string("common.relativeSeconds", ["count": String(sec)]) }
    let min = sec / 60
    if min < 60 { return L10n.string("common.relativeMinutes", ["count": String(min)]) }
    let hour = min / 60
    if hour < 24 { return L10n.string("common.relativeHours", ["count": String(hour)]) }
    return L10n.string("common.relativeDays", ["count": String(hour / 24)])
}

public func matchesModelSearch(_ model: ProviderModel, query: String) -> Bool {
    let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if normalized.isEmpty { return true }
    return model.id.lowercased().contains(normalized) || model.displayName.lowercased().contains(normalized)
        || model.name.lowercased().contains(normalized)
}

public func filterModelsBySearch(_ models: [ProviderModel], query: String) -> [ProviderModel] {
    let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if normalized.isEmpty { return models }
    return models.filter { matchesModelSearch($0, query: normalized) }
}

/// Stable copy sorted A–Z by display name (case-insensitive).
public func sortProvidersByName(_ providers: [ProviderConfig]) -> [ProviderConfig] {
    providers.sorted {
        $0.name.compare($1.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedAscending
    }
}

public func hasConfiguredApiKey(_ providers: [ProviderConfig]) -> Bool {
    providers.contains { !$0.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

public func hasPickedModel(_ providers: [ProviderConfig]) -> Bool {
    providers.contains { !$0.models.isEmpty }
}

public func isFirstRunSetupIncomplete(_ providers: [ProviderConfig]) -> Bool {
    !hasConfiguredApiKey(providers) || !hasPickedModel(providers)
}

public func selectedProviderNeedsApiKey(_ provider: ProviderConfig?) -> Bool {
    guard let provider else { return false }
    return provider.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
}

public func selectedProviderNeedsModel(_ provider: ProviderConfig?) -> Bool {
    guard let provider else { return false }
    return provider.models.isEmpty
}

public func formatHistoryPrompt(_ entry: HistoryEntry) -> String {
    var lines: [String] = []
    if let system = entry.request.systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !system.isEmpty {
        lines.append("[system]\n\(system)")
    }
    for message in entry.request.messages {
        lines.append("[\(message.role.rawValue)]\n\(message.content)")
    }
    return lines.joined(separator: "\n\n")
}

private func shellEscapeSingleQuote(_ value: String) -> String {
    value.replacingOccurrences(of: "'", with: "'\\''")
}

/// Builds a cURL command for the raw request inspector. Credentials in the URL
/// and headers are redacted before the command is shown or copied.
public func rawRequestCurlCommand(url: String?, headers: OrderedHeaders?, body: JSONValue?) -> String? {
    buildCurlCommand(url: redactUrlQueryParams(url), headers: redactHeaders(headers), body: body)
}

public func buildCurlCommand(url: String?, headers: OrderedHeaders?, body: JSONValue?, bodyJson: String? = nil)
    -> String?
{
    guard let url, !url.isEmpty else { return nil }
    var lines = ["curl -X POST '\(shellEscapeSingleQuote(url))'"]
    for entry in headers ?? OrderedHeaders() {
        lines.append("  -H '\(shellEscapeSingleQuote(entry.key)): \(shellEscapeSingleQuote(entry.value))'")
    }
    if let body {
        let bodyStr = bodyJson ?? body.prettyPrinted()
        lines.append("  -d '\(shellEscapeSingleQuote(bodyStr))'")
    }
    return lines.joined(separator: " \\\n")
}

private let extensionMimeMap: [String: String] = [
    ".pdf": "application/pdf",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".gif": "image/gif",
    ".webp": "image/webp",
]

public let supportedFileAccept = [
    "pdf", "png", "jpg", "jpeg", "gif", "webp",
]

public func isSupportedAttachmentFilename(_ name: String) -> Bool {
    let ext = (name as NSString).pathExtension.lowercased()
    return supportedFileAccept.contains(ext)
}

/// Matches the web composer limit for a single attached file.
public let maxAttachmentBytes = 5 * 1024 * 1024

/// Builds a URL attachment the same way the web composer does. Empty input is ignored.
public func urlMessageAttachment(_ raw: String) -> MessageAttachment? {
    let url = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !url.isEmpty else { return nil }
    let lastSegment = url.split(separator: "/", omittingEmptySubsequences: false).last.map(String.init) ?? ""
    let filename =
        lastSegment.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
    return MessageAttachment(
        filename: filename.isEmpty ? "file" : filename,
        mimeType: guessMimeType(url),
        data: url)
}

public func guessMimeType(_ filenameOrUrl: String) -> String {
    let path = filenameOrUrl.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)[0]
        .split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)[0]
    guard let dot = path.lastIndex(of: ".") else { return "application/octet-stream" }
    return extensionMimeMap[path[dot...].lowercased()] ?? "application/octet-stream"
}

public func isImageMimeType(_ mimeType: String) -> Bool {
    mimeType.hasPrefix("image/")
}

/// Estimate the USD cost of a single call given per-million-token pricing.
public func estimateCostUsd(pricing: ModelPricing?, promptTokens: Int?, completionTokens: Int?) -> Double? {
    guard let pricing else { return nil }
    if promptTokens == nil && completionTokens == nil { return nil }
    let cost =
        Double(promptTokens ?? 0) / 1_000_000 * pricing.inputPerMTokens
        + Double(completionTokens ?? 0) / 1_000_000 * pricing.outputPerMTokens
    return cost.isFinite ? cost : nil
}

/// Format a USD cost as a short string. Returns "—" when missing.
public func formatCostUsd(_ cost: Double?) -> String {
    guard let cost, cost.isFinite else { return "—" }
    if cost == 0 { return "$0" }
    let abs = Swift.abs(cost)
    if abs >= 1 { return String(format: "$%.2f", cost) }
    if abs >= 0.01 { return String(format: "$%.3f", cost) }
    if abs >= 0.0001 { return String(format: "$%.5f", cost) }
    // C pads the exponent to two digits.
    return String(format: "$%.2e", cost).replacingOccurrences(of: "e-0", with: "e-")
}
