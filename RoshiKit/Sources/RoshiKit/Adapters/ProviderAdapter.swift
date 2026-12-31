import Foundation

/// Maps a `NormalizedRequest` to a provider's wire format and parses its responses.
public protocol ProviderAdapter: Sendable {
    func buildRequestBody(_ request: NormalizedRequest, provider: ProviderConfig) -> JSONValue
    func buildRequestHeaders(_ provider: ProviderConfig, customHeaders: OrderedHeaders?) -> OrderedHeaders
    func buildRequestUrl(_ provider: ProviderConfig, request: NormalizedRequest?) -> String
    /// Returns a human-readable error for a 200 response body that actually reports a failure.
    func parseResponseError(_ raw: JSONValue) -> String?
    func parseResponse(_ raw: JSONValue) -> NormalizedResponse
    func parseStreamChunk(_ data: String) -> NormalizedStreamChunk?
    /// Inspect a raw SSE `data:` payload for a provider-reported error (e.g. an
    /// error event emitted mid-stream after a 200 OK).
    func parseStreamError(_ data: String) -> String?
}

extension ProviderAdapter {
    public func parseResponseError(_ raw: JSONValue) -> String? { nil }
    public func parseStreamError(_ data: String) -> String? { nil }
}
