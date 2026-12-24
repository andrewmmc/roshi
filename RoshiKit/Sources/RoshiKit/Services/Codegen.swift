import Foundation

public enum CodeLanguage: String, Sendable, CaseIterable {
    case node, python, curl
}

/// Generate a provider SDK snippet for Node and Python, matching the web client.
/// cURL stays on the raw HTTP request the adapter would send, with secrets redacted.
public func generateCode(
    language: CodeLanguage, provider: ProviderConfig, request: NormalizedRequest, customHeaders: OrderedHeaders?
) -> String {
    switch language {
    case .curl:
        let adapter = adapter(for: provider, model: request.model)
        let builtURL = adapter.buildRequestUrl(provider, request: request)
        let url =
            redactUrlQueryParams(redactApiKeyInString(builtURL, apiKey: provider.apiKey) ?? builtURL) ?? builtURL
        var headers = adapter.buildRequestHeaders(
            provider, customHeaders: mergeHeaderRecords(provider.customHeaders, customHeaders))
        let body = adapter.buildRequestBody(request, provider: provider)
        headers = redactHeaders(headers, apiKey: provider.apiKey) ?? headers
        return buildCurlCommand(url: url, headers: headers, body: body) ?? ""
    case .node:
        switch provider.type {
        case .anthropic:
            return anthropicNodeSnippet(provider: provider, request: request, customHeaders: customHeaders)
        case .googleGemini:
            return geminiNodeSnippet(request: request)
        case .openAICompatible:
            return openAINodeSnippet(provider: provider, request: request, customHeaders: customHeaders)
        }
    case .python:
        switch provider.type {
        case .anthropic:
            return anthropicPythonSnippet(request: request)
        case .googleGemini:
            return geminiPythonSnippet(request: request)
        case .openAICompatible:
            return openAIPythonSnippet(provider: provider, request: request, customHeaders: customHeaders)
        }
    }
}
