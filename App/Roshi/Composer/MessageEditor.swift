import RoshiKit
import SwiftUI

/// The message list used by both the request and eval composers.
struct MessageEditor: View {
    var model: AppModel
    var composer: ComposerStore
    @SwiftUI.Environment(ScrollObserver.self) private var scroller
    @State private var focusGeneration = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 8) {
                ForEach(Array(composer.messages.enumerated()), id: \.offset) { index, message in
                    MessageRow(
                        model: model, composer: composer, index: index, message: message,
                        focusRequest: index == composer.messages.count - 1 ? focusGeneration : 0)
                }
            }
            Button {
                composer.addAlternatingMessage()
            } label: {
                ActionLabel(L10n.string("request.addMessage"), icon: .plus)
            }
            .buttonStyle(ActionButtonStyle(variant: .outline, size: .small))
        }
        .onChange(of: composer.snapshot.scrollGeneration) { _, _ in revealLatestMessage() }
    }

    /// Shows the end of a restored conversation and puts the cursor in its empty follow-up.
    private func revealLatestMessage() {
        DispatchQueue.main.async { scroller.scrollToBottom() }
        guard let last = composer.messages.last, last.role == .user, last.content.isEmpty,
            composer.messages.count > 1, !model.preserveTabKeyboardFocus
        else { return }
        focusGeneration += 1
    }
}

private struct MessageRow: View {
    var model: AppModel
    var composer: ComposerStore
    var index: Int
    var message: NormalizedMessage
    var focusRequest: Int
    @State private var urlDraft: String?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            SelectField(
                selection: role, options: roleOptions,
                accessibilityLabel: L10n.string("request.roleForMessage", ["index": String(index + 1)])
            )
            .frame(width: 100)
            VStack(alignment: .leading, spacing: 6) {
                TextArea(
                    placeholder: L10n.string("request.messagePlaceholder", ["role": message.role.title]),
                    text: content, style: .regular.mono, minHeight: 52, border: Palette.border.opacity(0.5),
                    accessibilityLabel: L10n.string(
                        "request.messageAria", ["role": message.role.title, "index": String(index + 1)]),
                    focusRequest: focusRequest)
                if let attachments = message.attachments, !attachments.isEmpty { chips(attachments) }
                if urlDraft != nil { urlRow }
            }
            IconMenu(label: L10n.string("request.messageOptions"), minWidth: 160, showsTooltip: true) { menu }
        }
    }

    // MARK: Menu

    @MenuBuilder private var menu: [MenuEntry] {
        let isAssistant = message.role == .assistant
        let isEmpty = message.content.isBlank && !message.hasAttachments
        MenuItem(L10n.string("request.attachFile"), icon: .paperclip, isDisabled: isAssistant) {
            model.attachFile(to: index)
        }
        MenuItem(L10n.string("request.attachUrl"), icon: .link, isDisabled: isAssistant) {
            urlDraft = urlDraft == nil ? "" : nil
        }
        MenuSeparator()
        MenuItem(L10n.string("request.clearMessage"), icon: .eraser, isDisabled: isEmpty) {
            confirm("request.clearMessageQuestion", "request.clearMessageDescription", "request.clearAction") {
                update {
                    $0.content = ""
                    $0.attachments = []
                }
            }
        }
        MenuItem(
            L10n.string("request.deleteMessage"), icon: .trash, isDestructive: true,
            isDisabled: composer.messages.count <= 1
        ) {
            if isEmpty { return composer.removeMessage(at: index) }
            confirm("request.deleteMessageQuestion", "request.deleteMessageDescription", "common.delete") {
                composer.removeMessage(at: index)
            }
        }
    }

    private func confirm(_ title: String, _ message: String, _ action: String, perform: @escaping () -> Void) {
        model.windowConfirm = WindowConfirm(
            title: L10n.string(title), message: L10n.string(message), confirmTitle: L10n.string(action),
            onConfirm: perform)
    }

    // MARK: Attachments

    private func chips(_ attachments: [MessageAttachment]) -> some View {
        FlowLayout(spacing: 6) {
            ForEach(attachments) { attachment in
                AttachmentChip(attachment: attachment) {
                    composer.removeAttachment(messageIndex: index, attachmentId: attachment.id)
                }
            }
        }
    }

    private var urlRow: some View {
        HStack(spacing: 6) {
            TextInput(
                placeholder: "https://example.com/image.png",
                text: Binding(get: { urlDraft ?? "" }, set: { urlDraft = $0 }), style: .regular.mono, autoFocus: true,
                accessibilityLabel: L10n.string("request.attachUrl"), onSubmit: attachURL
            )
            .onExitCommand { urlDraft = nil }
            Button(L10n.string("common.add"), action: attachURL)
                .buttonStyle(ActionButtonStyle(variant: .outline, size: .small))
                .disabled((urlDraft ?? "").isBlank)
            Button(L10n.string("common.cancel")) { urlDraft = nil }
                .buttonStyle(ActionButtonStyle(variant: .ghost, size: .small))
        }
    }

    private func attachURL() {
        guard let url = urlDraft, !url.isBlank else { return }
        model.attachURL(url, to: index, composer: composer)
        urlDraft = nil
    }

    // MARK: Editing

    /// System messages come from restored requests; the menu never offers that role for new ones.
    private var roleOptions: [(value: MessageRole, title: String)] {
        let roles: [MessageRole] = message.role == .system ? [.user, .assistant, .system] : [.user, .assistant]
        return roles.map { ($0, $0.title) }
    }

    private var role: Binding<MessageRole> {
        Binding(get: { message.role }, set: { role in update { $0.role = role } })
    }

    private var content: Binding<String> {
        Binding(get: { message.content }, set: { content in update { $0.content = content } })
    }

    private func update(_ change: (inout NormalizedMessage) -> Void) {
        guard composer.messages.indices.contains(index) else { return }
        var message = composer.messages[index]
        change(&message)
        composer.updateMessage(at: index, message)
    }
}

struct AttachmentChip: View {
    var attachment: MessageAttachment
    var onRemove: (() -> Void)?

    var body: some View {
        HStack(spacing: 4) {
            IconView(isImageMimeType(attachment.mimeType) ? .image : .fileText, size: 12)
            Text(attachment.filename).textStyle(.caption.mono).lineLimit(1)
            if let onRemove {
                PlainIconButton(
                    icon: .close, size: 12, iconSize: 12, hoverTint: Palette.destructive,
                    label: L10n.string("request.removeAttachment", ["name": attachment.filename]), action: onRemove)
            }
        }
        .foregroundStyle(Palette.mutedForeground)
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .surface(Palette.muted.opacity(0.4), border: Palette.border.opacity(0.4), radius: Radius.medium)
        .frame(maxWidth: 200, alignment: .leading)
        .fixedSize(horizontal: true, vertical: false)
    }
}

extension MessageRole {
    var title: String {
        switch self {
        case .user: L10n.string("request.user")
        case .assistant: L10n.string("request.assistant")
        case .system: L10n.string("request.system")
        }
    }
}
