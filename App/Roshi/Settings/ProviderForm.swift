import RoshiKit
import SwiftUI

struct ProviderForm: View {
    @Binding var draft: ProviderDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                TextField(
                    "common.name", text: $draft.name, placeholder: L10n.string("providers.namePlaceholder"))
                Field(label: L10n.string("providers.type")) {
                    select("providers.type", $draft.type, Self.types)
                }
            }
            .disabled(draft.isBuiltIn)
            Field(label: L10n.string("providers.apiKey"), hint: L10n.string("providers.apiKeyStoredLocally")) {
                PasswordInput(
                    placeholder: "sk-...", text: $draft.apiKey, autoFocus: draft.focusesAPIKey,
                    accessibilityLabel: L10n.string("providers.apiKey"))
            }
            TextField("providers.baseUrl", text: $draft.baseUrl, placeholder: "https://api.openai.com/v1")
            AdvancedCard(isOpen: $draft.showsAdvanced) { advanced }
            if !draft.isBuiltIn { ProviderModelRows(models: $draft.models) }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    @ViewBuilder
    private var advanced: some View {
        let usesResponses = draft.providerProtocol == .openAIResponses
        if draft.type == .openAICompatible {
            Field(label: L10n.string("providers.protocol"), hint: protocolHint) {
                select("providers.protocol", $draft.providerProtocol, Self.protocols).disabled(draft.isBuiltIn)
            }
        }
        HStack(alignment: .top, spacing: 12) {
            Field(label: L10n.string("providers.authType")) {
                select("providers.authType", $draft.authType, Self.authTypes).disabled(draft.isBuiltIn)
                    .fixedSize()
            }
            if draft.authType == .apiKeyHeader {
                TextField("providers.headerName", text: $draft.authHeaderName, placeholder: "x-api-key")
            } else {
                Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
            }
        }
        ProviderHeaderRows(headers: $draft.headers)
        if !usesResponses {
            TextField("providers.chatEndpoint", text: $draft.chatEndpoint, placeholder: "/chat/completions")
        }
        if draft.type == .openAICompatible, usesResponses || draft.providerProtocol == .openAIChatCompletions {
            TextField("providers.responsesEndpoint", text: $draft.responsesEndpoint, placeholder: "/responses")
        }
    }

    private var protocolHint: String? {
        switch draft.providerProtocol {
        case .openAIChatCompletions: L10n.string("providers.protocolOpenaiHint")
        case .openAIResponses: L10n.string("providers.protocolResponsesHint")
        default: nil
        }
    }

    private func select<Value: Hashable>(
        _ label: String, _ selection: Binding<Value>, _ options: [(value: Value, key: String)]
    ) -> some View {
        SelectField(
            selection: selection, options: options.map { ($0.value, L10n.string($0.key)) }, textStyle: .regular,
            accessibilityLabel: L10n.string(label))
    }

    private static let types: [(value: ProviderType, key: String)] = [
        (.openAICompatible, "providers.typeOpenaiCompatible"),
        (.anthropic, "providers.typeAnthropic"),
        (.googleGemini, "providers.typeGoogleGemini"),
    ]

    private static let protocols: [(value: ProviderProtocol, key: String)] = [
        (.openAICompatibleChat, "providers.protocolChatCompletions"),
        (.openAIChatCompletions, "providers.protocolChatCompletionsOpenai"),
        (.openAIResponses, "providers.protocolResponsesApi"),
    ]

    private static let authTypes: [(value: ProviderAuthType, key: String)] = [
        (.bearer, "providers.authBearerToken"),
        (.apiKeyHeader, "providers.authApiKeyHeader"),
        (.queryParam, "providers.authQueryParameter"),
        (.none, "providers.authNone"),
    ]

    /// A labelled text input.
    private struct TextField: View {
        var label: String
        @Binding var text: String
        var placeholder: String

        init(_ labelKey: String, text: Binding<String>, placeholder: String) {
            label = L10n.string(labelKey)
            _text = text
            self.placeholder = placeholder
        }

        var body: some View {
            Field(label: label) { TextInput(placeholder: placeholder, text: $text, accessibilityLabel: label) }
        }
    }
}

/// The collapsible group for protocol, auth, headers, and endpoints.
private struct AdvancedCard<Content: View>: View {
    @Binding var isOpen: Bool
    @ViewBuilder var content: Content
    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 0) {
            Button {
                isOpen.toggle()
            } label: {
                HStack(spacing: 8) {
                    IconView(.sliders).foregroundStyle(Palette.mutedForeground)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L10n.string("providers.advancedSettings"))
                            .textStyle(.body.medium, Palette.foreground)
                        Text(L10n.string("providers.advancedSettingsDescription"))
                            .textStyle(.caption, Palette.mutedForeground)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    IconView(.chevronDown)
                        .foregroundStyle(Palette.mutedForeground)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .background(Palette.muted.opacity(isHovered ? 0.3 : 0))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .accessibilityValue(isOpen ? "1" : "0")
            if isOpen {
                VStack(alignment: .leading, spacing: 16) { content }
                    .padding(12)
                    .hairlineAbove(Palette.border.opacity(0.7))
            }
        }
        .padding(1)
        .surface(Palette.muted.opacity(0.1), border: Palette.border.opacity(0.7))
    }
}

private struct ProviderHeaderRows: View {
    @Binding var headers: [HeaderEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.string("providers.customHeaders")).textStyle(.small.medium.solid, Palette.foreground)
            ForEach($headers) { $header in
                HStack(spacing: 8) {
                    TextInput(
                        placeholder: "x-custom-header", text: $header.key, style: .regular.mono,
                        accessibilityLabel: L10n.string("request.customHeaderName"))
                    TextInput(
                        placeholder: "header-value", text: $header.value, style: .regular.mono,
                        accessibilityLabel: L10n.string("request.customHeaderValue"))
                    IconButton(
                        icon: .trash, size: 32, hoverTint: Palette.destructive,
                        tooltip: L10n.string("request.removeHeader")
                    ) { headers.removeAll { $0.id == header.id } }
                }
            }
            Button {
                headers.append(HeaderEntry())
            } label: {
                ActionLabel(L10n.string("request.addHeader"), icon: .plus)
            }
            .buttonStyle(ActionButtonStyle(variant: .outline, size: .small))
        }
    }
}

private struct ProviderModelRows: View {
    @Binding var models: [ProviderDraft.Model]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.string("providers.models")).textStyle(.small.medium.solid, Palette.foreground)
            ForEach($models) { $model in
                let number = String((models.firstIndex { $0.id == model.id } ?? 0) + 1)
                HStack(spacing: 8) {
                    TextInput(
                        placeholder: "model-id", text: $model.modelId,
                        accessibilityLabel: L10n.string("providers.modelId", ["index": number]))
                    TextInput(
                        placeholder: L10n.string("providers.displayName"), text: $model.displayName,
                        accessibilityLabel: L10n.string("providers.modelDisplayName", ["index": number]))
                    if models.count > 1 {
                        IconButton(
                            icon: .trash, tint: Palette.foreground, tooltip: L10n.string("providers.removeModel")
                        ) { models.removeAll { $0.id == model.id } }
                    }
                }
            }
            Button {
                models.append(ProviderDraft.Model())
            } label: {
                ActionLabel(L10n.string("providers.addModel"), icon: .plus)
            }
            .buttonStyle(ActionButtonStyle(variant: .outline, size: .small))
        }
    }
}
