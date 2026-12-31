import Foundation
import Testing

@testable import RoshiKit

final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) -> (Int, String, String))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let result = Self.handler?(request) ?? (500, "text/plain", "missing mock")
        let response = HTTPURLResponse(
            url: request.url!, statusCode: result.0, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": result.1])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(result.2.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class ChunkLog: @unchecked Sendable {
    var values: [String] = []
    func append(_ value: String) { values.append(value) }
}

func mockSession() -> URLSession {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [MockURLProtocol.self]
    return URLSession(configuration: config)
}

final class SilentURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {}
    override func stopLoading() {}
}

final class SlowBodyURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(
            url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        Thread.sleep(forTimeInterval: 1.2)
        let body =
            #"{"id":"c1","model":"gpt-4o","choices":[{"message":{"content":"late"},"finish_reason":"stop"}]}"#
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class StallingURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(
            url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "text/event-stream"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    }

    override func stopLoading() {}
}

@Suite(.serialized) struct ClientTests {
    @Test func parsesSSE() {
        var parser = SSEParser()
        #expect(parser.push("data: one\n\ndata: tw") == ["one"])
        #expect(parser.push("o\r\n\r\n") == ["two"])
        #expect(parser.push(": comment\ndata: [DONE]\n\n") == ["[DONE]"])
        #expect(parser.finish().isEmpty)
    }

    @Test func nonStreamingRequest() async throws {
        MockURLProtocol.handler = { request in
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer sk")
            return (
                200, "application/json",
                #"{"id":"c1","model":"gpt-4o","choices":[{"message":{"content":"pong"},"finish_reason":"stop"}],"usage":{"prompt_tokens":1,"completion_tokens":1,"total_tokens":2}}"#
            )
        }
        let client = LLMClient(session: mockSession())
        let result = try await client.send(
            SendRequestOptions(provider: provider(), request: request(model: "gpt-4o")))
        #expect(result.response.content == "pong")
        #expect(result.statusCode == 200)
        #expect(result.requestUrl.hasSuffix("/chat/completions"))
    }

    @Test func streamingRequest() async throws {
        MockURLProtocol.handler = { _ in
            let body = """
                data: {"id":"s","model":"gpt-4o","choices":[{"delta":{"content":"he"},"finish_reason":null}]}

                data: {"choices":[{"delta":{"content":"llo"},"finish_reason":"stop"}]}

                data: [DONE]

                """
            return (200, "text/event-stream", body)
        }
        let client = LLMClient(session: mockSession())
        let result = try await client.send(
            SendRequestOptions(provider: provider(), request: request(model: "gpt-4o", stream: true)))
        #expect(result.response.content == "hello")
        #expect(result.response.finishReason == "stop")
    }

    @Test func streamingChunksStayInArrivalOrder() async throws {
        MockURLProtocol.handler = { _ in
            let body = """
                data: {"id":"s","model":"gpt-4o","choices":[{"delta":{"content":"he"},"finish_reason":null}]}

                data: {"choices":[{"delta":{"content":"llo"},"finish_reason":"stop"}]}

                data: [DONE]

                """
            return (200, "text/event-stream", body)
        }
        let client = LLMClient(session: mockSession())
        let seen = ChunkLog()
        let result = try await client.send(
            SendRequestOptions(provider: provider(), request: request(model: "gpt-4o", stream: true))
        ) { chunk in
            if chunk.content == "he" { try? await Task.sleep(for: .milliseconds(30)) }
            seen.append(chunk.content)
        }
        #expect(result.response.content == "hello")
        #expect(seen.values == ["he", "llo"])
    }

    @Test func silentRequestsHitTheWallClockTimeout() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SilentURLProtocol.self]
        let client = LLMClient(session: URLSession(configuration: config))
        for stream in [false, true] {
            do {
                _ = try await client.send(
                    SendRequestOptions(
                        provider: provider(), request: request(model: "gpt-4o", stream: stream), timeout: 0.3,
                        streamIdleTimeout: 5))
                Issue.record("expected the silent request to time out")
            } catch {
                #expect(classifiedTransportError(error)?.message == L10n.string("request.timedOut"))
            }
        }
    }

    @Test func slowNonStreamingBodyHitsTheWallClockTimeout() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SlowBodyURLProtocol.self]
        let client = LLMClient(session: URLSession(configuration: config))
        do {
            _ = try await client.send(
                SendRequestOptions(provider: provider(), request: request(model: "gpt-4o"), timeout: 0.4))
            Issue.record("expected the slow response body to time out")
        } catch {
            #expect(classifiedTransportError(error)?.message == L10n.string("request.timedOut"))
        }
    }

    @Test func stalledStreamTimesOutWithoutFurtherBytes() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StallingURLProtocol.self]
        let client = LLMClient(session: URLSession(configuration: config))
        do {
            _ = try await client.send(
                SendRequestOptions(
                    provider: provider(), request: request(model: "gpt-4o", stream: true), timeout: 5,
                    streamIdleTimeout: 0.4))
            Issue.record("expected the stalled stream to time out")
        } catch let error as RequestError {
            #expect(error.message == L10n.string("request.streamIdleTimeout"))
            #expect(error.rawResponse["interrupted"]?.boolValue == true)
        } catch {
            Issue.record("unexpected \(error)")
        }
    }

    @Test func httpError() async {
        MockURLProtocol.handler = { _ in (401, "application/json", #"{"error":{"message":"nope"}}"#) }
        let client = LLMClient(session: mockSession())
        do {
            _ = try await client.send(SendRequestOptions(provider: provider(), request: request(model: "gpt-4o")))
            Issue.record("expected error")
        } catch let error as RequestError {
            #expect(error.status == 401)
            #expect(error.message.contains("401"))
        } catch {
            Issue.record("unexpected \(error)")
        }
    }

    @Test func parsesModelCatalog() {
        let data: JSONValue = [
            "openai": [
                "models": [
                    "gpt-4o": [
                        "id": "gpt-4o", "name": "GPT-4o", "release_date": "2024-05-13",
                        "modalities": ["input": ["text", "image"], "output": ["text"]],
                        "limit": ["context": 128000, "output": 16384],
                        "cost": ["input": 2.5, "output": 10],
                    ],
                    "text-embedding-3-small": [
                        "name": "embed", "modalities": ["output": ["text"]],
                    ],
                    "old": ["name": "old", "status": "deprecated", "modalities": ["output": ["text"]]],
                ]
            ],
            "google": [
                "models": [
                    "gemini-2.5-pro": [
                        "name": "Gemini", "modalities": ["input": ["text"], "output": ["text"]], "reasoning": true,
                    ],
                    "imagen-3": ["name": "Imagen", "modalities": ["output": ["text", "image"]]],
                ]
            ],
        ]
        let models = parseModelsResponse(data)
        #expect(models.openai.map(\.id) == ["gpt-4o"])
        #expect(models.openai[0].pricing?.inputPerMTokens == 2.5)
        #expect(models.google.map(\.id) == ["gemini-2.5-pro"])
        #expect(models.openrouter.map(\.id) == ["openrouter/auto", "openrouter/free"])
        #expect(providerModelsKey("Google Gemini") == "google")
    }

    @Test func proxyDictionary() {
        let empty = ProxyConfig().proxyDictionary()
        #expect(empty == nil)
        let config = ProxyConfig(
            httpProxy: "http://127.0.0.1:8080", httpsProxy: "proxy.local:8443", noProxy: "localhost, 127.0.0.1")
        let dictionary = config.proxyDictionary()
        #expect(dictionary?[kCFNetworkProxiesHTTPProxy as String] as? String == "127.0.0.1")
        #expect(dictionary?[kCFNetworkProxiesHTTPSPort as String] as? Int == 8443)
        #expect((dictionary?[kCFNetworkProxiesExceptionsList as String] as? [String])?.contains("localhost") == true)
        #expect(
            logSafeRequestUrl(provider(auth: .queryParam), "https://x.test?key=sk") == "https://x.test?key=[REDACTED]")
        #expect(ProxyConfig.isValidProxyURL(""))
        #expect(ProxyConfig.isValidProxyURL("  "))
        #expect(ProxyConfig.isValidProxyURL("https://127.0.0.1:8080"))
        #expect(ProxyConfig.isValidProxyURL("http://proxy.local"))
        #expect(!ProxyConfig.isValidProxyURL("proxy.local:8443"))
        #expect(!ProxyConfig.isValidProxyURL("ftp://proxy.local"))
        #expect(!ProxyConfig.isValidProxyURL("https://"))

        let defaults = ProxyConfig(httpProxy: "http://proxy.local", httpsProxy: "https://secure.proxy")
        let defaultPorts = defaults.proxyDictionary()
        #expect(defaultPorts?[kCFNetworkProxiesHTTPPort as String] as? Int == 80)
        #expect(defaultPorts?[kCFNetworkProxiesHTTPSPort as String] as? Int == 443)

        let authenticated = ProxyConfig(httpsProxy: "https://user:p%40ss@secure.proxy:8443")
        #expect(authenticated.credential(forProxyHost: "secure.proxy", port: 8443)?.user == "user")
        #expect(authenticated.credential(forProxyHost: "secure.proxy", port: 8443)?.password == "p@ss")
        #expect(authenticated.credential(forProxyHost: "other.proxy", port: 8443) == nil)
    }

    @Test @MainActor func catalogLoadSurfacesFetchFailures() async {
        MockURLProtocol.handler = { _ in (503, "application/json", "{}") }
        let store = ModelCatalogStore(api: ModelsAPI(session: mockSession()))
        await store.load()
        #expect(store.status == .error)
        #expect(store.error != nil)
        #expect(store.models.isEmpty)
    }

    @Test func builtins() {
        #expect(builtinProviders.map(\.name) == ["OpenAI", "Anthropic", "Google Gemini", "OpenRouter"])
        #expect(createCustomProviderTemplate().isBuiltIn == false)
        #expect(maxCustomProviders == 3)
    }
}
