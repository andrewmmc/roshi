import RoshiKit
import SwiftUI

/// Text differences and metrics for the two selected results.
struct EvalCompareView: View {
    var model: AppModel

    private typealias Side = (label: String, result: EvalRunResult)

    var body: some View {
        if let (first, second) = pair {
            VStack(spacing: 0) {
                header(first, second)
                HStack(spacing: 0) {
                    ScrollArea {
                        VStack(alignment: .leading, spacing: 4) {
                            title("eval.differences")
                            DiffText(segments: diffWords(first.result.content, second.result.content))
                        }
                        .padding(12)
                    }
                    Hairline(axis: .vertical, color: Palette.border.opacity(0.6))
                    ScrollArea {
                        VStack(alignment: .leading, spacing: 4) {
                            title("eval.sideBySideMetrics")
                            CompareTable(first: first, second: second)
                        }
                        .padding(12)
                    }
                }
            }
        } else {
            let isStarted = !model.evalCompareIds.isEmpty
            EmptyState(
                icon: .gitCompare,
                title: L10n.string(isStarted ? "eval.selectOneMoreResult" : "eval.selectTwoResults"),
                description: L10n.string(isStarted ? "eval.compareHintMore" : "eval.compareHint"))
        }
    }

    private var pair: (Side, Side)? {
        let sides = model.evalCompareIds.compactMap { id -> Side? in
            guard let runner = model.evalRecordRunners.first(where: { $0.id == id }),
                let result = model.evalResults[id]
            else { return nil }
            return (runner.label, result)
        }
        return sides.count == 2 ? (sides[0], sides[1]) : nil
    }

    private func header(_ first: Side, _ second: Side) -> some View {
        let similarity = jaccardSimilarity(first.result.content, second.result.content)
        return HStack(spacing: 8) {
            HStack(spacing: 12) {
                (Text(first.label).font(TextStyle.small.mono.medium.font)
                    + Text(verbatim: " \(L10n.string("eval.vs")) ").foregroundStyle(Palette.mutedForeground)
                    + Text(second.label).font(TextStyle.small.mono.medium.font))
                    .textStyle(.small.medium, Palette.foreground)
                Text(
                    L10n.string(
                        "eval.jaccardSimilarity", ["value": String(format: "%.1f%%", similarity * 100)])
                )
                .textStyle(.caption.medium, Palette.mutedForeground)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Button {
                model.evalCompareIds = []
            } label: {
                ActionLabel(L10n.string("eval.clear"), icon: .close, spacing: 8)
            }
            .buttonStyle(ActionButtonStyle(variant: .ghost, size: .small, foreground: Palette.mutedForeground))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .hairlineBelow(Palette.border.opacity(0.6))
    }

    private func title(_ key: String) -> some View {
        Text(L10n.string(key))
            .textCase(.uppercase)
            .textStyle(.caption.semibold.tracking(em: 0.05), Palette.mutedForeground)
    }
}

private struct CompareTable: View {
    var first: (label: String, result: EvalRunResult)
    var second: (label: String, result: EvalRunResult)

    var body: some View {
        let (a, b) = (first.result.metrics, second.result.metrics)
        Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 0) {
            GridRow {
                Text(L10n.string("eval.metric")).frame(maxWidth: .infinity, alignment: .leading)
                Text(first.label)
                Text(second.label)
            }
            .textStyle(.caption, Palette.mutedForeground)
            row("eval.metricDuration", duration(a.durationMs), duration(b.durationMs))
            row("eval.metricTtft", duration(a.ttftMs), duration(b.ttftMs))
            row("eval.metricTokensPerSec", number(a.tokensPerSec, "%.2f"), number(b.tokensPerSec, "%.2f"))
            row("eval.metricPromptTokens", count(a.promptTokens), count(b.promptTokens))
            row("eval.metricCompletionTokens", count(a.completionTokens), count(b.completionTokens))
            row("eval.metricCostUsd", number(a.costUsd, "%.5f"), number(b.costUsd, "%.5f"))
            row("eval.metricChars", count(a.responseChars), count(b.responseChars))
        }
    }

    @ViewBuilder
    private func row(_ label: String, _ first: String, _ second: String) -> some View {
        Hairline(color: Palette.border.opacity(0.4))
        GridRow {
            Text(L10n.string(label))
            Text(first)
            Text(second)
        }
        .textStyle(.caption.mono, Palette.foreground)
        .padding(.vertical, 2)
        .gridColumnAlignment(.trailing)
    }

    private func duration(_ value: Double?) -> String {
        value.map { L10n.string("eval.durationMilliseconds", ["value": String(Int($0.rounded()))]) } ?? "—"
    }

    private func number(_ value: Double?, _ format: String) -> String {
        value.map { String(format: format, $0) } ?? "—"
    }

    private func count(_ value: Int?) -> String { value.map(String.init) ?? "—" }
}
