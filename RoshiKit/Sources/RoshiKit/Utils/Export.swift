import Foundation

public let exportVersion = 1

public enum ExportType: String, Sendable {
    case providers, history
    case historyEntry = "history-entry"
    case evalRun = "eval-run"
    case rawRequest = "raw-request"
    case rawResponse = "raw-response"
    case headers
    case codeSnippet = "code-snippet"
}

public struct ExportFile: Sendable, Hashable {
    public var filename: String
    public var contents: String
    public var mimeType: String
    public var fileExtension: String

    public init(
        filename: String, contents: String, mimeType: String = "application/json", fileExtension: String = "json"
    ) {
        self.filename = filename
        self.contents = contents
        self.mimeType = mimeType
        self.fileExtension = fileExtension
    }
}

public func exportDateTag(_ date: Date = Date()) -> String {
    String(RoshiJSON.formatDate(date).prefix(10))
}

func slugify(_ value: String?) -> String {
    guard let value, !value.isEmpty else { return "" }
    let lowered = value.lowercased()
    var slug = ""
    var pendingDash = false
    for scalar in lowered.unicodeScalars {
        if CharacterSet.alphanumerics.contains(scalar), scalar.isASCII {
            if pendingDash, !slug.isEmpty { slug.append("-") }
            slug.unicodeScalars.append(scalar)
            pendingDash = false
        } else {
            pendingDash = true
        }
    }
    return String(slug.prefix(40))
}

public func exportEnvelope(type: ExportType, data: JSONValue, exportedAt: Date = Date()) -> JSONValue {
    [
        "app": "roshi",
        "version": .int(exportVersion),
        "exportedAt": .string(RoshiJSON.formatDate(exportedAt)),
        "type": .string(type.rawValue),
        "data": data,
    ]
}

public func prettyJSON(_ value: JSONValue) -> String {
    value.prettyPrinted() + "\n"
}

func redactHistoryEntryForExport(_ entry: HistoryEntry) -> HistoryEntry {
    var next = entry
    if let headers = entry.customHeaders { next.customHeaders = redactHeaderEntries(headers) }
    next.requestUrl = redactUrlQueryParams(entry.requestUrl)
    next.requestHeaders = redactHeaders(entry.requestHeaders)
    return next
}

public func providersExportFile(
    _ providers: [ProviderConfig], redactKeys: Bool = true, now: Date = Date()
) throws -> ExportFile {
    let ordered = sortProvidersByName(providers)
    let data: [JSONValue] = try ordered.map { provider in
        var json = try RoshiJSON.toJSONValue(provider)
        if redactKeys, case .object(var object) = json {
            object["apiKey"] = .string(provider.apiKey.isEmpty ? "" : redactedValue)
            json = .object(object)
        }
        return json
    }
    let envelope = exportEnvelope(type: .providers, data: .array(data), exportedAt: now)
    let scrubbed = redactKeys ? redactExportData(envelope, providers: providers) : envelope
    return ExportFile(filename: "roshi-providers-\(exportDateTag(now)).json", contents: prettyJSON(scrubbed))
}

public func historyExportFile(_ entries: [HistoryEntry], providers: [ProviderConfig], now: Date = Date()) throws
    -> ExportFile
{
    let data = try entries.map { try RoshiJSON.toJSONValue(redactHistoryEntryForExport($0)) }
    let envelope = redactExportData(
        exportEnvelope(type: .history, data: .array(data), exportedAt: now), providers: providers)
    return ExportFile(filename: "roshi-history-\(exportDateTag(now)).json", contents: prettyJSON(envelope))
}

public func historyEntryExportFile(_ entry: HistoryEntry, providers: [ProviderConfig]) throws -> ExportFile {
    let data = try RoshiJSON.toJSONValue(redactHistoryEntryForExport(entry))
    let envelope = redactExportData(
        exportEnvelope(type: .historyEntry, data: data, exportedAt: entry.createdAt), providers: providers)
    return ExportFile(
        filename: "roshi-entry-\(exportDateTag(entry.createdAt)).json", contents: prettyJSON(envelope))
}

public struct CurrentRequestExport: Sendable, Hashable {
    public var sentRequest: NormalizedRequest?
    public var response: NormalizedResponse?
    public var rawRequest: JSONValue?
    public var rawResponse: JSONValue?
    public var requestUrl: String?
    public var requestHeaders: OrderedHeaders?
    public var responseHeaders: OrderedHeaders?
    public var error: String?
    public var durationMs: Double?
    public var statusCode: Int?

    public init(
        sentRequest: NormalizedRequest? = nil, response: NormalizedResponse? = nil, rawRequest: JSONValue? = nil,
        rawResponse: JSONValue? = nil, requestUrl: String? = nil, requestHeaders: OrderedHeaders? = nil,
        responseHeaders: OrderedHeaders? = nil, error: String? = nil, durationMs: Double? = nil, statusCode: Int? = nil
    ) {
        self.sentRequest = sentRequest
        self.response = response
        self.rawRequest = rawRequest
        self.rawResponse = rawResponse
        self.requestUrl = requestUrl
        self.requestHeaders = requestHeaders
        self.responseHeaders = responseHeaders
        self.error = error
        self.durationMs = durationMs
        self.statusCode = statusCode
    }
}

public func currentRequestExportFile(
    _ data: CurrentRequestExport, providers: [ProviderConfig], now: Date = Date()
) throws -> ExportFile {
    var payload: JSONObject = [:]
    payload["sentRequest"] = try data.sentRequest.map { try RoshiJSON.toJSONValue($0) } ?? .null
    payload["response"] = try data.response.map { try RoshiJSON.toJSONValue($0) } ?? .null
    payload["rawRequest"] = data.rawRequest ?? .null
    payload["rawResponse"] = data.rawResponse ?? .null
    payload["requestUrl"] = data.requestUrl.map { .string(redactUrlQueryParams($0) ?? $0) } ?? .null
    payload["requestHeaders"] = redactHeaders(data.requestHeaders)?.asJSON ?? .null
    payload["responseHeaders"] = data.responseHeaders?.asJSON ?? .null
    payload["error"] = data.error.map(JSONValue.string) ?? .null
    payload["durationMs"] = data.durationMs.map(JSONValue.number) ?? .null
    payload["statusCode"] = data.statusCode.map { .int($0) } ?? .null
    let envelope = redactExportData(
        exportEnvelope(type: .historyEntry, data: .object(payload), exportedAt: now), providers: providers)
    return ExportFile(filename: "roshi-entry-\(exportDateTag(now)).json", contents: prettyJSON(envelope))
}

public struct HeadersExport: Sendable, Hashable {
    public var requestUrl: String?
    public var requestHeaders: OrderedHeaders?
    public var responseHeaders: OrderedHeaders?

    public init(requestUrl: String?, requestHeaders: OrderedHeaders?, responseHeaders: OrderedHeaders?) {
        self.requestUrl = requestUrl
        self.requestHeaders = requestHeaders
        self.responseHeaders = responseHeaders
    }
}

public func headersExportFile(_ data: HeadersExport, providers: [ProviderConfig], now: Date = Date()) -> ExportFile {
    var payload: JSONObject = [:]
    payload["requestUrl"] = data.requestUrl.map { .string(redactUrlQueryParams($0) ?? $0) } ?? .null
    payload["requestHeaders"] = redactHeaders(data.requestHeaders)?.asJSON ?? .null
    payload["responseHeaders"] = data.responseHeaders?.asJSON ?? .null
    let envelope = redactExportData(
        exportEnvelope(type: .headers, data: .object(payload), exportedAt: now), providers: providers)
    return ExportFile(filename: "roshi-headers-\(exportDateTag(now)).json", contents: prettyJSON(envelope))
}

public func rawJSONExportFile(
    _ raw: JSONValue?, type: ExportType, providers: [ProviderConfig], now: Date = Date()
) -> ExportFile {
    let envelope = redactExportData(
        exportEnvelope(type: type, data: raw ?? .null, exportedAt: now), providers: providers)
    let name = type == .rawRequest ? "roshi-raw-request" : "roshi-raw-response"
    return ExportFile(filename: "\(name)-\(exportDateTag(now)).json", contents: prettyJSON(envelope))
}

public func codeSnippetExportFile(code: String, label: String, now: Date = Date()) -> ExportFile {
    let normalized = label.lowercased()
    let ext = normalized.contains("python") ? "py" : normalized.contains("node") ? "ts" : "txt"
    let slug = slugify(label)
    return ExportFile(
        filename: "roshi-code-\(slug.isEmpty ? "snippet" : slug)-\(exportDateTag(now)).\(ext)",
        contents: code, mimeType: "text/plain", fileExtension: ext)
}

/// Saved eval runs use the same redaction as the web client, including secret environment values.
public func redactedEvalRunRecord(
    _ record: EvalRunRecord, providers: [ProviderConfig], secrets: [String] = []
) throws -> EvalRunRecord {
    try RoshiJSON.fromJSONValue(
        EvalRunRecord.self,
        redactExportData(RoshiJSON.toJSONValue(record), providers: providers, additionalSecrets: secrets))
}

public func evalRunJSONExportFile(_ record: EvalRunRecord, providers: [ProviderConfig]) throws -> ExportFile {
    let data = try RoshiJSON.toJSONValue(record)
    let envelope = redactExportData(
        exportEnvelope(type: .evalRun, data: data, exportedAt: record.createdAt), providers: providers)
    let slug = slugify(record.name)
    let suffix = slug.isEmpty ? "" : "-\(slug)"
    return ExportFile(
        filename: "roshi-eval-\(exportDateTag(record.createdAt))\(suffix).json", contents: prettyJSON(envelope))
}

/// Match JavaScript `String(number)`: whole values have no trailing `.0`.
func csvNumber(_ value: Double) -> String {
    if value.isFinite, value.rounded() == value, let whole = Int(exactly: value) { return String(whole) }
    return String(value)
}

func csvCell(_ value: String) -> String {
    var text = value
    if text.isEmpty { return "" }
    let trimmed = text.drop(while: { $0.isWhitespace })
    if let first = trimmed.first, "=+-@\t\r".contains(first) { text = "'\(text)" }
    if text.contains(where: { "\",\n\r".contains($0) }) {
        return "\"\(text.replacingOccurrences(of: "\"", with: "\"\""))\""
    }
    return text
}

public func buildEvalRunCsv(_ record: EvalRunRecord, providers: [ProviderConfig]) throws -> String {
    let redacted = try RoshiJSON.fromJSONValue(
        EvalRunRecord.self, redactExportData(RoshiJSON.toJSONValue(record), providers: providers))
    let header = [
        "runner_id", "provider", "model", "status", "duration_ms", "ttft_ms", "tokens_per_sec", "prompt_tokens",
        "completion_tokens", "total_tokens", "cost_usd", "response_chars", "finish_reason", "status_code", "rating",
        "thumbs", "judge_helpfulness", "judge_accuracy", "judge_clarity", "judge_overall", "judge_winner", "warning",
        "error",
    ]
    func num(_ value: Double?) -> String { value.map(csvNumber) ?? "" }
    func int(_ value: Int?) -> String { value.map(String.init) ?? "" }
    let rows = redacted.results.map { result -> [String] in
        let runner = redacted.runners.first { $0.id == result.runnerId }
        let score = redacted.judgeResult?.scores[result.runnerId]
        let isWinner = redacted.judgeResult?.winnerRunnerId == result.runnerId
        return [
            result.runnerId,
            runner?.providerName ?? "",
            runner?.modelId ?? "",
            result.status.rawValue,
            num(result.metrics.durationMs),
            num(result.metrics.ttftMs),
            result.metrics.tokensPerSec.map { String(format: "%.2f", $0) } ?? "",
            int(result.metrics.promptTokens),
            int(result.metrics.completionTokens),
            int(result.metrics.totalTokens),
            result.metrics.costUsd.map { String(format: "%.6f", $0) } ?? "",
            int(result.metrics.responseChars),
            result.metrics.finishReason ?? "",
            int(result.metrics.statusCode),
            int(result.rating),
            result.thumbs?.rawValue ?? "",
            score.map { csvNumber($0.helpfulness) } ?? "",
            score.map { csvNumber($0.accuracy) } ?? "",
            score.map { csvNumber($0.clarity) } ?? "",
            score.map { csvNumber($0.overall) } ?? "",
            isWinner ? "true" : "",
            result.warning ?? "",
            result.error ?? "",
        ]
    }
    return ([header] + rows).map { $0.map(csvCell).joined(separator: ",") }.joined(separator: "\n")
}

public func evalRunCSVExportFile(_ record: EvalRunRecord, providers: [ProviderConfig]) throws -> ExportFile {
    let slug = slugify(record.name)
    let suffix = slug.isEmpty ? "" : "-\(slug)"
    return ExportFile(
        filename: "roshi-eval-\(exportDateTag(record.createdAt))\(suffix).csv",
        contents: try buildEvalRunCsv(record, providers: providers), mimeType: "text/csv", fileExtension: "csv")
}
