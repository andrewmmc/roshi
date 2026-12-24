import Foundation

public let redactedValue = "REDACTED"

/// Header names whose values are always credentials and must never be persisted
/// or exported in the clear. Compared case-insensitively.
public let sensitiveHeaderNames: Set<String> = [
    "authorization",
    "x-api-key",
    "x-goog-api-key",
    "api-key",
]

private let sensitiveHeaderNamePattern = try! NSRegularExpression(
    pattern:
        #"(?:^|[-_])(?:api[-_]?key|secret|token|password|passwd|auth|authorization|credential|private)(?:$|[-_])"#,
    options: [.caseInsensitive])

public func isSensitiveHeaderName(_ name: String) -> Bool {
    let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if sensitiveHeaderNames.contains(normalized) { return true }
    let range = NSRange(location: 0, length: (normalized as NSString).length)
    return sensitiveHeaderNamePattern.firstMatch(in: normalized, range: range) != nil
}

/// Redact credential header values. Sensitive header names are replaced
/// wholesale; when the caller knows the API key, any header value that embeds it
/// (e.g. a custom auth header) is scrubbed too.
public func redactHeaders(_ headers: OrderedHeaders?, apiKey: String? = nil) -> OrderedHeaders? {
    guard let headers else { return nil }
    var redacted = OrderedHeaders()
    for entry in headers {
        if isSensitiveHeaderName(entry.key) {
            redacted[entry.key] = redactedValue
        } else if let apiKey, !apiKey.isEmpty, entry.value.contains(apiKey) {
            redacted[entry.key] = redactApiKeyInString(entry.value, apiKey: apiKey)
        } else {
            redacted[entry.key] = entry.value
        }
    }
    return redacted
}

public func redactHeaderEntries(_ headers: [HistoryHeaderEntry], apiKey: String? = nil) -> [HistoryHeaderEntry] {
    headers.map { header in
        let value: String
        if isSensitiveHeaderName(header.key) {
            value = redactedValue
        } else if let apiKey, !apiKey.isEmpty, header.value.contains(apiKey) {
            value = redactApiKeyInString(header.value, apiKey: apiKey) ?? header.value
        } else {
            value = header.value
        }
        return HistoryHeaderEntry(key: header.key, value: value)
    }
}

/// Replace occurrences of the API key (raw and URL-encoded) in a string with the
/// redaction placeholder. Used for URLs that carry the key as a query parameter.
public func redactApiKeyInString(_ value: String?, apiKey: String?) -> String? {
    guard let value, !value.isEmpty, let apiKey, !apiKey.isEmpty else { return value }
    return value.replacingOccurrences(of: apiKey, with: redactedValue)
        .replacingOccurrences(of: encodeURIComponent(apiKey), with: redactedValue)
}

/// Query-parameter names that carry credentials (e.g. Gemini's `?key=`).
public let sensitiveQueryParams: Set<String> = ["key", "api_key", "apikey", "access_token", "token"]

/// Redact credential values embedded as query parameters in a URL. Used when the
/// exact API key is not available (e.g. exports).
public func redactUrlQueryParams(_ url: String?) -> String? {
    guard let url, !url.isEmpty else { return url }
    guard let queryIndex = url.firstIndex(of: "?") else { return url }
    let base = url[..<queryIndex]
    let query = url[url.index(after: queryIndex)...]
    let redacted = query.split(separator: "&", omittingEmptySubsequences: false).map { pair -> String in
        guard let eq = pair.firstIndex(of: "=") else { return String(pair) }
        let name = pair[..<eq]
        return sensitiveQueryParams.contains(name.lowercased()) ? "\(name)=\(redactedValue)" : String(pair)
    }
    return "\(base)?\(redacted.joined(separator: "&"))"
}

/// Sanitize a JSON tree before export or persistence; never alter live credentials.
public func redactExportData(
    _ data: JSONValue, providers: [ProviderConfig], additionalSecrets: [String] = []
) -> JSONValue {
    var names = Set<String>()
    var secrets = Set(additionalSecrets.filter { !$0.isEmpty })
    for provider in providers {
        if !provider.apiKey.isEmpty { secrets.insert(provider.apiKey) }
        if let headerName = provider.auth.headerName { names.insert(headerName.lowercased()) }
    }
    func sensitive(_ name: String) -> Bool {
        let lower = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return names.contains(lower) || isSensitiveHeaderName(name) || lower == "apikey"
    }
    for provider in providers {
        for entry in provider.customHeaders ?? OrderedHeaders() where sensitive(entry.key) && !entry.value.isEmpty {
            secrets.insert(entry.value)
        }
    }
    // Replace longer values first so overlapping keys cannot leave suffixes.
    let orderedSecrets = secrets.sorted { $0.count > $1.count }

    func scrubString(_ value: String) -> String {
        var value = value
        for secret in orderedSecrets {
            value = redactApiKeyInString(value, apiKey: secret) ?? value
        }
        return value
    }

    let userinfo = try! NSRegularExpression(pattern: #"^(https?://)[^/@]+@"#, options: [.caseInsensitive])
    let queryParam = try! NSRegularExpression(pattern: #"([?&])([^=&#]+)=([^&#]*)"#)
    let urlLike = try! NSRegularExpression(pattern: #"^(https?://|/)"#, options: [.caseInsensitive])

    func scrubUrl(_ value: String) -> String {
        let ns = value as NSString
        let full = NSRange(location: 0, length: ns.length)
        var result = userinfo.stringByReplacingMatches(in: value, range: full, withTemplate: "$1\(redactedValue)@")
        let resultNS = result as NSString
        var output = ""
        var cursor = 0
        for match in queryParam.matches(in: result, range: NSRange(location: 0, length: resultNS.length)) {
            output += resultNS.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let separator = resultNS.substring(with: match.range(at: 1))
            let name = resultNS.substring(with: match.range(at: 2))
            let decoded = name.removingPercentEncoding?.lowercased()
            if let decoded, sensitive(decoded) || sensitiveQueryParams.contains(decoded) {
                output += "\(separator)\(name)=\(redactedValue)"
            } else {
                output += resultNS.substring(with: match.range)
            }
            cursor = match.range.location + match.range.length
        }
        output += resultNS.substring(from: cursor)
        result = output
        return result
    }

    func visit(_ value: JSONValue) -> JSONValue {
        switch value {
        case .string(let string):
            let scrubbed = scrubString(string)
            let range = NSRange(location: 0, length: (scrubbed as NSString).length)
            return .string(urlLike.firstMatch(in: scrubbed, range: range) != nil ? scrubUrl(scrubbed) : scrubbed)
        case .array(let items):
            return .array(items.map(visit))
        case .object(let object):
            let isSecretEntry = object["key"]?.stringValue.map(sensitive) ?? false
            var next = JSONObject()
            for entry in object.entries {
                if case .string(let string) = entry.value, !string.isEmpty,
                    sensitive(entry.key) || (entry.key == "value" && isSecretEntry)
                {
                    next[entry.key] = .string(redactedValue)
                } else {
                    next[entry.key] = visit(entry.value)
                }
            }
            return .object(next)
        default:
            return value
        }
    }

    return visit(data)
}
