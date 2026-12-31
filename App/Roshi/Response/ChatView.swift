import RoshiKit
import SwiftUI

/// The sent messages, then the reply with any warnings or errors.
struct ChatView: View {
    var model: AppModel
    @SwiftUI.Environment(ScrollObserver.self) private var scroller
    @State private var isFollowing = true

    private static let followDistance: CGFloat = 48

    var body: some View {
        let transcript = model.chatTranscript
        VStack(spacing: 8) {
            if !transcript.systemPrompt.isEmpty {
                ChatRow(label: MessageRole.system.title) {
                    ChatBubble(text: transcript.systemPrompt, role: .system)
                }
            }
            ForEach(Array(transcript.messages.enumerated()), id: \.offset) { _, message in
                ChatRow(label: message.role.title) {
                    ChatBubble(text: message.content, role: message.role, attachments: message.attachments ?? [])
                }
            }
            if !model.response.compatibilityWarnings.isEmpty { warnings }
            if transcript.showLoading {
                ChatRow(label: MessageRole.assistant.title) {
                    Spinner(size: 16)
                        .foregroundStyle(Palette.mutedForeground)
                        .chatBubble(Palette.muted.opacity(0.4))
                }
            }
            if !transcript.assistantContent.isEmpty { reply(transcript.assistantContent) }
            if transcript.interrupted {
                ChatNotice(
                    tone: .warning, title: L10n.string("response.responseInterrupted"),
                    detail: model.response.errorDetail, payload: model.response.rawResponse)
            } else if let error = model.response.error {
                ChatNotice(
                    tone: .error, title: error, detail: model.response.errorDetail,
                    payload: model.response.rawResponse)
            }
        }
        .padding(16)
        .onChange(of: scroller.offset) { _, _ in
            isFollowing = scroller.distanceFromBottom <= Self.followDistance
        }
        .onChange(of: scroller.contentHeight) { _, _ in
            if model.response.isLoading, isFollowing { scroller.scrollToBottom() }
        }
    }

    private var warnings: some View {
        ChatNotice(
            tone: .warning, title: L10n.string("response.warnings"), bullets: model.response.compatibilityWarnings)
    }

    private func reply(_ content: String) -> some View {
        ChatRow(label: MessageRole.assistant.title) {
            Group {
                if model.response.isStreaming {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(content)
                            .textStyle(.body.lineHeight(MarkdownView.lineHeight), Palette.proseText)
                            .textSelection(.enabled)
                        StreamingIndicator()
                    }
                } else {
                    MarkdownView(text: content)
                }
            }
            .chatBubble(Palette.muted.opacity(0.4))
            .overlay(alignment: .topTrailing) {
                if !model.response.isStreaming { CopyButton(text: content, shortcut: "⌥C").padding(4) }
            }
        }
    }
}

private struct ChatRow<Content: View>: View {
    var label: String
    var tint = Palette.mutedForeground
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // A label wider than its column keeps its start in view, like overflowing text on the web.
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                Text(label).textCase(.uppercase).textStyle(.label, tint).fixedSize()
            }
            .frame(width: 56, alignment: .leading)
            .padding(.top, 6)
            content
        }
        .accessibilityElement(children: .contain)
    }
}

private struct ChatBubble: View {
    var text: String
    var role: MessageRole
    var attachments: [MessageAttachment] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !text.isEmpty {
                Text(text)
                    .italic(role == .system)
                    .textStyle(.body, role == .system ? Palette.mutedForeground : Palette.foreground)
                    .textSelection(.enabled)
            }
            if !attachments.isEmpty {
                FlowLayout(spacing: 6) { ForEach(attachments) { AttachmentChip(attachment: $0) } }
            }
        }
        .chatBubble(Palette.muted.opacity(role == .assistant ? 0.4 : 0.3))
        .overlay(alignment: .topTrailing) {
            if role == .user, !text.isEmpty { CopyButton(text: text).padding(4) }
        }
    }
}

/// A warning or error row with optional details and the raw payload.
private struct ChatNotice: View {
    enum Tone { case warning, error }

    var tone: Tone
    var title: String
    var detail: String?
    var bullets: [String] = []
    var payload: JSONValue?
    @State private var payloadHeight: CGFloat = 0

    var body: some View {
        ChatRow(label: tone == .warning ? "warn" : "err", tint: tone == .warning ? Palette.warning : text) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).textStyle(.body.medium)
                ForEach(bullets, id: \.self) { bullet in
                    HStack(alignment: .top, spacing: 0) {
                        Text(verbatim: "•").textStyle(.body).frame(width: 16)
                        Text(bullet).textStyle(.body)
                    }
                }
                if let detail { Text(detail).textStyle(.small.mono).opacity(tone == .error ? 0.9 : 1) }
                if let payload { payloadView(payload) }
            }
            .textSelection(.enabled)
            .foregroundStyle(text)
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface(tint.opacity(tone == .warning ? 0.1 : 0.05), border: tint.opacity(tone == .warning ? 0.2 : 0.15))
        }
    }

    private func payloadView(_ payload: JSONValue) -> some View {
        ScrollArea {
            Text(payload.prettyPrinted())
                .textStyle(.caption.mono)
                .opacity(tone == .error ? 0.8 : 1)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .readingFrame { payloadHeight = $0.height }
        }
        .frame(height: min(payloadHeight, 192))
        .background(tint.opacity(0.05), in: RoundedRectangle(cornerRadius: 4))
        .padding(.top, 4)
    }

    private var tint: Color { tone == .warning ? Palette.warningTint : Palette.destructive }

    private var text: Color {
        tone == .warning ? Palette.token(Tailwind.amber900, Tailwind.amber100) : Palette.destructive
    }
}

private struct StreamingIndicator: View {
    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBouncing = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .frame(width: 6, height: 6)
                    .offset(y: isBouncing ? 0 : -1.5)
                    .animation(
                        reduceMotion
                            ? nil : .easeInOut(duration: 0.5).repeatForever().delay(Double(index) * 0.15),
                        value: isBouncing)
            }
        }
        .foregroundStyle(Palette.mutedForeground)
        .frame(height: MarkdownView.lineHeight)
        .onAppear { isBouncing = true }
        .accessibilityElement()
        .accessibilityLabel(L10n.string("response.streamingAria"))
    }
}

extension View {
    fileprivate func chatBubble(_ fill: Color) -> some View {
        padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: Radius.large))
    }
}
