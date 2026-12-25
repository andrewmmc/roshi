import AppKit
import RoshiKit
import SwiftUI

private enum RawInspectorTab: String, CaseIterable {
    case response, request
}

struct ResponseView: View {
    @Bindable var model: AppModel
    @State private var rawTab: RawInspectorTab = .response

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                Picker("", selection: $model.responseTab) {
                    Text(L10n.string("response.chat")).tag(ResponseTab.chat)
                    Text(L10n.string("response.body")).tag(ResponseTab.raw)
                    Text(L10n.string("response.headers")).tag(ResponseTab.headers)
                    Text(L10n.string("response.code")).tag(ResponseTab.code)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                HStack {
                    Spacer(minLength: 0)
                    Button(L10n.string("common.copyToClipboard")) { model.copyActiveResponse() }
                    Button(L10n.string("response.exportRequestResponse")) { model.exportCurrentRequest() }
                }
            }

            if let error = model.response.error {
                Text(error).foregroundStyle(.red)
                if let detail = model.response.errorDetail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            ForEach(model.response.compatibilityWarnings, id: \.self) { warning in
                Text(warning).font(.caption).foregroundStyle(.orange)
            }

            switch model.responseTab {
            case .chat: chat
            case .raw: raw
            case .headers: headerList
            case .code: code
            }

            if model.response.statusCode != nil || model.response.durationMs != nil
                || model.response.response?.usage != nil
            {
                Text(responseMetrics)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
    }

    private var responseMetrics: String {
        let usage = model.response.response?.usage
        let duration = model.response.durationMs.map(Double.init)
        let throughput = tokensPerSecond(
            completionTokens: usage?.completionTokens, durationMs: duration,
            ttftMs: model.response.ttftMs.map(Double.init))
        let pricing = model.providers.selectedProvider?.models.first { $0.id == model.providers.selectedModelId }?
            .pricing
        return [
            model.response.statusCode.map { "HTTP \($0)" },
            duration.map { L10n.string("response.latencyValue", ["duration": String(Int($0))]) },
            model.response.ttftMs.map { "\(L10n.string("eval.metricTtft")) \($0) ms" },
            throughput.map { String(format: "%.1f tok/s", $0) },
            usage.map { "\($0.promptTokens) + \($0.completionTokens) = \($0.totalTokens)" },
            estimateCostUsd(
                pricing: pricing, promptTokens: usage?.promptTokens, completionTokens: usage?.completionTokens
            ).map { formatCostUsd($0) },
        ].compactMap { $0 }.joined(separator: " · ")
    }

    private var chat: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(model.composer.messages.enumerated()), id: \.offset) { _, message in
                    if !message.content.isEmpty {
                        Text(message.role.rawValue).font(.caption).foregroundStyle(.secondary)
                        renderedMessage(message.content)
                    }
                }
                if model.response.isStreaming || !model.response.streamingContent.isEmpty {
                    Text(model.response.streamingContent).textSelection(.enabled)
                } else if let content = model.response.response?.content, !content.isEmpty {
                    Text(L10n.string("request.assistant")).font(.caption).foregroundStyle(.secondary)
                    renderedMessage(content)
                } else if !model.response.isLoading {
                    Text(L10n.string("onboarding.emptyWriteMessage")).foregroundStyle(.secondary)
                }
                if model.response.isLoading { ProgressView() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func renderedMessage(_ content: String) -> some View {
        if model.response.isStreaming {
            Text(content).textSelection(.enabled)
        } else if let markdown = try? AttributedString(
            markdown: content,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .full))
        {
            Text(markdown).textSelection(.enabled)
        } else {
            Text(content).textSelection(.enabled)
        }
    }

    private var raw: some View {
        let requestJSON = model.response.rawRequest?.prettyPrinted() ?? ""
        let responseJSON = model.response.rawResponse?.prettyPrinted() ?? ""
        let activeJSON = rawTab == .request ? requestJSON : responseJSON
        let safeURL = redactUrlQueryParams(model.response.requestUrl) ?? ""
        let curl = rawRequestCurlCommand(
            url: model.response.requestUrl, headers: model.response.requestHeaders, body: model.response.rawRequest)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("", selection: $rawTab) {
                    Text(L10n.string("response.title")).tag(RawInspectorTab.response)
                    Text(L10n.string("response.request")).tag(RawInspectorTab.request)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Spacer(minLength: 0)
                if rawTab == .request {
                    Button("cURL") { model.copyText(curl ?? "") }
                        .disabled(curl == nil)
                        .help("cURL")
                }
                Button(
                    rawTab == .request
                        ? L10n.string("response.exportRawRequestJson") : L10n.string("response.exportRawResponseJson")
                ) {
                    let rawValue = rawTab == .request ? model.response.rawRequest : model.response.rawResponse
                    let type: ExportType = rawTab == .request ? .rawRequest : .rawResponse
                    model.export(
                        rawJSONExportFile(rawValue, type: type, providers: model.providers.providers))
                }
                .disabled(activeJSON.isEmpty)
                Button(L10n.string("common.copyToClipboard")) { model.copyText(activeJSON) }
                    .disabled(activeJSON.isEmpty)
            }
            if rawTab == .request, !safeURL.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text("POST \(safeURL)")
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                    Spacer(minLength: 0)
                    Button(L10n.string("common.copyToClipboard")) { model.copyText(safeURL) }
                }
            }
            ScrollView {
                JsonHighlightView(json: activeJSON.isEmpty ? "—" : activeJSON)
            }
        }
    }

    private var headerList: some View {
        let safeURL = redactUrlQueryParams(model.response.requestUrl) ?? ""
        let requestHeaders = redactHeaders(model.response.requestHeaders)?.entries ?? []
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Spacer(minLength: 0)
                Button(L10n.string("response.exportHeaders")) {
                    model.export(
                        headersExportFile(
                            HeadersExport(
                                requestUrl: model.response.requestUrl, requestHeaders: model.response.requestHeaders,
                                responseHeaders: model.response.responseHeaders),
                            providers: model.providers.providers))
                }
                .disabled(
                    model.response.requestUrl == nil && model.response.requestHeaders == nil
                        && model.response.responseHeaders == nil)
            }
            ScrollView {
                VStack(alignment: .leading) {
                    if !safeURL.isEmpty {
                        HStack(alignment: .firstTextBaseline) {
                            Text(safeURL).font(.caption).textSelection(.enabled)
                            Button(L10n.string("common.copyToClipboard")) { model.copyText(safeURL) }
                        }
                    }
                    ForEach(requestHeaders, id: \.key) { entry in
                        headerRow(entry)
                    }
                    Divider()
                    ForEach(model.response.responseHeaders?.entries ?? [], id: \.key) { entry in
                        headerRow(entry)
                    }
                }
            }
        }
    }

    private func headerRow(_ entry: HistoryHeaderEntry) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("\(entry.key): \(entry.value)")
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
            Spacer(minLength: 0)
            Button(L10n.string("common.copyToClipboard")) { model.copyText("\(entry.key): \(entry.value)") }
                .font(.caption)
        }
    }

    private var code: some View {
        VStack(alignment: .leading) {
            Picker("", selection: $model.codeLanguage) {
                Text("Python").tag(CodeLanguage.python)
                Text("Node").tag(CodeLanguage.node)
                Text("cURL").tag(CodeLanguage.curl)
            }
            .pickerStyle(.segmented)
            ScrollView {
                Text(model.generatedCode())
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(L10n.string("common.copyToClipboard")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model.generatedCode(), forType: .string)
            }
        }
    }
}
