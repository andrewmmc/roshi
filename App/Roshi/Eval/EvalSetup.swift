import RoshiKit
import SwiftUI

/// The top half of the Eval view: runners, the shared prompt, and the judge.
struct EvalSetup: View {
    var model: AppModel
    @State private var tab = Tab.runners

    private enum Tab: Hashable {
        case runners, judge
        case composer(ComposerSection)
    }

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader {
                LineTabs(selection: $tab, options: tabs, accessibilityLabel: L10n.string("eval.runners"))
                Spacer(minLength: 0)
            }
            ScrollArea {
                content
                    .disabled(model.evalRunning)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
            .id(tab)
        }
    }

    @ViewBuilder
    private var content: some View {
        let composer = model.evalComposer
        switch tab {
        case .runners: RunnerPicker(model: model)
        case .judge: JudgeEditor(model: model)
        case .composer(.messages): MessageEditor(model: model, composer: composer)
        case .composer(.system):
            SystemPromptEditor(
                composer: composer, placeholder: L10n.string("eval.sharedSystemPrompt"),
                accessibilityLabel: L10n.string("eval.evalSystemPromptAria"))
        case .composer(.headers): EvalHeaderEditor(composer: composer)
        case .composer(.parameters): EvalParameterEditor(model: model)
        }
    }

    private var tabs: [TabOption<Tab>] {
        let runners = model.evalRunners.count
        let composerTabs = model.evalComposer.sectionTabs.map {
            TabOption(value: Tab.composer($0.value), title: $0.title, badge: badge($0.badge))
        }
        return [
            TabOption(
                value: .runners, title: L10n.string("eval.runners"), badge: runners > 0 ? .count(runners) : .none)
        ] + composerTabs + [
            TabOption(
                value: .judge, title: L10n.string("eval.judge"), badge: model.judgeConfig.enabled ? .dot : .none)
        ]
    }

    private func badge(_ badge: TabOption<ComposerSection>.Badge) -> TabOption<Tab>.Badge {
        switch badge {
        case .none: .none
        case .dot: .dot
        case .count(let count): .count(count)
        }
    }
}

/// Picks provider and model pairs and lists the ones added so far.
private struct RunnerPicker: View {
    var model: AppModel
    @State private var providerId: String?
    @State private var modelId: String?

    var body: some View {
        if model.providers.providers.isEmpty {
            EmptyState(icon: .server, title: L10n.string("eval.noProvidersTitle"), isCompact: true) {
                Button {
                    model.ui.openProviderSettings(providerId: nil, focusApiKey: true)
                } label: {
                    ActionLabel(L10n.string("eval.addApiKey"), icon: .server, spacing: 4)
                }
                .buttonStyle(ActionButtonStyle(variant: .outline, size: .small))
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.string("eval.runnersHint")).textStyle(.small, Palette.mutedForeground)
                picker
                if model.evalRunners.isEmpty {
                    Text(L10n.string("eval.noRunnersHint")).textStyle(.small, Palette.mutedForeground)
                } else {
                    FlowLayout(spacing: 6) { ForEach(model.evalRunners) { chip($0) } }
                }
            }
        }
    }

    private var picker: some View {
        HStack(alignment: .bottom, spacing: 8) {
            EvalModelSelects(
                model: model, provider: selectedProvider, selectedModel: selectedModel,
                providerLabel: L10n.string("request.provider"), modelLabel: L10n.string("request.model"),
                offersSettings: true
            ) { provider in
                providerId = provider.id
                modelId = provider.models.first?.id
            } onSelectModel: {
                modelId = $0.id
            }
            Button {
                guard let selectedProvider, let selectedModel else { return }
                model.addEvalRunner(providerId: selectedProvider.id, modelId: selectedModel.id)
            } label: {
                ActionLabel(L10n.string("eval.addRunner"), icon: .plus, spacing: 8)
            }
            .buttonStyle(ActionButtonStyle(variant: .outline, size: .small))
            .disabled(selectedModel == nil)
        }
    }

    private var selectedProvider: ProviderConfig? {
        let providers = sortProvidersByName(model.providers.providers)
        return providers.first { $0.id == providerId } ?? providers.first { !$0.models.isEmpty } ?? providers.first
    }

    private var selectedModel: ProviderModel? {
        let models = selectedProvider?.models ?? []
        return models.first { $0.id == modelId } ?? models.first
    }

    private func chip(_ runner: EvalRunner) -> some View {
        HStack(spacing: 4) {
            Text(runner.label).textStyle(.caption.mono, Palette.foreground).lineLimit(1)
            PlainIconButton(
                icon: .close, size: 28, iconSize: 12, hoverTint: Palette.foreground,
                label: L10n.string("eval.removeRunnerLabel", ["label": runner.label])
            ) { model.evalRunners.removeAll { $0.id == runner.id } }
        }
        .padding(.leading, 9)
        .padding(.trailing, 5)
        .padding(.vertical, 3)
        .background(Palette.muted.opacity(0.4), in: Capsule())
        .overlay { Capsule().strokeBorder(Palette.border.opacity(0.7)) }
        .help(runner.label)
    }
}

/// Lets another model score and rank the results.
private struct JudgeEditor: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.string("eval.judgeDescription")).textStyle(.small, Palette.mutedForeground)
            HStack(spacing: 8) {
                Checkbox(
                    isOn: $model.judgeConfig.enabled, title: L10n.string("eval.enableJudge"),
                    titleColor: Palette.foreground, spacing: 8,
                    accessibilityLabel: L10n.string("eval.enableJudge"))
                Text(L10n.string("eval.judgeHint")).textStyle(.small, Palette.mutedForeground)
            }
            Group {
                HStack(alignment: .bottom, spacing: 8) {
                    EvalModelSelects(
                        model: model, provider: provider,
                        selectedModel: provider?.models.first { $0.id == model.judgeConfig.runner?.modelId },
                        providerLabel: L10n.string("eval.judgeProvider"), modelLabel: L10n.string("eval.judgeModel"),
                        onSelectProvider: { provider in
                            model.judgeConfig.runner = provider.models.first.map {
                                JudgeRunnerSelection(providerId: provider.id, modelId: $0.id)
                            }
                        },
                        onSelectModel: { model.judgeConfig.runner?.modelId = $0.id })
                }
                VStack(alignment: .leading, spacing: 4) {
                    EvalFieldLabel(L10n.string("eval.rubric"))
                    TextArea(
                        placeholder: "", text: $model.judgeConfig.rubric, style: .caption.mono, minHeight: 64,
                        accessibilityLabel: L10n.string("eval.rubric"))
                }
            }
            .disabled(!model.judgeConfig.enabled)
        }
    }

    private var provider: ProviderConfig? {
        model.providers.providers.first { $0.id == model.judgeConfig.runner?.providerId }
    }
}

/// The labelled provider and model selects shared by the runner picker and the judge.
private struct EvalModelSelects: View {
    var model: AppModel
    var provider: ProviderConfig?
    var selectedModel: ProviderModel?
    var providerLabel: String
    var modelLabel: String
    /// Adds the menu rows that open the provider and model settings.
    var offersSettings = false
    var onSelectProvider: (ProviderConfig) -> Void
    var onSelectModel: (ProviderModel) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            EvalFieldLabel(providerLabel)
            SelectField(
                title: provider?.name ?? L10n.string("request.provider"), accessibilityLabel: providerLabel
            ) {
                for item in sortProvidersByName(model.providers.providers) {
                    MenuItem(item.name, isSelected: item.id == provider?.id) { onSelectProvider(item) }
                }
                if offersSettings {
                    MenuSeparator()
                    MenuItem(L10n.string("request.addProvider"), icon: .plus) {
                        model.ui.setSettingsOpen(true, page: .providers)
                    }
                }
            }
            .frame(width: 160)
        }
        VStack(alignment: .leading, spacing: 4) {
            EvalFieldLabel(modelLabel)
            SelectField(
                title: selectedModel?.menuTitle ?? L10n.string("request.model"), accessibilityLabel: modelLabel
            ) {
                if let models = provider?.models, !models.isEmpty {
                    for item in models {
                        MenuItem(item.menuTitle, isSelected: item.id == selectedModel?.id) { onSelectModel(item) }
                    }
                } else {
                    MenuEntry.note(L10n.string("request.noModelsAvailable"))
                }
                if offersSettings, let provider {
                    MenuSeparator()
                    MenuItem(L10n.string("request.browseModels"), icon: .plus) {
                        model.ui.openModelMarket(providerId: provider.id)
                    }
                }
            }
            .frame(width: 260)
        }
    }
}

private struct EvalFieldLabel: View {
    var title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).textCase(.uppercase).textStyle(.caption.semibold.tracking(em: 0.05), Palette.mutedForeground)
    }
}
