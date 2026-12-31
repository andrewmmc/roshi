import RoshiKit
import SwiftUI

/// The bottom half of the Request view.
struct ResponsePanel: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                LineTabs(
                    selection: $model.responseTab, options: Self.tabs, accessibilityLabel: L10n.string("response.views")
                )
                // The web list scrolls sideways, which cuts the underline to one pixel here.
                .frame(height: 32)
                .clipped()
                Spacer(minLength: 0)
                ResponseSummary(model: model).fixedSize()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .hairlineBelow(Palette.border.opacity(0.7))
            content.padding(.top, 8).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var content: some View {
        let hasContent =
            model.response.response != nil || model.response.error != nil || model.response.isStreaming
            || model.response.isLoading
        switch model.responseTab {
        case .code: CodeInspector(model: model)
        case _ where !hasContent: ResponseEmptyState(model: model)
        case .chat: ScrollArea { ChatView(model: model) }
        case .raw: BodyInspector(model: model)
        case .headers: HeadersInspector(model: model)
        }
    }

    private static var tabs: [TabOption<ResponseTab>] {
        [
            TabOption(value: .chat, title: L10n.string("response.chat")),
            TabOption(value: .raw, title: L10n.string("response.body")),
            TabOption(value: .headers, title: L10n.string("response.headers")),
            TabOption(value: .code, title: L10n.string("response.code")),
        ]
    }
}

/// Status, HTTP code, latency, and tokens at the right of the response header.
private struct ResponseSummary: View {
    var model: AppModel

    private enum Phase {
        case sending, streaming, interrupted, failed, complete

        var title: String {
            switch self {
            case .sending: L10n.string("response.sending")
            case .streaming: L10n.string("response.streaming")
            case .interrupted: L10n.string("response.interrupted")
            case .failed: L10n.string("response.error")
            case .complete: L10n.string("response.complete")
            }
        }

        var text: Color {
            switch self {
            case .sending, .streaming: Palette.token(Tailwind.blue700, Tailwind.blue300)
            case .interrupted: Palette.warningText
            case .failed: Palette.token(Tailwind.red700, Tailwind.red300)
            case .complete: Palette.token(Tailwind.emerald700, Tailwind.emerald300)
            }
        }

        var fill: Color {
            switch self {
            case .sending, .streaming: Color(Tailwind.blue500).opacity(0.1)
            case .interrupted: Color(Tailwind.amber500).opacity(0.1)
            case .failed: Color(Tailwind.red500).opacity(0.1)
            case .complete: Color(Tailwind.emerald500).opacity(0.1)
            }
        }
    }

    var body: some View {
        let response = model.response
        let phase = phase
        HStack(spacing: 6) {
            if let phase { pill(phase) }
            if !response.isLoading, let status = response.statusCode {
                LineText(L10n.string("response.httpBadge", ["status": String(status)]), Self.style.medium)
                    .foregroundStyle(statusColor(status, phase))
                    .accessibilityLabel(L10n.string("response.httpStatus", ["status": String(status)]))
            }
            Group {
                if !response.isLoading, let duration = response.durationMs {
                    LineText(L10n.string("response.latencyValue", ["duration": String(duration)]), Self.style)
                        .accessibilityLabel(L10n.string("response.latency", ["duration": String(duration)]))
                }
                if let tokens = response.response?.usage?.totalTokens {
                    LineText(
                        L10n.string(
                            tokens == 1 ? "response.tokensSingular" : "response.tokens",
                            ["count": formatCount(tokens)]), Self.style)
                }
            }
            .foregroundStyle(Palette.mutedForeground)
            .help(details)
            if !response.isLoading, response.statusCode != nil {
                IconButton(
                    icon: .download, tooltip: L10n.string("response.exportRequestResponse"),
                    action: model.exportCurrentRequest)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.string("response.details"))
    }

    private static let style = TextStyle.caption.lineHeight(16.5).mono

    private func pill(_ phase: Phase) -> some View {
        HStack(spacing: 6) {
            Circle().frame(width: 6, height: 6)
            LineText(phase.title, .caption.lineHeight(16.5).medium)
        }
        .foregroundStyle(phase.text)
        .padding(.horizontal, 8)
        .frame(height: 20)
        .background(phase.fill, in: Capsule())
    }

    private var phase: Phase? {
        let response = model.response
        if response.isLoading { return response.isStreaming ? .streaming : .sending }
        if model.chatTranscript.interrupted { return .interrupted }
        if response.error != nil || (response.statusCode ?? 0) >= 400 { return .failed }
        return response.response == nil ? nil : .complete
    }

    private func statusColor(_ status: Int, _ phase: Phase?) -> Color {
        if phase == .interrupted { return Palette.warning }
        return (200..<300).contains(status)
            ? Palette.token(Tailwind.emerald600, Tailwind.emerald400) : Palette.token(Tailwind.red600, Tailwind.red400)
    }

    /// Time to first token, throughput, and cost, on hover so the header keeps its original width.
    private var details: String {
        let usage = model.response.response?.usage
        let throughput = tokensPerSecond(
            completionTokens: usage?.completionTokens, durationMs: model.response.durationMs.map(Double.init),
            ttftMs: model.response.ttftMs.map(Double.init))
        let cost = estimateCostUsd(
            pricing: model.providers.selectedModel?.pricing, promptTokens: usage?.promptTokens,
            completionTokens: usage?.completionTokens)
        return [
            model.response.ttftMs.map { "\(L10n.string("eval.metricTtft")) \($0) ms" },
            throughput.map { String(format: "%.1f tok/s", $0) },
            cost.map { formatCostUsd($0) },
        ].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Points at the next setup step until a request has been sent.
private struct ResponseEmptyState: View {
    var model: AppModel

    var body: some View {
        let provider = model.providers.selectedProvider
        let hasProviders = !model.providers.providers.isEmpty
        let needsKey = !hasProviders || provider?.apiKey.isBlank == true
        let needsModel = provider?.models.isEmpty == true
        let name = provider?.name ?? L10n.string("common.unknown")
        EmptyState(
            icon: needsKey ? .server : needsModel ? .boxes : .message,
            title: !hasProviders
                ? L10n.string("onboarding.emptyNoProviders")
                : needsKey
                    ? L10n.string("onboarding.emptyNeedsApiKey", ["name": name])
                    : needsModel
                        ? L10n.string("onboarding.emptyNeedsModel", ["name": name])
                        : L10n.string("onboarding.emptyWriteMessage")
        ) {
            if needsKey {
                action("onboarding.actionAddApiKey", .server) {
                    model.ui.openProviderSettings(providerId: provider?.id, focusApiKey: true)
                }
            }
            if needsModel {
                action("onboarding.actionPickModel", .boxes) { model.ui.openModelMarket(providerId: provider?.id) }
            }
        }
    }

    private func action(_ title: String, _ icon: Icon, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            ActionLabel(L10n.string(title), icon: icon, spacing: 4)
        }
        .buttonStyle(ActionButtonStyle(variant: .outline, size: .small))
    }
}

extension AppModel {
    var chatTranscript: ChatTranscript {
        buildChatTranscript(
            sentRequest: response.sentRequest, response: response.response,
            streamingContent: response.streamingContent, isStreaming: response.isStreaming,
            isLoading: response.isLoading, rawResponse: response.rawResponse)
    }
}
