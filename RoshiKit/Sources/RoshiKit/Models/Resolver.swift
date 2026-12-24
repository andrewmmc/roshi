import Foundation

private func mergeCapabilities(_ base: ModelCapabilities, _ overrides: ModelCapabilityOverrides?) -> ModelCapabilities {
    guard let overrides else { return base }
    var merged = base
    if let streaming = overrides.streaming { merged.streaming = streaming }
    if let input = overrides.inputModalities { merged.inputModalities = input }
    if let output = overrides.outputModalities { merged.outputModalities = output }
    if let canonical = overrides.canonicalModelId { merged.canonicalModelId = canonical }
    if let limits = overrides.tokenLimits { merged.tokenLimits = limits }
    if let quirks = overrides.quirks { merged.quirks = quirks }
    if let params = overrides.params {
        if let value = params.temperature { merged.params.temperature = value }
        if let value = params.topP { merged.params.topP = value }
        if let value = params.topK { merged.params.topK = value }
        if let value = params.frequencyPenalty { merged.params.frequencyPenalty = value }
        if let value = params.presencePenalty { merged.params.presencePenalty = value }
        if let value = params.maxTokens { merged.params.maxTokens = value }
        if let value = params.thinking { merged.params.thinking = value }
        if let value = params.effort { merged.params.effort = value }
        if let value = params.reasoningMode { merged.params.reasoningMode = value }
        if let value = params.verbosity { merged.params.verbosity = value }
    }
    return merged
}

private func applyModelMetadata(_ capabilities: ModelCapabilities, model: ProviderModel?) -> ModelCapabilities {
    var merged = capabilities
    if let overrides = model?.capabilities {
        if let input = overrides.inputModalities { merged.inputModalities = input }
        if let output = overrides.outputModalities { merged.outputModalities = output }
        if let limits = overrides.tokenLimits { merged.tokenLimits = limits }
        if let canonical = overrides.canonicalModelId { merged.canonicalModelId = canonical }
        merged.streaming = capabilities.streaming
    }
    if model?.supportsStreaming == false { merged.streaming = false }
    return merged
}

private func defaultCapabilitiesForProvider(_ provider: ProviderConfig) -> ModelCapabilities {
    var capabilities = defaultCapabilities(for: provider.type)
    guard resolveProviderProtocol(provider) == .openAIResponses else { return capabilities }
    capabilities.params.frequencyPenalty = .unsupported(reason: "request.reasonResponsesNoFrequencyPenalty")
    capabilities.params.presencePenalty = .unsupported(reason: "request.reasonResponsesNoPresencePenalty")
    capabilities.params.maxTokens = MaxTokensSupport(supported: true, wireName: .maxOutputTokens)
    return capabilities
}

private func withoutResponsesOnlyParams(
    _ capabilities: ModelCapabilities, provider: ProviderConfig, modelId: String
) -> ModelCapabilities {
    if capabilities.params.reasoningMode == nil && capabilities.params.verbosity == nil { return capabilities }
    if usesOpenAIResponsesApi(provider, model: modelId) { return capabilities }
    var next = capabilities
    next.params.reasoningMode = nil
    next.params.verbosity = nil
    return next
}

private func findRegisteredCapabilities(_ id: String) -> ModelCapabilities? {
    if let exact = modelCapabilityOverrides[id] { return exact }
    return modelCapabilityPatterns.first { Regex.test($0.pattern, id) }?.capabilities
}

private func resolveRegisteredCapabilities(_ provider: ProviderConfig, modelId: String) -> ModelCapabilities {
    let model = provider.models.first { $0.id == modelId }
    let normalizedId = normalizeModelIdForCapabilities(modelId)
    let matched =
        findRegisteredCapabilities(normalizedId)
        ?? model?.capabilities?.canonicalModelId.flatMap {
            findRegisteredCapabilities(normalizeModelIdForCapabilities($0))
        }
    if let matched { return applyModelMetadata(matched, model: model) }
    if let model {
        var merged = mergeCapabilities(defaultCapabilitiesForProvider(provider), model.capabilities)
        merged.streaming = model.supportsStreaming
        return merged
    }
    return defaultCapabilitiesForProvider(provider)
}

public func resolveModelCapabilities(_ provider: ProviderConfig, modelId: String) -> ModelCapabilities {
    withoutResponsesOnlyParams(
        resolveRegisteredCapabilities(provider, modelId: modelId), provider: provider, modelId: modelId)
}
