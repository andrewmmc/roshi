import RoshiKit
import SwiftUI

/// Parameters for one request, limited to what the selected model supports.
struct RequestParameterEditor: View {
    var model: AppModel

    var body: some View {
        let capabilities = model.providers.selectedCapabilities
        let support = ParameterSupport(composer: model.composer, capabilities: capabilities)
        VStack(alignment: .leading, spacing: 12) {
            ModelCompatibilityCard(capabilities: capabilities)
            CommonParameters(support: support)
            ParameterSectionHeader(title: L10n.string("request.advanced"))
            AdvancedParameters(support: support)
            if let quirks = capabilities?.quirks, !quirks.isEmpty { notes(quirks) }
            ParameterResetButton {
                model.composer.resetParameters(capabilities: capabilities, resetReasoning: true)
            }
        }
    }

    private func notes(_ quirks: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.string("request.modelNotes"))
                .textCase(.uppercase)
                .textStyle(.label, Palette.mutedForeground.opacity(0.6))
            VStack(alignment: .leading, spacing: 2) {
                ForEach(quirks, id: \.self) { quirk in
                    HStack(alignment: .top, spacing: 6) {
                        Text(verbatim: "·").textStyle(.small).padding(.top, 2)
                        Text(L10n.string(quirk)).textStyle(.small)
                    }
                }
            }
            .foregroundStyle(Palette.mutedForeground.opacity(0.7))
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(.clear, border: Palette.border.opacity(0.5))
        .padding(.top, 4)
    }
}

/// Parameters shared by every eval runner.
struct EvalParameterEditor: View {
    var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CommonParameters(support: ParameterSupport(composer: model.evalComposer, allowsAll: true))
            ParameterResetButton {
                model.evalComposer.resetParameters(
                    capabilities: model.providers.selectedCapabilities, resetReasoning: false)
            }
        }
    }
}

/// Sampling, penalties, and output.
private struct CommonParameters: View {
    var support: ParameterSupport

    var body: some View {
        Text(L10n.string("request.paramsIntro"))
            .textStyle(.small.snug, Palette.mutedForeground.opacity(0.7))
        ParameterSectionHeader(title: L10n.string("request.sampling"))
        VStack(spacing: 6) {
            SliderRow(parameter: .temperature, support: support)
            if support.canEdit(.temperature) { presets }
        }
        ForEach(SliderParameter.sampling) { SliderRow(parameter: $0, support: support) }
        ParameterSectionHeader(title: L10n.string("request.penalties"))
        ForEach(SliderParameter.penalties) { SliderRow(parameter: $0, support: support) }
        ParameterSectionHeader(title: L10n.string("request.output"))
        maxTokens
        CheckboxRow(
            title: L10n.string("request.stream"), info: L10n.string("request.paramInfoStream"),
            isOn: support.canStream ? support.binding(\.stream) : .constant(false),
            disabledReason: support.canStream ? nil : L10n.string("request.streamUnsupported"))
    }

    private var presets: some View {
        HStack(spacing: 4) {
            ForEach(TemperaturePreset.all) { preset in
                Button(preset.title) { support.apply(preset) }
                    .buttonStyle(
                        ActionButtonStyle(
                            variant: .outline, size: .extraSmall, fills: true, padding: 4,
                            isSelected: support.isSelected(preset))
                    )
                    .help(preset.help)
            }
        }
    }

    private var maxTokens: some View {
        let canEdit = support.canEditMaxTokens
        let isEnabled = support.isEnabled(.maxTokens)
        let isActive = canEdit && isEnabled.wrappedValue
        let help = L10n.string(canEdit ? "request.enableMaxTokensHint" : "request.maxTokensUnsupported")
        let tokens = support.binding(\.maxTokens)
        return VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Checkbox(isOn: isEnabled, accessibilityLabel: L10n.string("request.includeMaxTokens"))
                        .disabled(!canEdit)
                    ParameterLabel(
                        title: L10n.string("request.maxTokens"),
                        opacity: isActive ? 1 : support.allowsAll ? 0.4 : 0.6)
                    InfoTooltip(text: L10n.string("request.paramInfoMaxTokens"))
                }
                .help(isActive ? "" : help)
                Spacer(minLength: 0)
                NumberInput(
                    value: Binding(get: { Double(tokens.wrappedValue) }, set: { tokens.wrappedValue = Int($0) }),
                    range: 1...Double(support.outputLimit ?? 2_000_000), step: 1,
                    accessibilityLabel: L10n.string("request.maxTokens")
                )
                .disabled(!isActive)
                .help(isActive ? "" : help)
            }
            if let limit = support.outputLimit {
                Text(L10n.string("request.modelLimit", ["count": L10n.formatNumber(Double(limit))]))
                    .textStyle(.small, Palette.mutedForeground.opacity(0.6))
            }
        }
    }
}

/// Thinking, effort, verbosity, and reasoning mode.
private struct AdvancedParameters: View {
    var support: ParameterSupport

    var body: some View {
        if let note = support.fixedThinkingNote {
            Text(note).textStyle(.small, Palette.mutedForeground)
        } else {
            CheckboxRow(
                title: L10n.string("request.thinking"), info: L10n.string("request.paramInfoThinking"),
                isOn: support.isThinking,
                disabledReason: support.canThink ? nil : L10n.string("request.thinkingUnsupported"))
            if support.canThink, support.isThinking.wrappedValue {
                if support.hasBudget { budget }
                if support.isAdaptiveOnly {
                    Text(L10n.string("request.adaptiveThinkingNote"))
                        .textStyle(.small, Palette.mutedForeground.opacity(0.6))
                }
            }
        }
        if let effort = support.capabilities?.params.effort {
            LevelRow(
                title: L10n.string(support.usesThinkingLevel ? "request.thinkingLevel" : "request.effort"),
                info: L10n.string(
                    support.usesThinkingLevel ? "request.paramInfoThinkingLevel" : "request.paramInfoEffort"),
                level: support.binding(\.effort), support: effort)
        }
        if let verbosity = support.capabilities?.params.verbosity {
            LevelRow(
                title: L10n.string("request.verbosity"), info: L10n.string("request.paramInfoVerbosity"),
                level: support.binding(\.verbosity), support: verbosity)
        }
        if let mode = support.capabilities?.params.reasoningMode {
            LevelRow(
                title: L10n.string("request.reasoningMode"), info: L10n.string("request.paramInfoReasoningMode"),
                level: support.binding(\.reasoningMode), support: mode)
        }
    }

    private var budget: some View {
        let tokens = support.binding(\.thinkingBudgetTokens)
        return HStack(spacing: 6) {
            ParameterLabel(title: L10n.string("request.budgetTokens"))
            InfoTooltip(text: L10n.string("request.paramInfoBudgetTokens"))
            Spacer(minLength: 2)
            NumberInput(
                value: Binding(get: { Double(tokens.wrappedValue) }, set: { tokens.wrappedValue = Int($0) }),
                range: support.budgetRange, step: 1024, accessibilityLabel: L10n.string("request.budgetTokens"))
        }
    }
}

/// What the selected model supports, at a glance.
private struct ModelCompatibilityCard: View {
    var capabilities: ModelCapabilities?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.string("request.modelCompatibility"))
                .textCase(.uppercase)
                .textStyle(.label, Palette.mutedForeground.opacity(0.7))
            LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                ForEach(buildModelCompatibilitySummary(capabilities), id: \.labelKey) { item in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L10n.string(item.labelKey)).textStyle(.small, Palette.mutedForeground.opacity(0.6))
                        Text(item.valueKey.map { L10n.string($0) } ?? item.value ?? L10n.string("common.unknown"))
                            .textStyle(
                                .small.medium,
                                item.supported ? Palette.foreground.opacity(0.9) : Palette.warningText)
                    }
                    .lineLimit(1)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Palette.muted.opacity(0.3), border: Palette.border.opacity(0.5))
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .leading), count: 3)
    }
}
