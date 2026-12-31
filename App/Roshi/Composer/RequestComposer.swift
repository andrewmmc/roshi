import RoshiKit
import SwiftUI

enum ComposerSection: Hashable {
    case messages, system, headers, parameters
}

/// The top half of the Request view.
struct RequestComposer: View {
    @Bindable var model: AppModel
    @State private var section = ComposerSection.messages

    var body: some View {
        let composer = model.composer
        VStack(spacing: 0) {
            PanelHeader {
                LineTabs(
                    selection: $section, options: composer.sectionTabs,
                    accessibilityLabel: L10n.string("navigation.request"))
                Spacer(minLength: 0)
            }
            ScrollArea {
                Group {
                    switch section {
                    case .messages: MessageEditor(model: model, composer: composer)
                    case .system:
                        SystemPromptEditor(
                            composer: composer, placeholder: L10n.string("request.optionalSystemPrompt"),
                            accessibilityLabel: L10n.string("request.systemPrompt"))
                    case .headers: RequestHeaderEditor(model: model)
                    case .parameters: RequestParameterEditor(model: model)
                    }
                }
                .padding(16)
            }
            .id(section)
        }
        .onChange(of: composer.snapshot.scrollGeneration) { _, _ in section = .messages }
    }
}

extension ComposerStore {
    /// Tabs shared by the request and eval composers, with a dot where a hidden section has content.
    var sectionTabs: [TabOption<ComposerSection>] {
        let hasHeaders = snapshot.customHeaders.contains { !$0.key.isBlank }
        return [
            TabOption(value: .messages, title: L10n.string("request.messages")),
            TabOption(
                value: .system, title: L10n.string("request.systemPrompt"),
                badge: snapshot.systemPrompt.isBlank ? .none : .dot),
            TabOption(value: .headers, title: L10n.string("request.headers"), badge: hasHeaders ? .dot : .none),
            TabOption(value: .parameters, title: L10n.string("request.parameters")),
        ]
    }
}

struct SystemPromptEditor: View {
    @Bindable var composer: ComposerStore
    var placeholder: String
    var accessibilityLabel: String

    var body: some View {
        TextArea(
            placeholder: placeholder, text: $composer.snapshot.systemPrompt, style: .regular.mono, minHeight: 80,
            border: Palette.border.opacity(0.5), accessibilityLabel: accessibilityLabel)
    }
}
