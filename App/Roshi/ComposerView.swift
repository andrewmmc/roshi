import RoshiKit
import SwiftUI

struct ComposerView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(L10n.string("request.systemPrompt"), text: $model.composer.snapshot.systemPrompt, axis: .vertical)
                .lineLimit(2...4)
                .textFieldStyle(.roundedBorder)

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(model.composer.messages.enumerated()), id: \.offset) { index, message in
                        messageEditor(index: index, message: message)
                    }
                    Button(L10n.string("request.addMessage")) {
                        model.composer.addMessage(NormalizedMessage(role: .user, content: ""))
                    }
                }
            }

            parameters
            headers

            HStack {
                Toggle(L10n.string("request.stream"), isOn: $model.composer.snapshot.stream)
                Text(
                    L10n.string(
                        "request.tokenEstimate",
                        [
                            "count": String(
                                estimateTokenCount(
                                    messages: model.composer.messages,
                                    systemPrompt: model.composer.snapshot.systemPrompt
                                ))
                        ])
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .help(
                    L10n.string(
                        "request.tokenEstimateDetail",
                        [
                            "count": String(
                                estimateTokenCount(
                                    messages: model.composer.messages,
                                    systemPrompt: model.composer.snapshot.systemPrompt
                                ))
                        ]))
                Spacer()
                if model.response.isLoading {
                    Button(L10n.string("common.cancel")) { model.cancelSend() }
                }
                Button(L10n.string("request.send")) { model.send() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(model.response.isLoading)
            }
        }
        .padding(12)
    }

    private func messageEditor(index: Int, message: NormalizedMessage) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Picker("", selection: roleBinding(index)) {
                    Text(L10n.string("request.user")).tag(MessageRole.user)
                    Text(L10n.string("request.assistant")).tag(MessageRole.assistant)
                    Text(L10n.string("request.system")).tag(MessageRole.system)
                }
                .frame(width: 140)
                Spacer()
                Button {
                    model.attachFile(to: index)
                } label: {
                    Image(systemName: "paperclip")
                }
                Button(role: .destructive) {
                    model.composer.removeMessage(at: index)
                } label: {
                    Image(systemName: "trash")
                }
            }
            TextEditor(text: contentBinding(index))
                .font(.body)
                .frame(minHeight: 72)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
            if let attachments = message.attachments, !attachments.isEmpty {
                ForEach(attachments) { attachment in
                    HStack {
                        Text(attachment.filename).font(.caption)
                        Button(L10n.string("common.delete")) {
                            model.composer.removeAttachment(messageIndex: index, attachmentId: attachment.id)
                        }
                    }
                }
            }
        }
    }

    private var parameters: some View {
        VStack(alignment: .leading, spacing: 6) {
            paramRow("request.temperature", enabled: .temperature, value: $model.composer.snapshot.temperature)
            HStack {
                Toggle(L10n.string("request.maxTokens"), isOn: enabledBinding(.maxTokens))
                TextField("", value: $model.composer.snapshot.maxTokens, format: .number)
                    .frame(width: 80)
                    .disabled(!model.composer.snapshot.paramEnabled.maxTokens)
            }
            paramRow("request.topP", enabled: .topP, value: $model.composer.snapshot.topP)
            HStack {
                Toggle(L10n.string("request.topK"), isOn: enabledBinding(.topK))
                TextField("", value: $model.composer.snapshot.topK, format: .number)
                    .frame(width: 80)
                    .disabled(!model.composer.snapshot.paramEnabled.topK)
            }
            paramRow(
                "request.frequencyPenalty", enabled: .frequencyPenalty, value: $model.composer.snapshot.frequencyPenalty
            )
            paramRow(
                "request.presencePenalty", enabled: .presencePenalty, value: $model.composer.snapshot.presencePenalty)
            Toggle(L10n.string("request.thinking"), isOn: $model.composer.snapshot.thinkingEnabled)
            if model.composer.snapshot.thinkingEnabled {
                TextField(
                    L10n.string("request.thinking"), value: $model.composer.snapshot.thinkingBudgetTokens,
                    format: .number)
            }
            LabeledContent(L10n.string("request.effort")) {
                TextField(L10n.string("request.effort"), text: $model.composer.snapshot.effort)
            }
            LabeledContent(L10n.string("request.reasoningMode")) {
                TextField(L10n.string("request.reasoningMode"), text: $model.composer.snapshot.reasoningMode)
            }
            LabeledContent(L10n.string("request.verbosity")) {
                TextField(L10n.string("request.verbosity"), text: $model.composer.snapshot.verbosity)
            }
        }
        .font(.callout)
    }

    private var headers: some View {
        VStack(alignment: .leading) {
            Text(L10n.string("request.headers")).font(.caption).foregroundStyle(.secondary)
            ForEach(Array(model.composer.snapshot.customHeaders.enumerated()), id: \.element.id) { index, _ in
                HStack {
                    TextField(L10n.string("request.customHeaderName"), text: headerKey(index))
                    TextField(L10n.string("request.customHeaderValue"), text: headerValue(index))
                }
            }
            Button(L10n.string("request.addHeader")) {
                model.composer.snapshot.customHeaders.append(HeaderEntry())
            }
        }
    }

    private func paramRow(_ key: String, enabled: OptionalParamKey, value: Binding<Double>) -> some View {
        HStack {
            Toggle(L10n.string(key), isOn: enabledBinding(enabled))
            Slider(value: value, in: 0...2)
                .disabled(!model.composer.snapshot.paramEnabled[enabled])
            Text(value.wrappedValue, format: .number.precision(.fractionLength(2)))
                .frame(width: 40)
        }
    }

    private func enabledBinding(_ key: OptionalParamKey) -> Binding<Bool> {
        Binding(
            get: { model.composer.snapshot.paramEnabled[key] },
            set: { model.composer.setParamEnabled(key, $0) })
    }

    private func roleBinding(_ index: Int) -> Binding<MessageRole> {
        Binding(
            get: { model.composer.messages[index].role },
            set: { role in
                var message = model.composer.messages[index]
                message.role = role
                model.composer.updateMessage(at: index, message)
            })
    }

    private func contentBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: { model.composer.messages.indices.contains(index) ? model.composer.messages[index].content : "" },
            set: { text in
                guard model.composer.messages.indices.contains(index) else { return }
                var message = model.composer.messages[index]
                message.content = text
                model.composer.updateMessage(at: index, message)
            })
    }

    private func headerKey(_ index: Int) -> Binding<String> {
        Binding(
            get: { model.composer.snapshot.customHeaders[index].key },
            set: { model.composer.snapshot.customHeaders[index].key = $0 })
    }

    private func headerValue(_ index: Int) -> Binding<String> {
        Binding(
            get: { model.composer.snapshot.customHeaders[index].value },
            set: { model.composer.snapshot.customHeaders[index].value = $0 })
    }
}
