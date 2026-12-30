import RoshiKit
import SwiftUI

enum InspectorSide: Hashable {
    case response, request

    var title: String { L10n.string(self == .response ? "response.title" : "response.request") }

    static var tabs: [TabOption<Self>] { [Self.response, .request].map { TabOption(value: $0, title: $0.title) } }
}

/// Sub-tabs at left and icon actions at right, above the inspected content.
private struct InspectorBar<Leading: View, Actions: View>: View {
    @ViewBuilder var leading: Leading
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) { leading }
            Spacer(minLength: 0)
            actions
        }
        .padding(.horizontal, 16)
        .frame(height: 32)
        .padding(.vertical, 8)
    }
}

struct BodyInspector: View {
    var model: AppModel
    @State private var side = InspectorSide.response

    var body: some View {
        let response = model.response
        let value = side == .response ? response.rawResponse : response.rawRequest
        let json = value?.prettyPrinted() ?? ""
        VStack(spacing: 0) {
            InspectorBar {
                LineTabs(selection: $side, options: InspectorSide.tabs)
            } actions: {
                if side == .request {
                    let curl = rawRequestCurlCommand(
                        url: response.requestUrl, headers: response.requestHeaders, body: response.rawRequest)
                    CopyButton(text: curl ?? "", label: "cURL")
                }
                IconButton(
                    icon: .download,
                    tooltip: L10n.string(
                        side == .response ? "response.exportRawResponseJson" : "response.exportRawRequestJson")
                ) {
                    model.export(
                        rawJSONExportFile(
                            value, type: side == .response ? .rawResponse : .rawRequest,
                            providers: model.providers.providers))
                }
                .disabled(value == nil)
                CopyButton(text: json)
            }
            ScrollArea {
                VStack(spacing: 0) {
                    if side == .request, let url = redactUrlQueryParams(response.requestUrl) { urlRow(url) }
                    if json.isEmpty {
                        EmptyState(
                            title: L10n.string("response.noDataAvailable", ["label": side.title]), isCompact: true)
                    } else {
                        JSONText(json: json)
                    }
                }
            }
            .id(side)
        }
    }

    private func urlRow(_ url: String) -> some View {
        HStack(spacing: 8) {
            (Text(verbatim: "POST ").foregroundStyle(Palette.mutedForeground) + Text(url))
                .textStyle(.body.mono, Palette.foreground)
                .textSelection(.enabled)
            Spacer(minLength: 0)
            CopyButton(text: url)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .hairlineBelow()
    }
}

/// JSON with syntax colors, or plain text when it is too large to color quickly.
private struct JSONText: View {
    var json: String

    var body: some View {
        if let tokens {
            Text(highlighted(tokens))
                .textStyle(.body.mono)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text(L10n.string("common.highlightingDisabled"))
                    .textStyle(.small, Palette.mutedForeground)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hairlineBelow()
                ScrollView(.horizontal) {
                    Text(json)
                        .textStyle(.body.mono, Palette.foreground)
                        .textSelection(.enabled)
                        .fixedSize()
                        .padding(16)
                }
                .scrollIndicators(.never)
            }
        }
    }

    private var tokens: [JsonToken]? {
        guard json.count <= jsonHighlightMaxChars else { return nil }
        let result = tokenizeJsonWithLimit(json, maxTokens: jsonHighlightMaxTokens)
        return result.truncated ? nil : result.tokens
    }

    private func highlighted(_ tokens: [JsonToken]) -> AttributedString {
        tokens.reduce(into: AttributedString()) { result, token in
            var part = AttributedString(token.value)
            part.foregroundColor =
                switch token.type {
                case .key: Palette.jsonKey
                case .string: Palette.jsonString
                case .number: Palette.jsonNumber
                case .boolean, .null: Palette.jsonLiteral
                case .punctuation: Palette.mutedForeground
                }
            result += part
        }
    }
}

struct HeadersInspector: View {
    var model: AppModel
    @State private var side = InspectorSide.response

    var body: some View {
        let response = model.response
        VStack(spacing: 0) {
            InspectorBar {
                LineTabs(selection: $side, options: InspectorSide.tabs)
            } actions: {
                IconButton(icon: .download, tooltip: L10n.string("response.exportHeaders")) {
                    model.export(
                        headersExportFile(
                            HeadersExport(
                                requestUrl: response.requestUrl, requestHeaders: response.requestHeaders,
                                responseHeaders: response.responseHeaders),
                            providers: model.providers.providers))
                }
                .disabled(
                    response.requestHeaders?.entries.isEmpty != false
                        && response.responseHeaders?.entries.isEmpty != false)
            }
            ScrollArea { HeadersTable(rows: rows) }.id(side)
        }
    }

    private var rows: [(key: String, value: String)] {
        switch side {
        case .response: (model.response.responseHeaders?.entries ?? []).map { ($0.key, $0.value) }
        case .request:
            (model.response.requestHeaders?.entries ?? []).map {
                ($0.key, maskHeaderValueForDisplay($0.key, $0.value))
            }
        }
    }
}

private struct HeadersTable: View {
    var rows: [(key: String, value: String)]
    @State private var width: CGFloat = 0

    var body: some View {
        if rows.isEmpty {
            EmptyState(title: L10n.string("response.noHeaders"), isCompact: true)
        } else {
            VStack(spacing: 0) {
                row {
                    Text(L10n.string("common.name")).textStyle(.small.medium.mono, Palette.mutedForeground)
                } value: {
                    Text(L10n.string("common.value")).textStyle(.small.medium.mono, Palette.mutedForeground)
                }
                .hairlineBelow()
                ForEach(rows.indices, id: \.self) { index in
                    row {
                        cell(rows[index].key, "common.name", rows[index].key, Palette.mutedForeground)
                    } value: {
                        cell(rows[index].value, "common.value", rows[index].key, Palette.foreground)
                    }
                    .hairlineBelow(index == rows.count - 1 ? .clear : Palette.border.opacity(0.75))
                }
            }
            .readingFrame { width = $0.width }
        }
    }

    private func row(@ViewBuilder name: () -> some View, @ViewBuilder value: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 0) {
            name()
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .frame(width: width / 3, alignment: .leading)
            value()
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func cell(_ text: String, _ column: String, _ header: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Text(text).textStyle(.body.mono, color).textSelection(.enabled)
            Spacer(minLength: 0)
            CopyButton(
                text: text, label: "\(L10n.string("common.copyToClipboard")) \(L10n.string(column)) \(header)")
        }
    }
}

struct CodeInspector: View {
    @Bindable var model: AppModel

    var body: some View {
        switch model.codeGeneration() {
        case .unavailable(let title, let detail): EmptyState(icon: .code, title: title, description: detail)
        case .snippet(let snippet):
            VStack(spacing: 0) {
                InspectorBar {
                    LineTabs(selection: $model.codeLanguage, options: Self.languages)
                    streamToggle
                } actions: {
                    IconButton(
                        icon: .download, tooltip: L10n.string("response.exportCodeSnippet"),
                        action: model.exportGeneratedCode)
                    CopyButton(text: snippet)
                }
                ScrollArea {
                    ScrollView(.horizontal) {
                        Text(snippet)
                            .textStyle(.small.mono.lineHeight(21.125), Palette.foreground)
                            .textSelection(.enabled)
                            .fixedSize()
                            .padding(16)
                    }
                    .scrollIndicators(.never)
                }
            }
        }
    }

    private var streamToggle: some View {
        let isStreaming = model.codeStreamOverride ?? model.workspaceComposer.snapshot.stream
        return Button(L10n.string(isStreaming ? "response.streamMode" : "response.syncMode")) {
            model.codeStreamOverride = !isStreaming
        }
        .buttonStyle(
            ActionButtonStyle(
                variant: .outline, size: .extraSmall,
                foreground: isStreaming ? Palette.accentForeground : Palette.mutedForeground,
                isSelected: isStreaming)
        )
        .accessibilityAddTraits(isStreaming ? .isSelected : [])
    }

    private static let languages = [
        TabOption(value: CodeLanguage.python, title: "Python"),
        TabOption(value: CodeLanguage.node, title: "Node.js"),
    ]
}
