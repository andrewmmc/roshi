import Foundation

public enum FilterableRequestParam: String, Sendable, Hashable {
    case stream, temperature, topP, topK, frequencyPenalty, presencePenalty, maxTokens, thinking, effort,
        reasoningMode, verbosity
}

public struct OmittedRequestParam: Sendable, Hashable {
    public var param: FilterableRequestParam
    public var reason: String
}

public struct RequestCompatibilityResult: Sendable, Hashable {
    public var request: NormalizedRequest
    public var omittedParams: [OmittedRequestParam]
    public var warnings: [String]
    public var blockingErrors: [String]
}

private let paramLabels: [FilterableRequestParam: String] = [
    .stream: "request.paramLabelStream",
    .temperature: "request.temperature",
    .topP: "request.topP",
    .topK: "request.topK",
    .frequencyPenalty: "request.frequencyPenalty",
    .presencePenalty: "request.presencePenalty",
    .maxTokens: "request.maxTokens",
    .thinking: "request.thinking",
    .effort: "request.effort",
    .reasoningMode: "request.reasoningMode",
    .verbosity: "request.verbosity",
]

public func paramDisabledReason(_ support: ParamSupport?) -> String {
    unsupportedReason(support)
}

private func unsupportedReason(_ support: ParamSupport?) -> String {
    guard let support else { return L10n.string("request.paramUnsupportedGeneric") }
    switch support {
    case .unsupported(let reason):
        return L10n.string(reason ?? "request.paramUnsupportedGeneric")
    case .defaultOnly(let value, let reason):
        if let reason { return L10n.string(reason) }
        return L10n.string("request.paramDefaultOnly", ["default": formatJSONNumber(value)])
    case .supported:
        return ""
    }
}

private func formatJSONNumber(_ value: Double) -> String {
    JSONValue.number(value).serialized()
}

private func applyParamSupport(
    _ request: inout NormalizedRequest, omitted: inout [OmittedRequestParam], param: FilterableRequestParam,
    support: ParamSupport?, value: Double?
) {
    let resolved = resolveParamSupport(support, effort: request.effort, thinking: request.thinking)
    if value == nil { return }
    if case .supported = resolved { return }
    omitted.append(OmittedRequestParam(param: param, reason: unsupportedReason(resolved)))
    switch param {
    case .temperature: request.temperature = nil
    case .topP: request.topP = nil
    case .topK: request.topK = nil
    case .frequencyPenalty: request.frequencyPenalty = nil
    case .presencePenalty: request.presencePenalty = nil
    default: break
    }
}

public func filterRequestByCapabilities(
    _ request: NormalizedRequest, capabilities: ModelCapabilities
) -> RequestCompatibilityResult {
    var compatible = request
    var omitted: [OmittedRequestParam] = []
    var blocking: [String] = []

    if let budget = capabilities.params.thinking?.budget, compatible.thinking?.enabled == true {
        let maxTokens = compatible.maxTokens ?? budget.defaultMaxTokens
        let budgetTokens = compatible.thinking!.budgetTokens
        if budgetTokens < budget.min || budgetTokens >= maxTokens {
            blocking.append(
                L10n.string(
                    "request.invalidThinkingBudget",
                    ["min": String(budget.min), "maxTokens": String(maxTokens)]))
        }
    }

    if compatible.stream, !capabilities.streaming {
        omitted.append(
            OmittedRequestParam(param: .stream, reason: L10n.string("request.streamUnsupportedModel")))
        compatible.stream = false
    }

    applyParamSupport(
        &compatible, omitted: &omitted, param: .temperature, support: capabilities.params.temperature,
        value: compatible.temperature)
    applyParamSupport(
        &compatible, omitted: &omitted, param: .topP, support: capabilities.params.topP, value: compatible.topP)
    applyParamSupport(
        &compatible, omitted: &omitted, param: .topK, support: capabilities.params.topK,
        value: compatible.topK.map(Double.init))
    applyParamSupport(
        &compatible, omitted: &omitted, param: .frequencyPenalty, support: capabilities.params.frequencyPenalty,
        value: compatible.frequencyPenalty)
    applyParamSupport(
        &compatible, omitted: &omitted, param: .presencePenalty, support: capabilities.params.presencePenalty,
        value: compatible.presencePenalty)

    if compatible.maxTokens != nil, capabilities.params.maxTokens?.supported != true {
        omitted.append(
            OmittedRequestParam(param: .maxTokens, reason: L10n.string("request.maxTokensUnsupportedModel")))
        compatible.maxTokens = nil
    }
    if compatible.thinking != nil, capabilities.params.thinking == nil {
        omitted.append(
            OmittedRequestParam(param: .thinking, reason: L10n.string("request.thinkingUnsupportedModel")))
        compatible.thinking = nil
    }
    if let effort = compatible.effort,
        capabilities.params.effort?.levels.contains(effort) != true
    {
        omitted.append(OmittedRequestParam(param: .effort, reason: L10n.string("request.effortUnsupported")))
        compatible.effort = nil
    }
    if let mode = compatible.reasoningMode,
        capabilities.params.reasoningMode?.levels.contains(mode) != true
    {
        omitted.append(
            OmittedRequestParam(param: .reasoningMode, reason: L10n.string("request.reasoningModeUnsupported")))
        compatible.reasoningMode = nil
    }
    if let verbosity = compatible.verbosity,
        capabilities.params.verbosity?.levels.contains(verbosity) != true
    {
        omitted.append(OmittedRequestParam(param: .verbosity, reason: L10n.string("request.verbosityUnsupported")))
        compatible.verbosity = nil
    }

    var warnings = omitted.map { item in
        let label = paramLabels[item.param].map { L10n.string($0) } ?? item.param.rawValue
        return L10n.string("request.paramOmittedWarning", ["label": label, "reason": item.reason])
    }

    if compatible.messages.contains(where: { $0.role == .assistant && $0.hasAttachments }) {
        compatible.messages = compatible.messages.compactMap { message in
            guard message.role == .assistant, message.hasAttachments else { return message }
            var next = message
            next.attachments = nil
            if next.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
            return next
        }
        warnings.append(L10n.string("request.assistantAttachmentsOmitted"))
    }

    return RequestCompatibilityResult(
        request: compatible, omittedParams: omitted, warnings: warnings, blockingErrors: blocking)
}
