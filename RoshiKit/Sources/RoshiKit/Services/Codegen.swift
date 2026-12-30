import Foundation

public enum CodeLanguage: String, Sendable, CaseIterable {
    case node, python
}

/// Generate a provider SDK snippet for Node and Python, matching the web client.
public func generateCode(
    language: CodeLanguage, provider: ProviderConfig, request: NormalizedRequest, customHeaders: OrderedHeaders?
) -> String {
    switch language {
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
