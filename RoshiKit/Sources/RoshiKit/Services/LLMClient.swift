import Foundation

public let maxCapturedStreamChunks = 200
public let maxCapturedStreamBytes = 1_000_000

public struct SendRequestOptions: Sendable {
    public var provider: ProviderConfig
    public var request: NormalizedRequest
    public var customHeaders: OrderedHeaders?
    public var timeout: TimeInterval
    public var streamIdleTimeout: TimeInterval

    public init(
        provider: ProviderConfig, request: NormalizedRequest, customHeaders: OrderedHeaders? = nil,
        timeout: TimeInterval = Defaults.requestTimeout, streamIdleTimeout: TimeInterval = Defaults.streamIdleTimeout
    ) {
        self.provider = provider
        self.request = request
        self.customHeaders = customHeaders
        self.timeout = timeout
        self.streamIdleTimeout = streamIdleTimeout
    }
}

public struct SendRequestResult: Sendable {
    public var response: NormalizedResponse
    public var rawRequest: JSONValue
    public var rawResponse: JSONValue
    public var requestUrl: String
    public var requestHeaders: OrderedHeaders
    public var responseHeaders: OrderedHeaders
    public var durationMs: Int
    public var statusCode: Int
    public var warning: String?
}

public struct RequestError: Error, LocalizedError, Sendable {
    public var message: String
    public var status: Int
    public var rawResponse: JSONValue
    public var rawRequest: JSONValue
    public var requestHeaders: OrderedHeaders
    public var responseHeaders: OrderedHeaders
    public var requestUrl: String
    public var durationMs: Int
    public var partialResponse: NormalizedResponse?

    public var errorDescription: String? { message }

    public init(
        message: String, status: Int, rawResponse: JSONValue, rawRequest: JSONValue,
        requestHeaders: OrderedHeaders, responseHeaders: OrderedHeaders, requestUrl: String, durationMs: Int,
        partialResponse: NormalizedResponse? = nil
    ) {
        self.message = message
        self.status = status
        self.rawResponse = rawResponse
        self.rawRequest = rawRequest
        self.requestHeaders = requestHeaders
        self.responseHeaders = responseHeaders
        self.requestUrl = requestUrl
        self.durationMs = durationMs
        self.partialResponse = partialResponse
    }
}

public struct LLMClient: Sendable {
    public var session: URLSession
    public var proxy: ProxyConfig

    public init(session: URLSession? = nil, proxy: ProxyConfig = ProxyConfig()) {
        self.proxy = proxy
        if let session {
            self.session = session
        } else {
            self.session = URLSession(configuration: proxy.sessionConfiguration())
        }
    }

    public func send(
        _ options: SendRequestOptions,
        onStreamChunk: (@Sendable (NormalizedStreamChunk) -> Void)? = nil
    ) async throws -> SendRequestResult {
        let capabilities = resolveModelCapabilities(options.provider, modelId: options.request.model)
        let compatibility = filterRequestByCapabilities(options.request, capabilities: capabilities)
        if !compatibility.blockingErrors.isEmpty {
            throw AppError("request.blocked", message: compatibility.blockingErrors.joined(separator: "\n"))
        }
        let request = compatibility.request
        let adapter = adapter(for: options.provider, model: request.model)
        let urlString = adapter.buildRequestUrl(options.provider, request: request)
        guard let url = URL(string: urlString) else {
            throw AppError("request.invalidUrl", message: "Invalid request URL")
        }
        let merged = mergeHeaderRecords(options.provider.customHeaders, options.customHeaders)
        let headers = adapter.buildRequestHeaders(options.provider, customHeaders: merged)
        let body = adapter.buildRequestBody(request, provider: options.provider)
        let logUrl = logSafeRequestUrl(options.provider, urlString)

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.httpBody = Data(body.serialized().utf8)
        for entry in headers { urlRequest.setValue(entry.value, forHTTPHeaderField: entry.key) }
        urlRequest.timeoutInterval = options.timeout

        let started = Date()
        let (bytes, response) = try await session.bytes(for: urlRequest)
        guard let http = response as? HTTPURLResponse else {
            throw AppError("request.invalidResponse", message: "Invalid response")
        }
        var responseHeaders = OrderedHeaders()
        for (key, value) in http.allHeaderFields {
            responseHeaders["\(key)"] = "\(value)"
        }

        func duration() -> Int { Int((Date().timeIntervalSince(started) * 1000).rounded()) }

        if !(200...299).contains(http.statusCode) {
            let text = try await collect(bytes)
            let parsed = parseJSONObject(text)
            let detail = parsed.map { $0.serialized() } ?? text
            throw RequestError(
                message: "HTTP \(http.statusCode): \(detail)", status: http.statusCode,
                rawResponse: parsed ?? ["error": .string(text)], rawRequest: body, requestHeaders: headers,
                responseHeaders: responseHeaders, requestUrl: logUrl, durationMs: duration())
        }

        if request.stream {
            return try await handleStream(
                bytes, adapter: adapter, body: body, headers: headers, responseHeaders: responseHeaders,
                requestUrl: logUrl, started: started, status: http.statusCode, idleTimeout: options.streamIdleTimeout,
                onStreamChunk: onStreamChunk)
        }

        let text = try await collect(bytes)
        guard let raw = parseJSONObject(text) else {
            let message = L10n.string("request.invalidJson")
            throw RequestError(
                message: message, status: http.statusCode,
                rawResponse: ["error": .string(message), "body": .string(text)],
                rawRequest: body, requestHeaders: headers, responseHeaders: responseHeaders, requestUrl: logUrl,
                durationMs: duration())
        }
        let responseError = adapter.parseResponseError(raw)
        let parsed = adapter.parseResponse(raw)
        if let responseError, parsed.content.isEmpty {
            throw RequestError(
                message: responseError, status: http.statusCode, rawResponse: raw, rawRequest: body,
                requestHeaders: headers, responseHeaders: responseHeaders, requestUrl: logUrl, durationMs: duration())
        }
        return SendRequestResult(
            response: parsed, rawRequest: body, rawResponse: raw, requestUrl: logUrl, requestHeaders: headers,
            responseHeaders: responseHeaders, durationMs: duration(), statusCode: http.statusCode,
            warning: responseError)
    }

    private func handleStream(
        _ bytes: URLSession.AsyncBytes, adapter: any ProviderAdapter, body: JSONValue, headers: OrderedHeaders,
        responseHeaders: OrderedHeaders, requestUrl: String, started: Date, status: Int, idleTimeout: TimeInterval,
        onStreamChunk: (@Sendable (NormalizedStreamChunk) -> Void)?
    ) async throws -> SendRequestResult {
        var parser = SSEParser()
        var pending = Data()
        var fullContent = ""
        var lastId = ""
        var lastModel = ""
        var finishReason: String?
        var usage: TokenUsage?
        var chunks: [JSONValue] = []
        var capturedBytes = 0
        var truncated = false
        var terminal = false
        var failure: String?
        var lastActivity = Date()

        func consume(_ payloads: [String]) {
            for data in payloads {
                lastActivity = Date()
                if data == "[DONE]" {
                    terminal = true
                    continue
                }
                if let parsed = parseJSONObject(data) {
                    let size = data.utf8.count
                    if chunks.count < maxCapturedStreamChunks, capturedBytes + size <= maxCapturedStreamBytes {
                        chunks.append(parsed)
                        capturedBytes += size
                    } else {
                        truncated = true
                    }
                }
                if let streamError = adapter.parseStreamError(data) {
                    failure = streamError
                    return
                }
                if let chunk = adapter.parseStreamChunk(data) {
                    fullContent += chunk.content
                    if let id = chunk.id, !id.isEmpty { lastId = id }
                    if let model = chunk.model, !model.isEmpty { lastModel = model }
                    if let reason = chunk.finishReason, !reason.isEmpty {
                        finishReason = reason
                        terminal = true
                    }
                    if let next = chunk.usage { usage = mergeUsage(usage, next) }
                    onStreamChunk?(chunk)
                }
            }
        }

        do {
            for try await byte in bytes {
                if Task.isCancelled { throw CancellationError() }
                if Date().timeIntervalSince(lastActivity) > idleTimeout {
                    failure = L10n.string("request.streamIdleTimeout")
                    break
                }
                pending.append(byte)
                if byte == 0x0A {
                    let text = String(decoding: pending, as: UTF8.self)
                    pending.removeAll(keepingCapacity: true)
                    consume(parser.push(text))
                    if failure != nil { break }
                }
            }
            if failure == nil {
                if !pending.isEmpty { consume(parser.push(String(decoding: pending, as: UTF8.self))) }
                consume(parser.finish())
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            failure = error.localizedDescription
        }

        if failure == nil, !terminal { failure = L10n.string("request.streamEndedEarly") }

        var raw: JSONObject = [
            "chunks": .array(chunks),
            "reconstructed": ["id": .string(lastId), "model": .string(lastModel), "content": .string(fullContent)],
        ]
        if truncated { raw["chunksTruncated"] = true }
        let response = NormalizedResponse(
            id: lastId, model: lastModel, content: fullContent, finishReason: finishReason, usage: usage)
        let durationMs = Int((Date().timeIntervalSince(started) * 1000).rounded())
        if let failure {
            raw["interrupted"] = true
            raw["streamError"] = .string(failure)
            throw RequestError(
                message: failure, status: status, rawResponse: .object(raw), rawRequest: body, requestHeaders: headers,
                responseHeaders: responseHeaders, requestUrl: requestUrl, durationMs: durationMs,
                partialResponse: response)
        }
        return SendRequestResult(
            response: response, rawRequest: body, rawResponse: .object(raw), requestUrl: requestUrl,
            requestHeaders: headers, responseHeaders: responseHeaders, durationMs: durationMs, statusCode: status)
    }
}

func parseJSONObject(_ text: String) -> JSONValue? {
    guard let parsed = try? JSONValue.parse(text), case .object = parsed else { return nil }
    return parsed
}

func collect(_ bytes: URLSession.AsyncBytes) async throws -> String {
    var data = Data()
    for try await byte in bytes { data.append(byte) }
    return String(decoding: data, as: UTF8.self)
}

public func logSafeRequestUrl(_ provider: ProviderConfig, _ requestUrl: String) -> String {
    guard provider.auth.type == .queryParam, !provider.apiKey.isEmpty else { return requestUrl }
    return requestUrl.replacingOccurrences(of: provider.apiKey, with: "[REDACTED]")
        .replacingOccurrences(of: encodeURIComponent(provider.apiKey), with: "[REDACTED]")
}
