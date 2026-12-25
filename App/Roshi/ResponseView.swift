import AppKit
import RoshiKit
import SwiftUI

private enum RawInspectorTab: String, CaseIterable {
    case response, request
}

struct ResponseView: View {
    @Bindable var model: AppModel
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @State private var rawTab: RawInspectorTab = .response
    @State private var headerTab: RawInspectorTab = .response
    @State private var followStream = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .bottom, spacing: 8) {
                    UnderlineTabs(
                        selection: $model.responseTab,
                        options: [
                            (.chat, L10n.string("response.chat")),
                            (.raw, L10n.string("response.body")),
                            (.headers, L10n.string("response.headers")),
                            (.code, L10n.string("response.code")),
                        ],
                        accessibilityLabel: L10n.string("response.chat")
                    )
                    if let status = responseStatusLabel {
                        Text(status)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(RoshiTheme.muted(colorScheme), in: Capsule())
                            .padding(.bottom, 4)
                    }
                    Button {
                        model.copyActiveResponse()
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                    }
                    .buttonStyle(RoshiGhostIconButtonStyle())
                    .help(L10n.string("common.copyToClipboard"))
                    .accessibilityLabel(L10n.string("common.copyToClipboard"))
                    .padding(.bottom, 4)
                    Button {
                        model.exportCurrentRequest()
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                            .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                    }
                    .buttonStyle(RoshiGhostIconButtonStyle())
                    .help(L10n.string("response.exportRequestResponse"))
                    .accessibilityLabel(L10n.string("response.exportRequestResponse"))
                    .padding(.bottom, 4)
                }
            }

            if chatTranscript.interrupted {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.string("response.responseInterrupted")).font(.callout.weight(.medium))
                    if let detail = model.response.errorDetail {
                        Text(detail).font(.caption).textSelection(.enabled)
                    }
                    if let raw = model.response.rawResponse {
                        Text(raw.prettyPrinted())
                            .font(.system(.caption2, design: .monospaced))
                            .textSelection(.enabled)
                            .lineLimit(8)
                    }
                }
                .foregroundStyle(RoshiTheme.warning(colorScheme))
            } else if let error = model.response.error {
                Text(error).foregroundStyle(RoshiTheme.destructive(colorScheme))
                if let detail = model.response.errorDetail { Text(detail).font(.caption).roshiMuted() }
                if let raw = model.response.rawResponse {
                    Text(raw.prettyPrinted())
                        .font(.system(.caption2, design: .monospaced))
                        .textSelection(.enabled)
                        .lineLimit(8)
                }
            }
            if !model.response.compatibilityWarnings.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.string("response.warnings")).font(.caption.weight(.semibold))
                    ForEach(model.response.compatibilityWarnings, id: \.self) { warning in
                        Text(warning).font(.caption)
                    }
                }
                .foregroundStyle(RoshiTheme.warning(colorScheme))
            }

            switch model.responseTab {
            case .chat: chat
            case .raw:
                if hasResponseContent { raw } else { responseEmptyState }
            case .headers:
                if hasResponseContent { headerList } else { responseEmptyState }
            case .code: code
            }

            if model.response.statusCode != nil || model.response.durationMs != nil
                || model.response.response?.usage != nil
            {
                Text(responseMetrics)
                    .font(.caption)
                    .roshiMuted()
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
            usage.map {
                L10n.string(
                    $0.totalTokens == 1 ? "response.tokensSingular" : "response.tokens",
                    ["count": formatCount($0.totalTokens)])
            },
            estimateCostUsd(
                pricing: pricing, promptTokens: usage?.promptTokens, completionTokens: usage?.completionTokens
            ).map { formatCostUsd($0) },
        ].compactMap { $0 }.joined(separator: " · ")
    }

    private var responseStatusLabel: String? {
        if model.response.isLoading {
            return model.response.isStreaming ? L10n.string("response.streaming") : L10n.string("response.sending")
        }
        if chatTranscript.interrupted { return L10n.string("response.interrupted") }
        if model.response.error != nil || (model.response.statusCode ?? 0) >= 400 {
            return L10n.string("response.error")
        }
        if model.response.response != nil { return L10n.string("response.complete") }
        return nil
    }

    private var chatTranscript: ChatTranscript {
        buildChatTranscript(
            sentRequest: model.response.sentRequest, response: model.response.response,
            streamingContent: model.response.streamingContent, isStreaming: model.response.isStreaming,
            isLoading: model.response.isLoading, rawResponse: model.response.rawResponse)
    }

    private var chat: some View {
        let transcript = chatTranscript
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if !transcript.systemPrompt.isEmpty {
                        Text(L10n.string("request.system")).font(.caption).roshiMuted()
                        plainMessage(transcript.systemPrompt)
                    }
                    ForEach(Array(transcript.messages.enumerated()), id: \.offset) { _, message in
                        HStack {
                            Text(roleLabel(message.role)).font(.caption).roshiMuted()
                            Spacer()
                            if message.role == .user, !message.content.isEmpty {
                                Button(L10n.string("common.copyToClipboard")) { model.copyText(message.content) }
                                    .buttonStyle(.plain)
                                    .font(.caption)
                                    .roshiMuted()
                            }
                        }
                        if !message.content.isEmpty { plainMessage(message.content) }
                        if let attachments = message.attachments, !attachments.isEmpty {
                            ForEach(attachments) { attachment in
                                Text(attachment.filename).font(.caption).roshiMuted()
                            }
                        }
                    }
                    if !transcript.assistantContent.isEmpty {
                        HStack {
                            Text(L10n.string("request.assistant")).font(.caption).roshiMuted()
                            Spacer()
                            if !model.response.isStreaming {
                                Button(L10n.string("common.copyToClipboard")) {
                                    model.copyText(transcript.assistantContent)
                                }
                                .buttonStyle(.plain)
                                .font(.caption)
                                .roshiMuted()
                            }
                        }
                        if model.response.isStreaming {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(transcript.assistantContent).textSelection(.enabled)
                                streamingIndicator
                            }
                        } else {
                            renderedMessage(transcript.assistantContent)
                        }
                    } else if !model.response.isLoading && transcript.messages.isEmpty
                        && transcript.systemPrompt.isEmpty && model.response.error == nil
                    {
                        responseEmptyState
                    }
                    if transcript.showLoading { ProgressView() }
                    Color.clear.frame(height: 1).id("chat-bottom")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    ScrollDistanceReader { distance in
                        followStream = distance <= 48
                    })
            }
            .roshiScroll()
            .onChange(of: transcript.assistantContent) { _, _ in
                if model.response.isStreaming, followStream {
                    proxy.scrollTo("chat-bottom", anchor: .bottom)
                }
            }
            .onChange(of: model.response.isStreaming) { _, streaming in
                if streaming { followStream = true }
            }
        }
    }

    private var hasResponseContent: Bool {
        let transcript = chatTranscript
        return model.response.isLoading || model.response.error != nil || model.response.sentRequest != nil
            || model.response.rawResponse != nil || !transcript.messages.isEmpty
            || !transcript.systemPrompt.isEmpty || !transcript.assistantContent.isEmpty
    }

    private var responseEmptyState: some View {
        let provider = model.providers.selectedProvider
        let hasProviders = !model.providers.providers.isEmpty
        let needsApiKey =
            !hasProviders
            || (provider != nil
                && (provider?.apiKey ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        let needsModel = provider != nil && (provider?.models.isEmpty ?? false)
        let message: String
        if model.providers.providers.isEmpty {
            message = L10n.string("onboarding.emptyNoProviders")
        } else if needsApiKey {
            message = L10n.string(
                "onboarding.emptyNeedsApiKey", ["name": provider?.name ?? L10n.string("common.unknown")])
        } else if needsModel {
            message = L10n.string(
                "onboarding.emptyNeedsModel", ["name": provider?.name ?? L10n.string("common.unknown")])
        } else {
            message = L10n.string("onboarding.emptyWriteMessage")
        }
        return VStack(alignment: .leading, spacing: 8) {
            Text(message).roshiMuted()
            HStack {
                if needsApiKey {
                    Button(L10n.string("onboarding.actionAddApiKey")) {
                        model.ui.openProviderSettings(providerId: provider?.id, focusApiKey: true)
                    }
                    .buttonStyle(RoshiQuietButtonStyle())
                }
                if needsModel {
                    Button(L10n.string("onboarding.actionPickModel")) {
                        model.ui.openModelMarket(providerId: provider?.id)
                    }
                    .buttonStyle(RoshiQuietButtonStyle())
                }
            }
        }
    }

    private var streamingIndicator: some View {
        HStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { _ in
                Circle().frame(width: 5, height: 5)
            }
        }
        .roshiMuted()
        .accessibilityLabel(L10n.string("response.streamingAria"))
    }

    private func roleLabel(_ role: MessageRole) -> String {
        switch role {
        case .user: L10n.string("request.user")
        case .assistant: L10n.string("request.assistant")
        case .system: L10n.string("request.system")
        }
    }

    private func plainMessage(_ content: String) -> some View {
        Text(content).textSelection(.enabled)
    }

    @ViewBuilder
    private func renderedMessage(_ content: String) -> some View {
        markdownMessage(content, blocks: markdownBlocks(content))
    }

    @ViewBuilder
    private func markdownMessage(_ content: String, blocks: [MarkdownBlock]) -> some View {
        if blocks.isEmpty {
            Text(content).textSelection(.enabled)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    markdownBlock(block)
                }
            }
        }
    }

    @ViewBuilder
    private func markdownBlock(_ block: MarkdownBlock) -> some View {
        switch block.kind {
        case .heading(let level):
            inlineContent(block.text)
                .font(headingFont(level))
        case .paragraph:
            inlineContent(block.text)
        case .unorderedItem:
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•")
                inlineContent(block.text)
            }
            .padding(.leading, CGFloat(block.indent) * 16)
        case .orderedItem(let number):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(number).")
                inlineContent(block.text)
            }
            .padding(.leading, CGFloat(block.indent) * 16)
        case .code:
            Text(block.text)
                .font(.body.monospaced())
                .textSelection(.enabled)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoshiTheme.muted(colorScheme), in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
        case .quote:
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(RoshiTheme.mutedForeground(colorScheme))
                    .frame(width: 3)
                inlineContent(block.text)
            }
        case .rule:
            RoshiHairline()
        case .table:
            markdownTable(block.text)
        case .image(let url):
            markdownImage(alt: block.text, url: url)
        }
    }

    private func markdownTable(_ text: String) -> some View {
        let rows = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init).filter {
            !isMarkdownTableSeparator($0)
        }
        return VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Array(markdownTableCells(row).enumerated()), id: \.offset) { _, cell in
                        inlineContent(cell)
                            .font(index == 0 ? .body.weight(.semibold) : .body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .textSelection(.enabled)
    }

    private func markdownImage(alt: String, url: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let imageURL = URL(string: url), imageURL.scheme == "https" || imageURL.scheme == "http" {
                AsyncImage(url: imageURL) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit().frame(maxHeight: 240)
                    case .failure:
                        Text(alt.isEmpty ? url : alt).roshiMuted()
                    case .empty:
                        ProgressView()
                    @unknown default:
                        EmptyView()
                    }
                }
            }
            if !alt.isEmpty {
                Text(alt).font(.caption).roshiMuted()
            }
        }
    }

    @ViewBuilder
    private func inlineContent(_ text: String) -> some View {
        let segments = markdownInlineSegments(text)
        if segments.count == 1, case .text(let only) = segments[0] {
            inlineMarkdown(only).textSelection(.enabled)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    switch segment {
                    case .text(let value):
                        inlineMarkdown(value).textSelection(.enabled)
                    case .image(let alt, let url):
                        markdownImage(alt: alt, url: url)
                    }
                }
            }
        }
    }

    private func inlineMarkdown(_ text: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        if let parsed = try? AttributedString(markdown: text, options: options) {
            return Text(parsed)
        }
        return Text(text)
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: .title2.weight(.semibold)
        case 2: .title3.weight(.semibold)
        default: .headline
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
                UnderlineTabs(
                    selection: $rawTab,
                    options: [
                        (.response, L10n.string("response.title")),
                        (.request, L10n.string("response.request")),
                    ],
                    accessibilityLabel: L10n.string("response.title")
                )
                Spacer(minLength: 0)
                if rawTab == .request {
                    Button("cURL") { model.copyText(curl ?? "") }
                        .buttonStyle(RoshiQuietButtonStyle())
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
                .buttonStyle(RoshiQuietButtonStyle())
                .disabled(activeJSON.isEmpty)
                Button(L10n.string("common.copyToClipboard")) { model.copyText(activeJSON) }
                    .buttonStyle(RoshiQuietButtonStyle())
                    .disabled(activeJSON.isEmpty)
            }
            if rawTab == .request, !safeURL.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text("POST \(safeURL)")
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                    Spacer(minLength: 0)
                    Button(L10n.string("common.copyToClipboard")) { model.copyText(safeURL) }
                        .buttonStyle(RoshiQuietButtonStyle())
                }
            }
            if activeJSON.isEmpty {
                Text(
                    L10n.string(
                        "response.noDataAvailable",
                        [
                            "label": L10n.string(
                                rawTab == .request ? "response.request" : "response.title")
                        ])
                )
                .roshiMuted()
            } else {
                ScrollView {
                    JsonHighlightView(json: activeJSON)
                }
                .roshiScroll()
            }
        }
    }

    private var headerList: some View {
        let safeURL = redactUrlQueryParams(model.response.requestUrl) ?? ""
        let requestHeaders = (model.response.requestHeaders?.entries ?? []).map {
            HistoryHeaderEntry(key: $0.key, value: maskHeaderValueForDisplay($0.key, $0.value))
        }
        let responseHeaders = model.response.responseHeaders?.entries ?? []
        let shownHeaders = headerTab == .request ? requestHeaders : responseHeaders
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                UnderlineTabs(
                    selection: $headerTab,
                    options: [
                        (.response, L10n.string("response.title")),
                        (.request, L10n.string("response.request")),
                    ],
                    accessibilityLabel: L10n.string("response.title")
                )
                Spacer(minLength: 0)
                Button(L10n.string("response.exportHeaders")) {
                    model.export(
                        headersExportFile(
                            HeadersExport(
                                requestUrl: model.response.requestUrl, requestHeaders: model.response.requestHeaders,
                                responseHeaders: model.response.responseHeaders),
                            providers: model.providers.providers))
                }
                .buttonStyle(RoshiQuietButtonStyle())
                .disabled(
                    model.response.requestUrl == nil && model.response.requestHeaders == nil
                        && model.response.responseHeaders == nil)
            }
            ScrollView {
                VStack(alignment: .leading) {
                    if headerTab == .request, !safeURL.isEmpty {
                        HStack(alignment: .firstTextBaseline) {
                            Text(safeURL).font(.caption).textSelection(.enabled)
                            Button(L10n.string("common.copyToClipboard")) { model.copyText(safeURL) }
                                .buttonStyle(RoshiQuietButtonStyle())
                        }
                    }
                    if shownHeaders.isEmpty {
                        Text(L10n.string("response.noHeaders")).roshiMuted()
                    } else {
                        HStack {
                            Text(L10n.string("common.name")).frame(minWidth: 120, alignment: .leading)
                            Text(L10n.string("common.value"))
                        }
                        .font(.caption.weight(.medium))
                        .roshiMuted()
                    }
                    ForEach(shownHeaders, id: \.key) { entry in
                        headerRow(entry)
                    }
                }
            }
            .roshiScroll()
        }
    }

    private func headerRow(_ entry: HistoryHeaderEntry) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(entry.key)
                .font(.system(.caption, design: .monospaced))
                .roshiMuted()
                .frame(minWidth: 120, alignment: .leading)
                .textSelection(.enabled)
            headerCopyButton(
                text: entry.key,
                label:
                    "\(L10n.string("common.copyToClipboard")) \(L10n.string("common.name")) \(entry.key)")
            Text(entry.value)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            headerCopyButton(
                text: entry.value,
                label:
                    "\(L10n.string("common.copyToClipboard")) \(L10n.string("common.value")) \(entry.key)")
        }
    }

    private func headerCopyButton(text: String, label: String) -> some View {
        Button {
            model.copyText(text)
        } label: {
            Image(systemName: "doc.on.doc")
        }
        .buttonStyle(.plain)
        .help(L10n.string("common.copyToClipboard"))
        .accessibilityLabel(label)
    }

    private struct ScrollDistanceReader: NSViewRepresentable {
        var onDistance: (CGFloat) -> Void

        func makeNSView(context: Context) -> ScrollDistanceView {
            let view = ScrollDistanceView()
            view.onDistance = onDistance
            return view
        }

        func updateNSView(_ view: ScrollDistanceView, context: Context) {
            view.onDistance = onDistance
            view.report()
        }
    }

    private final class ScrollDistanceView: NSView {
        var onDistance: ((CGFloat) -> Void)?
        private var observation: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil {
                if let observation { NotificationCenter.default.removeObserver(observation) }
                observation = nil
            } else {
                attach()
            }
        }

        func report() {
            guard let scrollView = enclosingScrollView else { return }
            let documentHeight = scrollView.documentView?.bounds.height ?? 0
            let visibleMaxY = scrollView.contentView.bounds.maxY
            onDistance?(max(0, documentHeight - visibleMaxY))
        }

        private func attach() {
            if let observation { NotificationCenter.default.removeObserver(observation) }
            observation = nil
            guard let scrollView = enclosingScrollView else { return }
            scrollView.contentView.postsBoundsChangedNotifications = true
            observation = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification, object: scrollView.contentView, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.report()
                }
            }
            report()
        }
    }

    private var code: some View {
        let generation = model.codeGeneration()
        let stream = model.codeStreamOverride ?? model.workspaceComposer.snapshot.stream
        return VStack(alignment: .leading) {
            HStack {
                UnderlineTabs(
                    selection: $model.codeLanguage,
                    options: [
                        (.python, "Python"),
                        (.node, "Node.js"),
                        (.curl, "cURL"),
                    ],
                    accessibilityLabel: "Python"
                )
                Button(L10n.string(stream ? "response.streamMode" : "response.syncMode")) {
                    model.codeStreamOverride = !stream
                }
                .buttonStyle(RoshiQuietButtonStyle())
            }
            switch generation {
            case .unavailable(let message):
                Text(message).roshiMuted().textSelection(.enabled)
            case .snippet(let snippet):
                ScrollView {
                    Text(snippet)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .roshiScroll()
                HStack {
                    Button(L10n.string("common.copyToClipboard")) { model.copyText(snippet) }
                        .buttonStyle(RoshiQuietButtonStyle())
                    Button(L10n.string("response.exportCodeSnippet")) { model.exportGeneratedCode() }
                        .buttonStyle(RoshiQuietButtonStyle())
                }
            }
        }
    }
}

private func markdownTableCells(_ row: String) -> [String] {
    var cells = row.split(separator: "|", omittingEmptySubsequences: false).map {
        $0.trimmingCharacters(in: .whitespaces)
    }
    if cells.first == "" { cells.removeFirst() }
    if cells.last == "" { cells.removeLast() }
    return cells
}

private func isMarkdownTableSeparator(_ line: String) -> Bool {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard trimmed.contains("-"), trimmed.contains("|") else { return false }
    return trimmed.allSatisfy { $0 == "|" || $0 == "-" || $0 == ":" || $0 == " " }
}
