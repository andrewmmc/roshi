import Foundation

/// Model-family predicates shared by provider adapters and code generators.
enum Regex {
    static func test(_ pattern: String, _ value: String, caseInsensitive: Bool = false) -> Bool {
        let options: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        let regex = try! NSRegularExpression(pattern: pattern, options: options)
        let range = NSRange(location: 0, length: (value as NSString).length)
        return regex.firstMatch(in: value, range: range) != nil
    }

    static func capture(_ pattern: String, _ value: String) -> [String]? {
        let regex = try! NSRegularExpression(pattern: pattern)
        let ns = value as NSString
        guard let match = regex.firstMatch(in: value, range: NSRange(location: 0, length: ns.length)) else {
            return nil
        }
        return (0..<match.numberOfRanges).map { index in
            let range = match.range(at: index)
            return range.location == NSNotFound ? "" : ns.substring(with: range)
        }
    }

    static func replace(_ pattern: String, in value: String, with template: String, caseInsensitive: Bool = false)
        -> String
    {
        let options: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        let regex = try! NSRegularExpression(pattern: pattern, options: options)
        let range = NSRange(location: 0, length: (value as NSString).length)
        return regex.stringByReplacingMatches(in: value, range: range, withTemplate: template)
    }
}

let anthropicNextGen = #"^claude-(?:opus|sonnet|haiku|fable|mythos)-(?:[5-9]|\d{2})(?:-|$)"#

public let anthropicDefaultMaxTokens = 4096
public let anthropicAdaptiveDefaultMaxTokens = 16384

func anthropicOpus4Minor(_ model: String) -> Int? {
    guard let groups = Regex.capture(#"^claude-opus-4-(\d{1,2})(?:-|$)"#, model), groups.count > 1 else { return nil }
    return Int(groups[1])
}

/// Models that only support adaptive thinking (`{ type: "adaptive" }`).
public func usesAnthropicAdaptiveThinking(_ model: String) -> Bool {
    if let opus4 = anthropicOpus4Minor(model) { return opus4 >= 6 }
    if Regex.test(#"^claude-sonnet-4-6(?:-|$)"#, model) { return true }
    return Regex.test(anthropicNextGen, model)
}

/// Default `max_tokens` fallback when the user leaves Max Tokens unset.
public func getAnthropicDefaultMaxTokens(_ model: String) -> Int {
    usesAnthropicAdaptiveThinking(model) ? anthropicAdaptiveDefaultMaxTokens : anthropicDefaultMaxTokens
}

/// Models that reject legacy sampling parameters with a 400 error.
public func anthropicRejectsSamplingParams(_ model: String) -> Bool {
    if let opus4 = anthropicOpus4Minor(model) { return opus4 >= 7 }
    return Regex.test(anthropicNextGen, model)
}

/// Normalize gateway prefixes, routing suffixes and dotted Claude aliases.
public func normalizeModelIdForCapabilities(_ modelId: String) -> String {
    var normalized = modelId.trimmingCharacters(in: .whitespacesAndNewlines)
    normalized = Regex.replace(#":(?:free|tee)$"#, in: normalized, with: "", caseInsensitive: true)
    normalized = Regex.replace(#"^~"#, in: normalized, with: "")
    normalized = Regex.replace(#"^(?:openai|anthropic|google)/"#, in: normalized, with: "", caseInsensitive: true)
    normalized = Regex.replace(#"^~"#, in: normalized, with: "")
    normalized = Regex.replace(
        #"^(claude-(?:opus|sonnet|haiku|fable|mythos)-\d+)\.(\d+)(?=-|$)"#, in: normalized, with: "$1-$2")
    return normalized
}

func hostname(_ baseUrl: String) -> String? {
    URL(string: baseUrl)?.host?.lowercased()
}

public func isOpenAIBaseUrl(_ baseUrl: String) -> Bool {
    hostname(baseUrl) == "api.openai.com"
}

public func isOpenRouterBaseUrl(_ baseUrl: String) -> Bool {
    guard let host = hostname(baseUrl) else { return false }
    return host == "openrouter.ai" || host.hasSuffix(".openrouter.ai")
}

public func isOpenRouterProvider(_ provider: ProviderConfig) -> Bool {
    guard provider.type == .openAICompatible else { return false }
    return isOpenRouterBaseUrl(provider.baseUrl)
        || provider.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "openrouter"
}

public func isOpenAIGpt5Family(_ model: String) -> Bool { Regex.test(#"^gpt-5(?:\.|-|$)"#, model) }
public func isOpenAIGpt6Family(_ model: String) -> Bool { Regex.test(#"^gpt-6(?:\.|-|$)"#, model) }

func isOpenAIResponsesOnlyModel(_ model: String) -> Bool {
    Regex.test(#"^o\d+-pro(?:-|$)"#, model) || Regex.test(#"^o\d+(?:-mini)?-deep-research(?:-|$)"#, model)
        || Regex.test(#"^codex-"#, model) || Regex.test(#"^computer-use-preview(?:-|$)"#, model)
}

public func prefersOpenAIResponses(_ model: String) -> Bool {
    isOpenAIGpt5Family(model) || isOpenAIGpt6Family(model) || isOpenAIResponsesOnlyModel(model)
}

/// Whether a request is sent over the OpenAI Responses API.
public func usesOpenAIResponsesApi(_ provider: ProviderConfig, model: String) -> Bool {
    let proto = resolveProviderProtocol(provider)
    if proto == .openAIResponses { return true }
    if provider.type != .openAICompatible { return false }
    if !prefersOpenAIResponses(model) { return false }
    return proto == .openAIChatCompletions || isOpenAIBaseUrl(provider.baseUrl)
}

public func supportsOpenAINonReasoningSampling(_ model: String, effort: String?) -> Bool {
    guard effort == "none" else { return false }
    return Regex.test(#"^gpt-6(?:\.1-terra|-(?:sol|luna))(?:-|$)"#, model)
        || Regex.test(#"^gpt-5\.[2456](?!-pro(?:-|$))(?:-|$)"#, model)
}

public func isOpenAIReasoningModel(_ model: String) -> Bool {
    prefersOpenAIResponses(model) || Regex.test(#"^o\d(?:-|$)"#, model)
}

public func usesGeminiThinkingLevel(_ model: String) -> Bool {
    Regex.test(#"^gemini-(?:[3-9]|\d{2,})(?:[.-]|$)"#, model) || Regex.test(#"^gemini-helium(?:-|$)"#, model)
        || Regex.test(#"^gemini-(?:flash|flash-lite|pro)-latest$"#, model)
}

public enum GeminiThinkingConfig: Sendable, Hashable {
    case level(String)
    case budget(Int)
}

public func getGeminiThinkingConfig(model: String, thinking: ThinkingConfig?, effort: String?) -> GeminiThinkingConfig?
{
    if usesGeminiThinkingLevel(model) {
        if let effort, !effort.isEmpty { return .level(effort) }
        return thinking?.enabled == true ? .level("high") : nil
    }
    if thinking?.enabled == true { return .budget(thinking!.budgetTokens) }
    return nil
}
