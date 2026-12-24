import RoshiKit
import SwiftUI

private enum EvalResultsPane: Hashable {
    case results, compare
}

struct EvalView: View {
    @Bindable var model: AppModel
    @State private var runnerProviderId = ""
    @State private var runnerModelId = ""
    @State private var resultsPane: EvalResultsPane = .results

    var body: some View {
        HSplitView {
            ComposerView(model: model, composer: model.evalComposer)
                .frame(minWidth: 280)
            VStack(alignment: .leading, spacing: 8) {
                if model.providers.providers.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.string("eval.noProvidersTitle"))
                            .font(.callout.weight(.medium))
                        Button(L10n.string("eval.addApiKey")) {
                            model.ui.openProviderSettings(providerId: nil, focusApiKey: true)
                        }
                    }
                } else {
                    Text(L10n.string("eval.runners")).font(.headline)
                    Text(L10n.string("eval.runnersHint"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(alignment: .bottom) {
                        Picker(L10n.string("request.provider"), selection: $runnerProviderId) {
                            ForEach(sortProvidersByName(model.providers.providers)) { provider in
                                Text(provider.name).tag(provider.id)
                            }
                        }
                        .frame(minWidth: 120, maxWidth: 180)
                        .disabled(model.evalRunning)
                        Picker(L10n.string("request.model"), selection: $runnerModelId) {
                            if runnerModels.isEmpty {
                                Text(L10n.string("request.noModelsAvailable"))
                            }
                            ForEach(runnerModels) { item in
                                Text(item.displayName.isEmpty ? item.id : item.displayName).tag(item.id)
                            }
                        }
                        .frame(minWidth: 140, maxWidth: .infinity)
                        .disabled(model.evalRunning)
                        Menu {
                            Button(L10n.string("request.addProvider")) {
                                model.ui.setSettingsOpen(true, page: .providers)
                            }
                            Button(L10n.string("request.browseModels")) {
                                model.ui.openModelMarket(
                                    providerId: runnerProviderId.isEmpty ? nil : runnerProviderId)
                            }
                            .disabled(runnerProviderId.isEmpty)
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .disabled(model.evalRunning)
                        Spacer(minLength: 0)
                    }
                }
                HStack {
                    Button(L10n.string("eval.addRunner")) {
                        model.addEvalRunner(providerId: runnerProviderId, modelId: runnerModelId)
                    }
                    .disabled(runnerProviderId.isEmpty || runnerModelId.isEmpty || model.evalRunning)
                    if model.evalRunning || model.evalJudging {
                        Button(L10n.string("eval.stopAll")) { model.cancelEval() }
                    } else {
                        Button(L10n.string("eval.runEval")) { model.runEval() }
                            .disabled(model.evalRunners.isEmpty)
                            .help(model.evalRunners.isEmpty ? L10n.string("eval.addRunnerHint") : "")
                    }
                    if model.evalJudging {
                        Text(L10n.string("eval.judging")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Button(L10n.string("eval.exportRunJson")) { model.exportCurrentEvalRun(csv: false) }
                        .disabled(!model.canExportCurrentEvalRun)
                    Button(L10n.string("eval.exportMetricsCsv")) { model.exportCurrentEvalRun(csv: true) }
                        .disabled(!model.canExportCurrentEvalRun)
                }
                if let evalError = model.evalError {
                    Text(evalError).font(.caption).foregroundStyle(.red)
                }
                if model.evalRunners.isEmpty {
                    Text(L10n.string("eval.noRunnersHint"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                List {
                    ForEach(model.evalRunners) { runner in
                        HStack {
                            Text(runner.label)
                            Spacer()
                            Button(L10n.string("common.remove")) {
                                model.evalRunners.removeAll { $0.id == runner.id }
                            }
                            .disabled(model.evalRunning)
                        }
                    }
                }
                .frame(maxHeight: 140)

                Text(L10n.string("eval.judge")).font(.headline)
                Text(L10n.string("eval.judgeDescription"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Toggle(L10n.string("eval.enableJudge"), isOn: $model.judgeConfig.enabled)
                        .disabled(model.evalRunning)
                    Text(L10n.string("eval.judgeHint"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if model.judgeConfig.enabled {
                    HStack(alignment: .bottom) {
                        Picker(L10n.string("eval.judgeProvider"), selection: judgeProviderBinding) {
                            ForEach(sortProvidersByName(model.providers.providers)) { provider in
                                Text(provider.name).tag(provider.id)
                            }
                        }
                        .frame(minWidth: 120, maxWidth: 180)
                        .disabled(model.evalRunning)
                        Picker(L10n.string("eval.judgeModel"), selection: judgeModelBinding) {
                            if judgeModels.isEmpty {
                                Text(L10n.string("request.noModelsAvailable"))
                            }
                            ForEach(judgeModels) { item in
                                Text(item.displayName.isEmpty ? item.id : item.displayName).tag(item.id)
                            }
                        }
                        .frame(minWidth: 140, maxWidth: .infinity)
                        .disabled(model.evalRunning)
                    }
                    Text(L10n.string("eval.rubric")).font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: $model.judgeConfig.rubric)
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
                        .disabled(model.evalRunning)
                }

                Picker("", selection: $resultsPane) {
                    Text(L10n.string("eval.results")).tag(EvalResultsPane.results)
                    Text(compareTabLabel).tag(EvalResultsPane.compare)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                ScrollView {
                    if resultsPane == .compare {
                        evalCompare
                    } else {
                        if resultRunners.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.string("eval.emptyResultsTitle")).font(.callout.weight(.medium))
                                Text(L10n.string("eval.emptyResultsDescription"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading)], spacing: 8) {
                            ForEach(resultRunners) { runner in
                                resultCard(runner)
                            }
                        }
                    }
                    if resultsPane == .results, let judge = model.judgeResult {
                        if let error = judge.error {
                            Text(error).foregroundStyle(.red)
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
            }
            .padding(12)
            .frame(minWidth: 280, idealWidth: 420, maxWidth: .infinity, alignment: .leading)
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

    private var compareTabLabel: String {
        let title = L10n.string("eval.compare")
        return model.evalCompareIds.isEmpty ? title : "\(title) \(model.evalCompareIds.count)"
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
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(runner.label).font(.headline).lineLimit(2)
                if model.judgeResult?.winnerRunnerId == runner.id {
                    Text(L10n.string("eval.judgeWinner")).font(.caption).foregroundStyle(.yellow)
                }
            }
            Text(statusLabel(result?.status)).font(.caption).foregroundStyle(.secondary)
            if result?.status == .partial, let warning = result?.warning ?? result?.error {
                Text(warning).font(.caption).foregroundStyle(.orange)
            }
            ScrollView {
                if (result?.content ?? "").isEmpty, result?.error == nil {
                    Text(L10n.string("eval.waitingForResponse"))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(result?.content ?? "")
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxHeight: 220)
            if let error = result?.error, result?.status != .partial {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            HStack {
                ForEach(1...5, id: \.self) { rating in
                    Button {
                        model.updateEvalResult(runner.id) {
                            $0.rating = $0.rating == rating ? nil : rating
                        }
                    } label: {
                        Image(systemName: (result?.rating ?? 0) >= rating ? "star.fill" : "star")
                            .foregroundStyle((result?.rating ?? 0) >= rating ? Color.yellow : Color.secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(L10n.string("eval.rateOutOfFive", ["value": String(rating)]))
                    .help(L10n.string("eval.rateOutOfFive", ["value": String(rating)]))
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L10n.string("eval.starRating"))
            HStack {
                Button(L10n.string("eval.thumbsUp")) {
                    model.updateEvalResult(runner.id) { $0.thumbs = $0.thumbs == .up ? nil : .up }
                }
                .tint(result?.thumbs == .up ? .accentColor : .secondary)
                Button(L10n.string("eval.thumbsDown")) {
                    model.updateEvalResult(runner.id) { $0.thumbs = $0.thumbs == .down ? nil : .down }
                }
                .tint(result?.thumbs == .down ? .accentColor : .secondary)
                Toggle(
                    L10n.string("eval.compare"),
                    isOn: Binding(
                        get: { model.evalCompareIds.contains(runner.id) },
                        set: { _ in model.toggleEvalCompare(runner.id) })
                )
                .toggleStyle(.checkbox)
                Spacer(minLength: 0)
                let words = L10n.countWords(result?.content ?? "", language: model.language.language)
                Text(
                    L10n.string(
                        words == 1 ? "eval.wordCountSingular" : "eval.wordCount", ["count": String(words)])
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            if let metrics = result?.metrics {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 78), alignment: .leading)], alignment: .leading, spacing: 6
                ) {
                    if let duration = metrics.durationMs {
                        metricChip("eval.metricDuration", durationMetric(duration), "eval.titleDuration")
                    }
                    if let ttft = metrics.ttftMs {
                        metricChip("eval.metricTtft", durationMetric(ttft), "eval.titleTtft")
                    }
                    if let throughput = metrics.tokensPerSec {
                        metricChip("eval.metricThroughput", tokensPerSecondMetric(throughput), "eval.titleThroughput")
                    }
                    if let prompt = metrics.promptTokens {
                        metricChip("eval.metricPrompt", formatCount(prompt), "eval.titlePromptTokens")
                    }
                    if let completion = metrics.completionTokens {
                        metricChip("eval.metricCompletion", formatCount(completion), "eval.titleCompletionTokens")
                    }
                    if let chars = metrics.responseChars {
                        metricChip("eval.metricChars", formatCount(chars), "eval.titleChars")
                    }
                    metricChip("eval.metricCost", formatCostUsd(metrics.costUsd), "eval.titleCost")
                    metricChip("eval.metricFinish", metrics.finishReason ?? "—", "eval.titleFinish")
                }
            }
            if let score = model.judgeResult?.scores[runner.id] {
                Text(
                    [
                        "\(L10n.string("eval.scoreHelpful")) \(String(format: "%.1f", score.helpfulness))",
                        "\(L10n.string("eval.scoreAccurate")) \(String(format: "%.1f", score.accuracy))",
                        "\(L10n.string("eval.scoreClear")) \(String(format: "%.1f", score.clarity))",
                        "\(L10n.string("eval.scoreOverall")) \(String(format: "%.1f", score.overall))",
                    ].joined(separator: " · ")
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
                Text(score.rationale).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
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
                }
                Text(L10n.string("eval.sideBySideMetrics")).font(.caption).foregroundStyle(.secondary)
                Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 4) {
                    GridRow {
                        Text(L10n.string("eval.metric")).frame(maxWidth: .infinity, alignment: .leading)
                        Text(first.label)
                        Text(second.label)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
                .foregroundStyle(.secondary)
                Text(L10n.string("eval.differences")).font(.caption).foregroundStyle(.secondary)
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
            .foregroundStyle(.secondary)
        }
    }

    private func metricChip(_ label: String, _ value: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(L10n.string(label)).font(.caption2).foregroundStyle(.secondary)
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
