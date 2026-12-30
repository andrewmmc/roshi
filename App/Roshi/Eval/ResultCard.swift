import RoshiKit
import SwiftUI

/// One runner's status, reply, metrics, ratings, and judge scores.
struct ResultCard: View {
    var model: AppModel
    var runner: EvalRunner
    var result: EvalRunResult

    private static let titleStyle = TextStyle.small.mono

    private var isWinner: Bool { model.judgeResult?.winnerRunnerId == runner.id }

    var body: some View {
        VStack(spacing: 0) {
            header.hairlineBelow(Palette.border.opacity(0.6))
            ScrollArea {
                reply
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
            footer.hairlineAbove(Palette.border.opacity(0.6))
        }
        .padding(1)
        .surface(Palette.card, border: Palette.border.opacity(0.7))
        .overlay {
            if isWinner {
                RoundedRectangle(cornerRadius: Radius.large + 1)
                    .strokeBorder(Palette.rating.opacity(0.6))
                    .padding(-1)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            ResultStatusBadge(status: result.status)
            HStack(spacing: 8) {
                Text(runner.label)
                    .textStyle(Self.titleStyle, Palette.foreground)
                    .lineLimit(1)
                    .frame(maxWidth: Self.titleStyle.width(of: runner.label), alignment: .leading)
                    .help(runner.label)
                if isWinner {
                    IconView(.trophy)
                        .foregroundStyle(Palette.rating)
                        .help(L10n.string("eval.judgeWinner"))
                        .accessibilityLabel(L10n.string("eval.judgeWinner"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Checkbox(
                isOn: Binding(
                    get: { model.evalCompareIds.contains(runner.id) }, set: { _ in model.toggleEvalCompare(runner.id) }),
                title: L10n.string("eval.compare"), spacing: 4,
                accessibilityLabel: "\(L10n.string("eval.compare")) \(runner.label)"
            )
            .fixedSize()
            Button {
                model.evalRunners.removeAll { $0.id == runner.id }
            } label: {
                LineText(L10n.string("common.remove"), .small)
            }
            .buttonStyle(HoverTextButtonStyle())
            .disabled(model.evalRunning)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var reply: some View {
        if let error = result.error, result.status != .partial {
            Text(error).textStyle(.small.mono, Palette.destructive)
        } else if result.content.isEmpty {
            Text(L10n.string("eval.waitingForResponse")).italic().textStyle(.small, Palette.mutedForeground)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if result.status == .partial, let message = result.warning ?? result.error {
                    Text(message).textStyle(.small.medium, Palette.warningText)
                }
                Text(result.content).textStyle(.small.mono.relaxed, Palette.foreground)
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            ResultMetrics(metrics: result.metrics)
            HStack(spacing: 8) {
                RatingControl(rating: rating, thumbs: thumbs)
                Spacer(minLength: 0)
                Text(wordCount).textStyle(.caption, Palette.mutedForeground).lineLimit(1)
            }
            if let score = model.judgeResult?.scores[runner.id] { JudgeScoreView(score: score) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var rating: Binding<Int?> {
        Binding(get: { result.rating }, set: { value in model.updateEvalResult(runner.id) { $0.rating = value } })
    }

    private var thumbs: Binding<Thumbs?> {
        Binding(get: { result.thumbs }, set: { value in model.updateEvalResult(runner.id) { $0.thumbs = value } })
    }

    private var wordCount: String {
        let count = L10n.countWords(result.content, language: model.language.language)
        return L10n.string(count == 1 ? "eval.wordCountSingular" : "eval.wordCount", ["count": String(count)])
    }
}

private struct HoverTextButtonStyle: ButtonStyle {
    @SwiftUI.Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isHovered ? Palette.foreground : Palette.mutedForeground)
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.4)
            .onHover { isHovered = $0 && isEnabled }
    }
}

private struct ResultStatusBadge: View {
    var status: EvalRunStatus

    var body: some View {
        LineText(title.uppercased(), .caption.semibold.tracking(em: 0.025))
            .foregroundStyle(text)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(fill, in: RoundedRectangle(cornerRadius: 4))
    }

    private var title: String {
        switch status {
        case .success: L10n.string("eval.statusSuccess")
        case .streaming: L10n.string("eval.statusStreaming")
        case .pending: L10n.string("eval.statusPending")
        case .cancelled: L10n.string("eval.statusCancelled")
        case .partial: L10n.string("eval.statusPartial")
        case .error: L10n.string("eval.statusError")
        }
    }

    private var text: Color {
        switch status {
        case .success: Palette.insertedText
        case .streaming: Palette.token(Tailwind.blue700, Tailwind.blue300)
        case .pending: Palette.mutedForeground
        case .cancelled: Palette.token(Tailwind.yellow700, Tailwind.yellow300)
        case .partial: Palette.warningText
        case .error: Palette.destructive
        }
    }

    private var fill: Color {
        switch status {
        case .success: Palette.insertedFill
        case .streaming: Color(Tailwind.blue500).opacity(0.15)
        case .pending: Palette.muted
        case .cancelled: Color(Tailwind.yellow500).opacity(0.15)
        case .partial: Palette.warningTint.opacity(0.15)
        case .error: Palette.destructive.opacity(0.15)
        }
    }
}

private struct ResultMetrics: View {
    var metrics: EvalMetrics

    var body: some View {
        FlowLayout(spacing: 6) {
            chip("eval.metricDuration", metrics.durationMs.map(duration), "eval.titleDuration")
            chip("eval.metricTtft", metrics.ttftMs.map(duration), "eval.titleTtft")
            chip("eval.metricThroughput", metrics.tokensPerSec.map(throughput), "eval.titleThroughput")
            chip("eval.metricPrompt", metrics.promptTokens.map(formatCount), "eval.titlePromptTokens")
            chip("eval.metricCompletion", metrics.completionTokens.map(formatCount), "eval.titleCompletionTokens")
            chip("eval.metricCost", formatCostUsd(metrics.costUsd), "eval.titleCost")
            chip("eval.metricChars", metrics.responseChars.map(formatCount), "eval.titleChars")
            chip("eval.metricFinish", metrics.finishReason, "eval.titleFinish")
        }
    }

    private func chip(_ label: String, _ value: String?, _ title: String) -> some View {
        MetricTile(
            label: L10n.string(label), value: value ?? "—",
            labelStyle: MetricTile.labelStyle.semibold.tracking(em: 0.05),
            valueStyle: .caption.mono, padding: EdgeInsets(top: 5, leading: 9, bottom: 5, trailing: 9)
        )
        .help(L10n.string(title))
        .accessibilityHint(L10n.string(title))
    }

    private func duration(_ value: Double) -> String {
        value >= 10_000
            ? L10n.string("eval.durationSeconds", ["value": String(format: "%.1f", value / 1000)])
            : L10n.string("eval.durationMilliseconds", ["value": String(Int(value))])
    }

    private func throughput(_ value: Double) -> String {
        L10n.string("eval.tokensPerSecond", ["value": String(format: value >= 100 ? "%.0f" : "%.1f", value)])
    }
}

/// A bordered tile with a tiny uppercase label over a value.
private struct MetricTile: View {
    var label: String
    var value: String
    var labelStyle: TextStyle = Self.labelStyle
    var valueStyle: TextStyle
    var padding: EdgeInsets
    var fills = false

    static let labelStyle = TextStyle(size: 9, lineHeight: 12.857)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LineText(label.uppercased(), labelStyle).foregroundStyle(Palette.mutedForeground.opacity(0.7))
            LineText(value, valueStyle).foregroundStyle(Palette.foreground)
        }
        .frame(maxWidth: fills ? .infinity : nil, alignment: .leading)
        .padding(padding)
        .surface(Palette.muted.opacity(0.3), border: Palette.border.opacity(0.6), radius: 4)
        .accessibilityElement(children: .combine)
    }
}

/// Five stars and a thumbs vote. Choosing the current value again clears it.
private struct RatingControl: View {
    @Binding var rating: Int?
    @Binding var thumbs: Thumbs?

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) { ForEach(1...5, id: \.self) { star($0) } }
            Rectangle().fill(Palette.border.opacity(0.7)).frame(width: 1, height: 12)
            thumb(.up, .thumbsUp, tint: Palette.success, label: "eval.thumbsUp")
            thumb(
                .down, .thumbsDown, tint: Palette.token(Tailwind.red600, Tailwind.red400), label: "eval.thumbsDown")
        }
    }

    private func star(_ value: Int) -> some View {
        let isActive = value <= (rating ?? 0)
        return Button {
            rating = rating == value ? nil : value
        } label: {
            IconView(isActive ? .starFilled : .star)
                .foregroundStyle(isActive ? Palette.rating : Palette.mutedForeground.opacity(0.6))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.string("eval.rateOutOfFive", ["value": String(value)]))
        .accessibilityAddTraits(rating == value ? .isSelected : [])
    }

    private func thumb(_ value: Thumbs, _ icon: Icon, tint: Color, label: String) -> some View {
        let isSelected = thumbs == value
        return IconButton(
            icon: icon, iconSize: 14, tint: isSelected ? tint : Palette.mutedForeground,
            hoverTint: isSelected ? tint : Palette.mutedForeground, tooltip: L10n.string(label)
        ) { thumbs = isSelected ? nil : value }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct JudgeScoreView: View {
    var score: JudgeCriterionScore

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.string("eval.judge"))
                .textCase(.uppercase)
                .textStyle(.label, Palette.mutedForeground.opacity(0.7))
            HStack(spacing: 4) {
                tile("eval.scoreHelpful", score.helpfulness)
                tile("eval.scoreAccurate", score.accuracy)
                tile("eval.scoreClear", score.clarity)
                tile("eval.scoreOverall", score.overall, isEmphasized: true)
            }
            if !score.rationale.isEmpty {
                Text(score.rationale)
                    .italic()
                    .textStyle(.small, Palette.mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hairlineAbove(Palette.border.opacity(0.6))
    }

    private func tile(_ label: String, _ value: Double, isEmphasized: Bool = false) -> some View {
        MetricTile(
            label: L10n.string(label), value: String(format: "%.1f", value),
            valueStyle: isEmphasized ? .small.mono.semibold : .small.mono,
            padding: EdgeInsets(top: 3, leading: 7, bottom: 3, trailing: 7), fills: true)
    }
}
