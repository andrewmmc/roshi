import RoshiKit
import SwiftUI

/// Sampling and penalty parameters that use a slider.
enum SliderParameter: CaseIterable, Identifiable {
    case temperature, topP, topK, frequencyPenalty, presencePenalty

    static let sampling: [Self] = [.topP, .topK]
    static let penalties: [Self] = [.frequencyPenalty, .presencePenalty]

    var id: Self { self }

    var optionalKey: OptionalParamKey {
        switch self {
        case .temperature: .temperature
        case .topP: .topP
        case .topK: .topK
        case .frequencyPenalty: .frequencyPenalty
        case .presencePenalty: .presencePenalty
        }
    }

    var title: String {
        switch self {
        case .temperature: L10n.string("request.temperature")
        case .topP: L10n.string("request.topP")
        case .topK: L10n.string("request.topK")
        case .frequencyPenalty: L10n.string("request.frequencyPenalty")
        case .presencePenalty: L10n.string("request.presencePenalty")
        }
    }

    var info: String {
        switch self {
        case .temperature: L10n.string("request.paramInfoTemperature")
        case .topP: L10n.string("request.paramInfoTopP")
        case .topK: L10n.string("request.paramInfoTopK")
        case .frequencyPenalty: L10n.string("request.paramInfoFrequencyPenalty")
        case .presencePenalty: L10n.string("request.paramInfoPresencePenalty")
        }
    }

    var step: Double { self == .topK ? 1 : 0.01 }
    var decimals: Int { self == .topK ? 0 : 2 }

    var fallbackRange: ClosedRange<Double> {
        switch self {
        case .temperature, .frequencyPenalty, .presencePenalty: 0...2
        case .topP: 0...1
        case .topK: 0...500
        }
    }

    func support(in params: CapabilityParams) -> ParamSupport? {
        switch self {
        case .temperature: params.temperature
        case .topP: params.topP
        case .topK: params.topK
        case .frequencyPenalty: params.frequencyPenalty
        case .presencePenalty: params.presencePenalty
        }
    }
}

struct TemperaturePreset: Identifiable {
    var id: String
    var value: Double

    var title: String { L10n.string(id) }
    var help: String { L10n.string(id + "Title") }

    static let all = [
        Self(id: "request.presetDeterministic", value: 0),
        Self(id: "request.presetBalanced", value: 0.7),
        Self(id: "request.presetCreative", value: 1.2),
        Self(id: "request.presetRandom", value: 2),
    ]
}

/// What the selected model lets the composer change. Eval passes no capabilities because its runners differ.
@MainActor
struct ParameterSupport {
    var composer: ComposerStore
    var capabilities: ModelCapabilities?
    var allowsAll = false

    private var snapshot: ComposerSnapshot { composer.snapshot }

    // MARK: Sliders

    func disabledReason(_ parameter: SliderParameter) -> String? {
        guard !canEdit(parameter) else { return nil }
        guard let support = resolved(parameter) else { return L10n.string("request.paramNotSupported") }
        return paramDisabledReason(support)
    }

    func canEdit(_ parameter: SliderParameter) -> Bool {
        if allowsAll { return true }
        guard capabilities != nil else { return parameter != .topK }
        return resolved(parameter)?.isSupported == true
    }

    func range(_ parameter: SliderParameter) -> ClosedRange<Double> {
        let fallback = parameter.fallbackRange
        guard case .supported(let min, let max, _, _, _) = resolved(parameter) else { return fallback }
        let lower = min ?? fallback.lowerBound
        return lower...Swift.max(max ?? fallback.upperBound, lower)
    }

    func value(_ parameter: SliderParameter) -> Binding<Double> {
        let composer = composer
        switch parameter {
        case .temperature: return binding(\.temperature)
        case .topP: return binding(\.topP)
        case .topK:
            return Binding(
                get: { Double(composer.snapshot.topK) }, set: { composer.snapshot.topK = Int($0.rounded()) })
        case .frequencyPenalty: return binding(\.frequencyPenalty)
        case .presencePenalty: return binding(\.presencePenalty)
        }
    }

    func isEnabled(_ key: OptionalParamKey) -> Binding<Bool> {
        let composer = composer
        return Binding(
            get: { composer.snapshot.paramEnabled[key] }, set: { composer.setParamEnabled(key, $0) })
    }

    func binding<Value>(_ keyPath: WritableKeyPath<ComposerSnapshot, Value>) -> Binding<Value> {
        let composer = composer
        return Binding(
            get: { composer.snapshot[keyPath: keyPath] }, set: { composer.snapshot[keyPath: keyPath] = $0 })
    }

    func apply(_ preset: TemperaturePreset) {
        let range = range(.temperature)
        composer.setParamEnabled(.temperature, true)
        composer.snapshot.temperature = min(range.upperBound, max(range.lowerBound, preset.value))
    }

    func isSelected(_ preset: TemperaturePreset) -> Bool {
        snapshot.paramEnabled.temperature && abs(snapshot.temperature - preset.value) < 0.001
    }

    private func resolved(_ parameter: SliderParameter) -> ParamSupport? {
        guard let params = capabilities?.params else { return nil }
        return resolveParamSupport(
            parameter.support(in: params), effort: snapshot.effort,
            thinking: ThinkingConfig(
                enabled: snapshot.thinkingEnabled, budgetTokens: snapshot.thinkingBudgetTokens))
    }

    // MARK: Output

    var canEditMaxTokens: Bool { capabilities.map { $0.params.maxTokens?.supported == true } ?? true }
    var canStream: Bool { capabilities?.streaming ?? true }
    var outputLimit: Int? { capabilities?.tokenLimits?.output }

    // MARK: Thinking

    private var thinking: ThinkingSupport? { capabilities?.params.thinking }

    var canThink: Bool { thinking != nil }
    var hasBudget: Bool { thinking?.modes.contains(.enabled) == true }
    var isAdaptiveOnly: Bool { !hasBudget && thinking?.modes.contains(.adaptive) == true }
    var usesThinkingLevel: Bool { capabilities?.params.effort?.wireName.hasSuffix("thinkingLevel") == true }

    /// Set when the model always thinks and only its effort can change.
    var fixedThinkingNote: String? {
        if usesThinkingLevel { return L10n.string("request.defaultThinkingLevelNote") }
        if thinking?.defaultMode == .adaptive, capabilities?.params.effort?.wireName == "output_config.effort" {
            return L10n.string("request.defaultAdaptiveThinkingNote")
        }
        return nil
    }

    var budgetRange: ClosedRange<Double> {
        let lower = thinking?.budget?.min ?? 1024
        guard let budget = thinking?.budget else { return Double(lower)...Double(max(outputLimit ?? 1_000_000, lower)) }
        let ceiling = snapshot.paramEnabled.maxTokens ? snapshot.maxTokens : budget.defaultMaxTokens
        return Double(lower)...Double(max(ceiling - 1, lower))
    }

    /// Turning thinking on also moves an invalid budget back to the model's minimum.
    var isThinking: Binding<Bool> {
        let support = self
        return Binding(
            get: { support.composer.snapshot.thinkingEnabled },
            set: { isOn in
                if isOn, let budget = support.thinking?.budget,
                    !support.budgetRange.contains(Double(support.snapshot.thinkingBudgetTokens))
                {
                    support.composer.snapshot.thinkingBudgetTokens = budget.min
                }
                support.composer.snapshot.thinkingEnabled = isOn
            })
    }
}
