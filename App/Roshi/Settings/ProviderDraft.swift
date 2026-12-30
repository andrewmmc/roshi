import Foundation
import RoshiKit

/// Edits to one provider that are not saved yet.
struct ProviderDraft {
    struct Model: Identifiable {
        var id = UUID()
        var modelId = ""
        var displayName = ""
    }

    /// Changes with each new draft, so the form starts from fresh state.
    let formId = UUID()
    let provider: ProviderConfig
    let isNew: Bool
    let focusesAPIKey: Bool
    var name: String
    var type: ProviderType {
        didSet { providerProtocol = defaultProtocol(for: type, providerName: name) }
    }
    var providerProtocol: ProviderProtocol
    var baseUrl: String
    var apiKey: String
    var authType: ProviderAuthType
    var authHeaderName: String
    var chatEndpoint: String
    var responsesEndpoint: String
    var headers: [HeaderEntry]
    var models: [Model]
    var showsAdvanced: Bool

    /// A blank custom provider.
    init() { self.init(createCustomProviderTemplate(), isNew: true) }

    init(_ provider: ProviderConfig, isNew: Bool = false, focusesAPIKey: Bool = false) {
        self.provider = provider
        self.isNew = isNew
        self.focusesAPIKey = focusesAPIKey
        name = provider.name
        type = provider.type
        providerProtocol = resolveProviderProtocol(provider)
        baseUrl = provider.baseUrl
        apiKey = provider.apiKey
        authType = provider.auth.type
        authHeaderName = provider.auth.headerName ?? ""
        chatEndpoint = provider.endpoints.chat
        responsesEndpoint = provider.endpoints.responses ?? ""
        headers = recordToHeaders(provider.customHeaders ?? OrderedHeaders())
        models = provider.models.map { Model(modelId: $0.id, displayName: $0.displayName) }
        if models.isEmpty { models = [Model()] }
        showsAdvanced =
            resolveProviderProtocol(provider) != defaultProtocol(for: provider.type, providerName: provider.name)
            || provider.auth.type != .bearer || provider.customHeaders?.isEmpty == false
    }

    var isBuiltIn: Bool { provider.isBuiltIn }
    var isValid: Bool { !name.isBlank && !baseUrl.isBlank }

    func applied(to provider: ProviderConfig) -> ProviderConfig {
        var result = provider
        result.name = name
        result.type = type
        result.protocol = type == .openAICompatible ? providerProtocol : defaultProtocol(for: type)
        result.baseUrl = baseUrl
        result.apiKey = apiKey
        result.auth = ProviderAuth(type: authType, headerName: authHeaderName.isEmpty ? nil : authHeaderName)
        result.endpoints = ProviderEndpoints(
            chat: chatEndpoint, responses: responsesEndpoint.isEmpty ? nil : responsesEndpoint)
        result.customHeaders = headersToRecord(headers)
        // Built-in models are managed on the Models page.
        if !isBuiltIn {
            result.models = preservedCustomModels(
                drafts: models.map { (id: $0.modelId, displayName: $0.displayName) }, existing: provider.models)
        }
        return result
    }
}
