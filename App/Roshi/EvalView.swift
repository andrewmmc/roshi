import RoshiKit
import SwiftUI

private enum EvalResultsPane: Hashable {
    case results, compare
}

private enum EvalSetupTab: Hashable {
    case runners, messages, system, headers, parameters, judge
}

struct EvalView: View {
    @Bindable var model: AppModel
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @State private var runnerProviderId = ""
    @State private var runnerModelId = ""
    @State private var resultsPane: EvalResultsPane = .results
    @State private var setupTab: EvalSetupTab = .runners

    var body: some View {
        RoshiSplitView(defaultFraction: 0.45, minTop: 220, minBottom: 180) {
            evalSetup
        } bottom: {
            evalResults
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { seedRunnerSelection() }
        .onChange(of: model.providers.selectedModelId) { _, _ in seedRunnerSelection() }
        .onChange(of: runnerProviderId) { _, _ in
            if !runnerModels.contains(where: { $0.id == runnerModelId }) {
                runnerModelId = runnerModels.first?.id ?? ""
            }
        }
    }

    private var evalSetup: some View {
        VStack(alignment: .leading, spacing: 8) {
            UnderlineTabs(
                selection: $setupTab,
                options: [
                    (.runners, runnersTabLabel),
                    (.messages, L10n.string("request.messages")),
                    (.system, systemTabLabel),
                    (.headers, headersTabLabel),
                    (.parameters, L10n.string("request.parameters")),
                    (.judge, judgeTabLabel),
                ],
                accessibilityLabel: L10n.string("eval.runners")
            )
            Group {
                switch setupTab {
                case .runners:
                    ScrollView { runnersPane }.roshiScroll()
                case .judge:
                    ScrollView { judgePane }.roshiScroll()
                case .messages, .system, .headers, .parameters:
                    ComposerView(
                        model: model, composer: model.evalComposer, showsSectionTabs: false,
                        externalSection: composerSectionBinding)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var runnersPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.providers.providers.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.string("eval.noProvidersTitle"))
                        .font(.callout.weight(.medium))
                    Button(L10n.string("eval.addApiKey")) {
                        model.ui.openProviderSettings(providerId: nil, focusApiKey: true)
                    }
                    .buttonStyle(RoshiQuietButtonStyle())
                }
            } else {
                Text(L10n.string("eval.runnersHint"))
                    .font(.system(size: 12))
                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .bottom, spacing: 8) {
                    fieldLabel(L10n.string("request.provider")) {
                        RoshiMenuSelect(
                            title: runnerProviderName,
                            accessibilityLabel: L10n.string("request.provider")
                        ) {
                            ForEach(sortProvidersByName(model.providers.providers)) { provider in
                                Button(provider.name) { runnerProviderId = provider.id }
                            }
                        }
                        .frame(minWidth: 140, maxWidth: 180)
                        .disabled(model.evalRunning)
                    }
                    fieldLabel(L10n.string("request.model")) {
                        RoshiMenuSelect(
                            title: runnerModelName,
                            accessibilityLabel: L10n.string("request.model")
                        ) {
                            if runnerModels.isEmpty {
                                Text(L10n.string("request.noModelsAvailable"))
                            }
                            ForEach(runnerModels) { item in
                                Button(item.displayName.isEmpty ? item.id : item.displayName) {
                                    runnerModelId = item.id
                                }
                            }
                        }
                        .frame(minWidth: 180, maxWidth: 280)
                        .disabled(model.evalRunning)
                    }
                    RoshiIconMenu(
                        systemName: "ellipsis",
                        accessibilityLabel: L10n.string("request.browseModels")
                    ) {
                        Button(L10n.string("request.addProvider")) {
                            model.ui.setSettingsOpen(true, page: .providers)
                        }
                        Button(L10n.string("request.browseModels")) {
                            model.ui.openModelMarket(
                                providerId: runnerProviderId.isEmpty ? nil : runnerProviderId)
                        }
                        .disabled(runnerProviderId.isEmpty)
                    }
                    .disabled(model.evalRunning)
                    Button {
                        model.addEvalRunner(providerId: runnerProviderId, modelId: runnerModelId)
                    } label: {
                        Label(L10n.string("eval.addRunner"), systemImage: "plus")
                    }
                    .buttonStyle(RoshiQuietButtonStyle())
                    .disabled(runnerProviderId.isEmpty || runnerModelId.isEmpty || model.evalRunning)
                    Spacer(minLength: 0)
                }
            }
            if model.evalJudging {
                Text(L10n.string("eval.judging"))
                    .font(.caption)
                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
            }
            if let evalError = model.evalError {
                Text(evalError).font(.caption).foregroundStyle(RoshiTheme.destructive(colorScheme))
            }
            if model.evalRunners.isEmpty {
                Text(L10n.string("eval.noRunnersHint"))
                    .font(.caption)
                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 180), alignment: .leading)], alignment: .leading,
                    spacing: 6
                ) {
                    ForEach(model.evalRunners) { runner in
                        HStack(spacing: 6) {
                            Text(runner.label)
                                .font(.system(size: 12))
                                .lineLimit(1)
                            Button {
                                model.evalRunners.removeAll { $0.id == runner.id }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                            }
                            .buttonStyle(.plain)
                            .disabled(model.evalRunning)
                            .accessibilityLabel(L10n.string("common.remove"))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .roshiField()
                    }
                }
            }
        }
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var judgePane: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.string("eval.judgeDescription"))
                .font(.caption)
                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Toggle(L10n.string("eval.enableJudge"), isOn: $model.judgeConfig.enabled)
                    .toggleStyle(RoshiCheckboxToggleStyle())
                    .disabled(model.evalRunning)
                Text(L10n.string("eval.judgeHint"))
                    .font(.caption)
                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
            }
            if model.judgeConfig.enabled {
                HStack(alignment: .bottom, spacing: 8) {
                    fieldLabel(L10n.string("eval.judgeProvider")) {
                        RoshiMenuSelect(
                            title: judgeProviderName,
                            accessibilityLabel: L10n.string("eval.judgeProvider")
                        ) {
                            ForEach(sortProvidersByName(model.providers.providers)) { provider in
                                Button(provider.name) { judgeProviderBinding.wrappedValue = provider.id }
                            }
                        }
                        .frame(minWidth: 140, maxWidth: 180)
                        .disabled(model.evalRunning)
                    }
                    fieldLabel(L10n.string("eval.judgeModel")) {
                        RoshiMenuSelect(
                            title: judgeModelName,
                            accessibilityLabel: L10n.string("eval.judgeModel")
                        ) {
                            if judgeModels.isEmpty {
                                Text(L10n.string("request.noModelsAvailable"))
                            }
                            ForEach(judgeModels) { item in
                                Button(item.displayName.isEmpty ? item.id : item.displayName) {
                                    judgeModelBinding.wrappedValue = item.id
                                }
                            }
                        }
                        .frame(minWidth: 180, maxWidth: 280)
                        .disabled(model.evalRunning)
                    }
                }
                Text(L10n.string("eval.rubric"))
                    .font(.caption)
                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                TextEditor(text: $model.judgeConfig.rubric)
                    .scrollContentBackground(.hidden)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .padding(6)
                    .roshiField()
                    .disabled(model.evalRunning)
            }
        }
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var evalResults: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                UnderlineTabs(
                    selection: $resultsPane,
                    options: [
                        (.results, L10n.string("eval.results")),
                        (.compare, compareTabLabel),
                    ],
                    accessibilityLabel: L10n.string("eval.results")
                )
                Button {
                    model.exportCurrentEvalRun(csv: false)
                } label: {
                    Image(systemName: "square.and.arrow.down")
                }
                .buttonStyle(RoshiGhostIconButtonStyle())
                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                .disabled(!model.canExportCurrentEvalRun)
                .help(L10n.string("eval.exportRunJson"))
                .accessibilityLabel(L10n.string("eval.exportRunJson"))
                Button {
                    model.exportCurrentEvalRun(csv: true)
                } label: {
                    Image(systemName: "tablecells")
                }
                .buttonStyle(RoshiGhostIconButtonStyle())
                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                .disabled(!model.canExportCurrentEvalRun)
                .help(L10n.string("eval.exportMetricsCsv"))
                .accessibilityLabel(L10n.string("eval.exportMetricsCsv"))
            }

            ScrollView {
                if resultsPane == .compare {
                    evalCompare
                } else {
                    if resultRunners.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L10n.string("eval.emptyResultsTitle")).font(.callout.weight(.medium))
                            Text(L10n.string("eval.emptyResultsDescription"))
                                .font(.caption)
                                .roshiMuted()
                        }
                    }
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 320), alignment: .top)], spacing: 12
                    ) {
                        ForEach(resultRunners) { runner in
                            resultCard(runner)
                        }
                    }
                }
                if resultsPane == .results, let judge = model.judgeResult {
                    if let error = judge.error {
                        Text(error).foregroundStyle(RoshiTheme.destructive(colorScheme))
                    } else if let winner = judge.winnerRunnerId {
                        Text(
                            L10n.string(
                                "eval.winnerLine",
                                [
                                    "label": model.evalRunners.first { $0.id == winner }?.label ?? winner
                                ]))
                    }
                }
            }
            .roshiScroll()
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var compareTabLabel: String {
        let title = L10n.string("eval.compare")
        return model.evalCompareIds.isEmpty ? title : "\(title) \(model.evalCompareIds.count)"
    }

    private var runnersTabLabel: String {
        let title = L10n.string("eval.runners")
        return model.evalRunners.isEmpty ? title : "\(title) \(model.evalRunners.count)"
    }

    private var systemTabLabel: String {
        let title = L10n.string("request.systemPrompt")
        return model.evalComposer.snapshot.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? title : "\(title) •"
    }

    private var headersTabLabel: String {
        let title = L10n.string("request.headers")
        let hasCustom = model.evalComposer.snapshot.customHeaders.contains {
            !$0.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return hasCustom ? "\(title) •" : title
    }

    private var judgeTabLabel: String {
        let title = L10n.string("eval.judge")
        return model.judgeConfig.enabled ? "\(title) •" : title
    }

    private var composerSectionBinding: Binding<ComposerSection> {
        Binding(
            get: {
                switch setupTab {
                case .system: .system
                case .headers: .headers
                case .parameters: .parameters
                default: .messages
                }
            },
            set: { section in
                switch section {
                case .messages: setupTab = .messages
                case .system: setupTab = .system
                case .headers: setupTab = .headers
                case .parameters: setupTab = .parameters
                }
            })
    }

    private func fieldLabel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.4)
                .textCase(.uppercase)
                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
            content()
        }
    }

    private var resultRunners: [EvalRunner] {
        model.evalResultRunners.isEmpty ? model.evalRunners : model.evalResultRunners
    }

    private var runnerModels: [ProviderModel] {
        model.providers.providers.first { $0.id == runnerProviderId }?.models ?? []
    }

    private var judgeModels: [ProviderModel] {
        let providerId = model.judgeConfig.runner?.providerId ?? runnerProviderId
        return model.providers.providers.first { $0.id == providerId }?.models ?? []
    }

    private var runnerProviderName: String {
        model.providers.providers.first { $0.id == runnerProviderId }?.name
            ?? L10n.string("request.provider")
    }

    private var runnerModelName: String {
        guard let item = runnerModels.first(where: { $0.id == runnerModelId }) else {
            return runnerModels.isEmpty
                ? L10n.string("request.noModelsAvailable") : L10n.string("request.model")
        }
        return item.displayName.isEmpty ? item.id : item.displayName
    }

    private var judgeProviderName: String {
        let providerId = model.judgeConfig.runner?.providerId ?? runnerProviderId
        return model.providers.providers.first { $0.id == providerId }?.name
            ?? L10n.string("eval.judgeProvider")
    }

    private var judgeModelName: String {
        let modelId = model.judgeConfig.runner?.modelId ?? ""
        guard let item = judgeModels.first(where: { $0.id == modelId }) else {
            return judgeModels.isEmpty
                ? L10n.string("request.noModelsAvailable") : L10n.string("eval.judgeModel")
        }
        return item.displayName.isEmpty ? item.id : item.displayName
    }

    private func seedRunnerSelection() {
        if runnerProviderId.isEmpty {
            runnerProviderId = model.providers.selectedProviderId ?? model.providers.providers.first?.id ?? ""
        }
        if runnerModelId.isEmpty || !runnerModels.contains(where: { $0.id == runnerModelId }) {
            let preferred = model.providers.selectedModelId
            if let preferred, runnerModels.contains(where: { $0.id == preferred }) {
                runnerModelId = preferred
            } else {
                runnerModelId = runnerModels.first?.id ?? ""
            }
        }
        if model.judgeConfig.runner == nil, let providerId = model.providers.selectedProviderId,
            let modelId = model.providers.selectedModelId
        {
            model.judgeConfig.runner = JudgeRunnerSelection(providerId: providerId, modelId: modelId)
        }
    }

    private func resultCard(_ runner: EvalRunner) -> some View {
        let result = model.evalResults[runner.id]
        let status = result?.status ?? .pending
        let isWinner = model.judgeResult?.winnerRunnerId == runner.id
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Text(statusLabel(status))
                    .font(.system(size: 11, weight: .semibold))
                    .textCase(.uppercase)
                    .tracking(0.4)
                    .foregroundStyle(
                        status == .pending ? RoshiTheme.mutedForeground(colorScheme) : statusColor(status)
                    )
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        status == .pending
                            ? RoshiTheme.muted(colorScheme) : statusColor(status).opacity(0.15),
                        in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                    )
                Text(runner.label)
                    .font(.system(size: 12, design: .monospaced))
                    .lineLimit(1)
                if isWinner {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(RoshiTheme.rating)
                        .accessibilityLabel(L10n.string("eval.judgeWinner"))
                        .help(L10n.string("eval.judgeWinner"))
                }
                Spacer(minLength: 8)
                Toggle(
                    L10n.string("eval.compare"),
                    isOn: Binding(
                        get: { model.evalCompareIds.contains(runner.id) },
                        set: { _ in model.toggleEvalCompare(runner.id) })
                )
                .toggleStyle(RoshiCheckboxToggleStyle())
                .fixedSize(horizontal: true, vertical: false)
                Button(L10n.string("common.remove")) {
                    model.evalRunners.removeAll { $0.id == runner.id }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                .disabled(model.evalRunning)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            RoshiHairline()
            VStack(alignment: .leading, spacing: 4) {
                if result?.status == .partial, let warning = result?.warning ?? result?.error {
                    Text(warning).font(.caption).foregroundStyle(RoshiTheme.warning(colorScheme))
                }
                ScrollView {
                    if (result?.content ?? "").isEmpty, result?.error == nil {
                        Text(L10n.string("eval.waitingForResponse"))
                            .font(.system(size: 12))
                            .italic()
                            .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text(result?.content ?? "")
                            .font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .roshiScroll()
                .frame(maxHeight: 220)
                if let error = result?.error, result?.status != .partial {
                    Text(error).font(.caption).foregroundStyle(RoshiTheme.destructive(colorScheme))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            RoshiHairline()
            VStack(alignment: .leading, spacing: 8) {
                if let metrics = result?.metrics {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 78), alignment: .leading)], alignment: .leading,
                        spacing: 6
                    ) {
                        metricChip(
                            "eval.metricDuration", metrics.durationMs.map(durationMetric) ?? "—",
                            "eval.titleDuration")
                        metricChip("eval.metricTtft", metrics.ttftMs.map(durationMetric) ?? "—", "eval.titleTtft")
                        metricChip(
                            "eval.metricThroughput", metrics.tokensPerSec.map(tokensPerSecondMetric) ?? "—",
                            "eval.titleThroughput")
                        metricChip(
                            "eval.metricPrompt", metrics.promptTokens.map(formatCount) ?? "—",
                            "eval.titlePromptTokens")
                        metricChip(
                            "eval.metricCompletion", metrics.completionTokens.map(formatCount) ?? "—",
                            "eval.titleCompletionTokens")
                        metricChip("eval.metricCost", formatCostUsd(metrics.costUsd), "eval.titleCost")
                        metricChip(
                            "eval.metricChars", metrics.responseChars.map(formatCount) ?? "—", "eval.titleChars")
                        metricChip("eval.metricFinish", metrics.finishReason ?? "—", "eval.titleFinish")
                    }
                }
                HStack(spacing: 2) {
                    ForEach(1...5, id: \.self) { rating in
                        Button {
                            model.updateEvalResult(runner.id) {
                                $0.rating = $0.rating == rating ? nil : rating
                            }
                        } label: {
                            Image(systemName: (result?.rating ?? 0) >= rating ? "star.fill" : "star")
                                .font(.system(size: 12))
                                .foregroundStyle(
                                    (result?.rating ?? 0) >= rating
                                        ? RoshiTheme.rating : RoshiTheme.mutedForeground(colorScheme).opacity(0.7)
                                )
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.string("eval.rateOutOfFive", ["value": String(rating)]))
                        .help(L10n.string("eval.rateOutOfFive", ["value": String(rating)]))
                    }
                    Rectangle()
                        .fill(RoshiTheme.border(colorScheme).opacity(0.7))
                        .frame(width: 1, height: 12)
                        .padding(.horizontal, 4)
                    Button {
                        model.updateEvalResult(runner.id) { $0.thumbs = $0.thumbs == .up ? nil : .up }
                    } label: {
                        Image(systemName: result?.thumbs == .up ? "hand.thumbsup.fill" : "hand.thumbsup")
                            .font(.system(size: 12))
                            .foregroundStyle(
                                result?.thumbs == .up
                                    ? RoshiTheme.success(colorScheme) : RoshiTheme.mutedForeground(colorScheme)
                            )
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.string("eval.thumbsUp"))
                    .help(L10n.string("eval.thumbsUp"))
                    Button {
                        model.updateEvalResult(runner.id) { $0.thumbs = $0.thumbs == .down ? nil : .down }
                    } label: {
                        Image(systemName: result?.thumbs == .down ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                            .font(.system(size: 12))
                            .foregroundStyle(
                                result?.thumbs == .down
                                    ? RoshiTheme.destructive(colorScheme)
                                    : RoshiTheme.mutedForeground(colorScheme)
                            )
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.string("eval.thumbsDown"))
                    .help(L10n.string("eval.thumbsDown"))
                    Spacer(minLength: 8)
                    let words = L10n.countWords(result?.content ?? "", language: model.language.language)
                    Text(
                        L10n.string(
                            words == 1 ? "eval.wordCountSingular" : "eval.wordCount", ["count": String(words)])
                    )
                    .font(.system(size: 11))
                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                    .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            if let score = model.judgeResult?.scores[runner.id] {
                RoshiHairline()
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.string("eval.judge"))
                        .font(.system(size: 11, weight: .medium))
                        .textCase(.uppercase)
                        .tracking(0.4)
                        .foregroundStyle(RoshiTheme.mutedForeground(colorScheme).opacity(0.7))
                    HStack(spacing: 4) {
                        scoreCell(L10n.string("eval.scoreHelpful"), score.helpfulness)
                        scoreCell(L10n.string("eval.scoreAccurate"), score.accuracy)
                        scoreCell(L10n.string("eval.scoreClear"), score.clarity)
                        scoreCell(L10n.string("eval.scoreOverall"), score.overall, bold: true)
                    }
                    if !score.rationale.isEmpty {
                        Text(score.rationale)
                            .font(.system(size: 12))
                            .italic()
                            .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)
        .background(
            RoshiTheme.card(colorScheme),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(
                    isWinner ? RoshiTheme.rating.opacity(0.6) : RoshiTheme.border(colorScheme),
                    lineWidth: 1
                )
        }
    }

    private func scoreCell(_ label: String, _ value: Double, bold: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 9))
                .textCase(.uppercase)
                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme).opacity(0.7))
            Text(String(format: "%.1f", value))
                .font(.system(size: 11, weight: bold ? .semibold : .regular))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoshiTheme.muted(colorScheme).opacity(0.3),
            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(RoshiTheme.border(colorScheme).opacity(0.6), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var evalCompare: some View {
        if model.evalCompareIds.count == 2,
            let first = resultRunners.first(where: { $0.id == model.evalCompareIds[0] }),
            let second = resultRunners.first(where: { $0.id == model.evalCompareIds[1] }),
            let left = model.evalResults[first.id], let right = model.evalResults[second.id]
        {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("\(first.label) \(L10n.string("history.vs")) \(second.label)").font(.headline)
                    Spacer()
                    Button(L10n.string("eval.clear")) { model.evalCompareIds = [] }
                        .buttonStyle(RoshiQuietButtonStyle())
                }
                Text(L10n.string("eval.sideBySideMetrics")).font(.caption).roshiMuted()
                Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 4) {
                    GridRow {
                        Text(L10n.string("eval.metric")).frame(maxWidth: .infinity, alignment: .leading)
                        Text(first.label)
                        Text(second.label)
                    }
                    .font(.caption)
                    .roshiMuted()
                    compareMetric(
                        "eval.metricDuration", durationLabel(left.metrics.durationMs),
                        durationLabel(right.metrics.durationMs))
                    compareMetric(
                        "eval.metricTtft", durationLabel(left.metrics.ttftMs), durationLabel(right.metrics.ttftMs))
                    compareMetric(
                        "eval.metricTokensPerSec", numberLabel(left.metrics.tokensPerSec, decimals: 2),
                        numberLabel(right.metrics.tokensPerSec, decimals: 2))
                    compareMetric(
                        "eval.metricPromptTokens", intLabel(left.metrics.promptTokens),
                        intLabel(right.metrics.promptTokens))
                    compareMetric(
                        "eval.metricCompletionTokens", intLabel(left.metrics.completionTokens),
                        intLabel(right.metrics.completionTokens))
                    compareMetric(
                        "eval.metricCostUsd", numberLabel(left.metrics.costUsd, decimals: 5),
                        numberLabel(right.metrics.costUsd, decimals: 5))
                    compareMetric(
                        "eval.metricChars", intLabel(left.metrics.responseChars), intLabel(right.metrics.responseChars))
                }
                Text(
                    L10n.string(
                        "eval.jaccardSimilarity",
                        ["value": String(format: "%.1f%%", jaccardSimilarity(left.content, right.content) * 100)])
                )
                .font(.caption)
                .roshiMuted()
                Text(L10n.string("eval.differences")).font(.caption).roshiMuted()
                DiffTextView(segments: diffWords(left.content, right.content))
            }
            .padding(.top, 8)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(
                    model.evalCompareIds.isEmpty
                        ? L10n.string("eval.selectTwoResults") : L10n.string("eval.selectOneMoreResult")
                )
                Text(
                    model.evalCompareIds.isEmpty
                        ? L10n.string("eval.compareHint") : L10n.string("eval.compareHintMore")
                )
            }
            .font(.caption)
            .roshiMuted()
        }
    }

    private func metricChip(_ label: String, _ value: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(L10n.string(label)).font(.caption2).roshiMuted()
            Text(value).font(.caption2.monospaced())
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .help(L10n.string(title))
        .accessibilityElement(children: .combine)
        .accessibilityHint(L10n.string(title))
    }

    private func compareMetric(_ key: String, _ left: String, _ right: String) -> some View {
        GridRow {
            Text(L10n.string(key)).frame(maxWidth: .infinity, alignment: .leading)
            Text(left)
            Text(right)
        }
        .font(.caption.monospaced())
    }

    private func durationMetric(_ value: Double) -> String {
        if value >= 10_000 {
            return L10n.string("eval.durationSeconds", ["value": String(format: "%.1f", value / 1000)])
        }
        return L10n.string("eval.durationMilliseconds", ["value": String(Int(value))])
    }

    private func tokensPerSecondMetric(_ value: Double) -> String {
        let formatted = value >= 100 ? String(format: "%.0f", value) : String(format: "%.1f", value)
        return L10n.string("eval.tokensPerSecond", ["value": formatted])
    }

    private func durationLabel(_ value: Double?) -> String {
        guard let value else { return "—" }
        return L10n.string("eval.durationMilliseconds", ["value": String(Int(value.rounded()))])
    }

    private func numberLabel(_ value: Double?, decimals: Int) -> String {
        guard let value else { return "—" }
        return String(format: "%.\(decimals)f", value)
    }

    private func intLabel(_ value: Int?) -> String {
        value.map(String.init) ?? "—"
    }

    private func statusLabel(_ status: EvalRunStatus?) -> String {
        switch status {
        case .success: L10n.string("eval.statusSuccess")
        case .streaming: L10n.string("eval.statusStreaming")
        case .pending: L10n.string("eval.statusPending")
        case .cancelled: L10n.string("eval.statusCancelled")
        case .partial: L10n.string("eval.statusPartial")
        case .error: L10n.string("eval.statusError")
        case nil: ""
        }
    }

    private func statusColor(_ status: EvalRunStatus?) -> Color {
        switch status {
        case .success: Color(red: 0.13, green: 0.55, blue: 0.33)
        case .streaming: Color(red: 0.20, green: 0.45, blue: 0.85)
        case .cancelled, .partial: RoshiTheme.warning(colorScheme)
        case .error: RoshiTheme.destructive(colorScheme)
        case .pending, nil: RoshiTheme.mutedForeground(colorScheme)
        }
    }

    private var judgeProviderBinding: Binding<String> {
        Binding(
            get: { model.judgeConfig.runner?.providerId ?? runnerProviderId },
            set: { providerId in
                let models = model.providers.providers.first { $0.id == providerId }?.models ?? []
                let modelId = models.first?.id ?? ""
                model.judgeConfig.runner =
                    modelId.isEmpty ? nil : JudgeRunnerSelection(providerId: providerId, modelId: modelId)
            })
    }

    private var judgeModelBinding: Binding<String> {
        Binding(
            get: { model.judgeConfig.runner?.modelId ?? "" },
            set: { modelId in
                let providerId = model.judgeConfig.runner?.providerId ?? runnerProviderId
                guard !providerId.isEmpty else { return }
                model.judgeConfig.runner = JudgeRunnerSelection(providerId: providerId, modelId: modelId)
            })
    }
}
