import RoshiKit
import SwiftUI

struct EvalView: View {
    @Bindable var model: AppModel

    var body: some View {
        HSplitView {
            ComposerView(model: model)
                .frame(minWidth: 320)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button(L10n.string("eval.addRunner")) { model.addEvalRunner() }
                    if model.evalRunning {
                        Button(L10n.string("common.cancel")) { model.cancelEval() }
                    } else {
                        Button(L10n.string("eval.runEval")) { model.runEval() }
                            .disabled(model.evalRunners.isEmpty)
                    }
                }
                List {
                    ForEach(model.evalRunners) { runner in
                        HStack {
                            Text(runner.label)
                            Spacer()
                            Button(L10n.string("common.delete")) {
                                model.evalRunners.removeAll { $0.id == runner.id }
                            }
                        }
                    }
                }
                .frame(maxHeight: 140)

                Toggle(L10n.string("eval.judge"), isOn: $model.judgeConfig.enabled)
                if model.judgeConfig.enabled {
                    TextField(L10n.string("eval.judgeModel"), text: judgeModelBinding)
                    Text(L10n.string("eval.rubric")).font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: $model.judgeConfig.rubric)
                        .frame(minHeight: 64)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
                }

                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220))], spacing: 8) {
                        ForEach(model.evalRunners) { runner in
                            resultCard(runner)
                        }
                    }
                    evalCompare
                    if let judge = model.judgeResult {
                        if let error = judge.error {
                            Text(error).foregroundStyle(.red)
                        } else if let winner = judge.winnerRunnerId {
                            Text(L10n.string("eval.winnerLine", ["label": winner]))
                        }
                    }
                }
            }
            .padding(12)
        }
    }

    private func resultCard(_ runner: EvalRunner) -> some View {
        let result = model.evalResults[runner.id]
        return VStack(alignment: .leading, spacing: 4) {
            Text(runner.label).font(.headline)
            Text(result?.status.rawValue ?? "").font(.caption).foregroundStyle(.secondary)
            Text(result?.content ?? "").lineLimit(8).textSelection(.enabled)
            if let error = result?.error { Text(error).font(.caption).foregroundStyle(.red) }
            HStack {
                ForEach(1...5, id: \.self) { rating in
                    Button("\(rating)") {
                        model.updateEvalResult(runner.id) { $0.rating = rating }
                    }
                    .buttonStyle(.bordered)
                    .tint(result?.rating == rating ? .accentColor : .secondary)
                }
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
            }
            if let metrics = result?.metrics {
                Text(
                    [
                        metrics.durationMs.map { "\(Int($0)) ms" },
                        metrics.ttftMs.map { "\(L10n.string("eval.metricTtft")) \(Int($0)) ms" },
                        metrics.tokensPerSec.map { String(format: "%.1f tok/s", $0) },
                        metrics.promptTokens.map { "\($0) in" },
                        metrics.completionTokens.map { "\($0) out" },
                        formatCostUsd(metrics.costUsd),
                        metrics.finishReason,
                    ].compactMap { $0 }.joined(separator: " · ")
                )
                .font(.caption2)
            }
            if let score = model.judgeResult?.scores[runner.id] {
                Text(
                    "\(L10n.string("eval.judge")) \(String(format: "%.1f", score.overall)) · \(score.rationale)"
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .padding(8)
        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private var evalCompare: some View {
        if model.evalCompareIds.count == 2,
            let first = model.evalRunners.first(where: { $0.id == model.evalCompareIds[0] }),
            let second = model.evalRunners.first(where: { $0.id == model.evalCompareIds[1] }),
            let left = model.evalResults[first.id], let right = model.evalResults[second.id]
        {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(first.label) \(L10n.string("history.vs")) \(second.label)").font(.headline)
                Text(
                    L10n.string(
                        "history.similarity",
                        ["percent": String(format: "%.1f", jaccardSimilarity(left.content, right.content) * 100)])
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                DiffTextView(segments: diffWords(left.content, right.content))
            }
            .padding(.top, 8)
        } else {
            Text(
                model.evalCompareIds.isEmpty
                    ? L10n.string("eval.selectTwoResults") : L10n.string("eval.selectOneMoreResult")
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var judgeModelBinding: Binding<String> {
        Binding(
            get: { model.judgeConfig.runner?.modelId ?? model.providers.selectedModelId ?? "" },
            set: { modelId in
                guard let providerId = model.providers.selectedProviderId else { return }
                model.judgeConfig.runner = JudgeRunnerSelection(providerId: providerId, modelId: modelId)
            })
    }
}
