import RoshiKit
import SwiftUI

/// Provider headers, then the request's own headers.
struct RequestHeaderEditor: View {
    var model: AppModel

    var body: some View {
        let providerHeaders = model.providerHeaders
        VStack(alignment: .leading, spacing: 8) {
            if !providerHeaders.isEmpty {
                HeaderSectionLabel(L10n.string("request.fromProvider"))
                ForEach(providerHeaders, id: \.key) { header in
                    HStack(spacing: 8) {
                        field(header.key, L10n.string("request.providerHeaderName", ["key": header.key]))
                        field(header.value, L10n.string("request.providerHeaderValue", ["key": header.key]))
                        IconView(.lock).foregroundStyle(Palette.mutedForeground).frame(width: 28, height: 28)
                    }
                }
                HeaderSectionLabel(L10n.string("request.customLabel")).padding(.top, 8)
            }
            CustomHeaderRows(composer: model.composer, addTitle: L10n.string("request.addHeader"))
        }
    }

    private func field(_ value: String, _ label: String) -> some View {
        TextInput(
            placeholder: "", text: .constant(value), style: .regular.mono, height: 28, accessibilityLabel: label
        )
        .disabled(true)
    }
}

struct EvalHeaderEditor: View {
    var composer: ComposerStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HeaderSectionLabel(L10n.string("eval.customHeadersLabel"))
            CustomHeaderRows(composer: composer, addTitle: L10n.string("eval.addHeader"))
        }
    }
}

private struct HeaderSectionLabel: View {
    var title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).textCase(.uppercase).textStyle(.label, Palette.mutedForeground)
    }
}

private struct CustomHeaderRows: View {
    @Bindable var composer: ComposerStore
    var addTitle: String

    var body: some View {
        ForEach($composer.snapshot.customHeaders) { $header in
            HStack(spacing: 8) {
                TextInput(
                    placeholder: L10n.string("request.headerName"), text: $header.key, style: .regular.mono, height: 28,
                    accessibilityLabel: L10n.string("request.customHeaderName"))
                TextInput(
                    placeholder: L10n.string("request.headerValue"), text: $header.value, style: .regular.mono,
                    height: 28, accessibilityLabel: L10n.string("request.customHeaderValue"))
                IconButton(
                    icon: .trash, hoverTint: Palette.destructive, tooltip: L10n.string("request.removeHeader")
                ) { composer.snapshot.customHeaders.removeAll { $0.id == header.id } }
                .disabled(composer.snapshot.customHeaders.count <= 1)
            }
        }
        Button {
            composer.snapshot.customHeaders.append(HeaderEntry())
        } label: {
            ActionLabel(addTitle, icon: .plus)
        }
        .buttonStyle(ActionButtonStyle(variant: .outline, size: .small))
    }
}

extension AppModel {
    /// Headers the selected provider adds on its own, with secrets masked.
    fileprivate var providerHeaders: [(key: String, value: String)] {
        guard let provider = providers.selectedProvider else { return [] }
        return adapter(for: provider, model: providers.selectedModelId)
            .buildRequestHeaders(provider, customHeaders: provider.customHeaders)
            .entries
            .map { ($0.key, maskComposerHeaderValue($0.key, $0.value, apiKey: provider.apiKey)) }
    }
}
