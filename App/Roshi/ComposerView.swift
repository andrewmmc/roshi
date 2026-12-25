import RoshiKit
import SwiftUI

private enum PendingMessageAction: Equatable {
    case clear(Int)
    case delete(Int)
}

enum ComposerSection: Hashable {
    case messages, system, headers, parameters
}

struct ComposerView: View {
    @Bindable var model: AppModel
    @Bindable var composer: ComposerStore
    var showsSectionTabs = true
    var externalSection: Binding<ComposerSection>?
    @State private var pendingMessageAction: PendingMessageAction?
    @State private var confirmMessageAction = false
    @State private var urlInputIndex: Int?
    @State private var urlValue = ""
    @FocusState private var focusedMessageIndex: Int?
    @State private var section: ComposerSection = .messages
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    init(
        model: AppModel, composer: ComposerStore? = nil, showsSectionTabs: Bool = true,
        externalSection: Binding<ComposerSection>? = nil
    ) {
        self.model = model
        self.composer = composer ?? model.composer
        self.showsSectionTabs = showsSectionTabs
        self.externalSection = externalSection
    }

    private var sectionBinding: Binding<ComposerSection> {
        externalSection ?? $section
    }

    private var composerLocked: Bool {
        model.ui.mainView == .eval && model.evalRunning && composer === model.evalComposer
    }

    private var systemTabLabel: String {
        let title = L10n.string("request.systemPrompt")
        return composer.snapshot.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? title : "\(title) •"
    }

    private var headersTabLabel: String {
        let title = L10n.string("request.headers")
        let hasCustom = composer.snapshot.customHeaders.contains {
            !$0.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return hasCustom ? "\(title) •" : title
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsSectionTabs {
                UnderlineTabs(
                    selection: sectionBinding,
                    options: [
                        (.messages, L10n.string("request.messages")),
                        (.system, systemTabLabel),
                        (.headers, headersTabLabel),
                        (.parameters, L10n.string("request.parameters")),
                    ],
                    accessibilityLabel: L10n.string("request.messages")
                )
            }

            Group {
                switch sectionBinding.wrappedValue {
                case .messages:
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(Array(composer.messages.enumerated()), id: \.offset) { index, message in
                                    messageEditor(index: index, message: message)
                                        .id(messageScrollID(index))
                                }
                                Button {
                                    composer.addAlternatingMessage()
                                } label: {
                                    Label(L10n.string("request.addMessage"), systemImage: "plus")
                                }
                                .buttonStyle(RoshiQuietButtonStyle())
                            }
                            .disabled(composerLocked)
                        }
                        .roshiScroll()
                        .onAppear { revealLatestMessage(proxy) }
                        .onChange(of: composer.snapshot.scrollGeneration) { _, _ in
                            revealLatestMessage(proxy)
                        }
                    }
                case .system:
                    TextField(
                        L10n.string(evalMode ? "eval.sharedSystemPrompt" : "request.optionalSystemPrompt"),
                        text: $composer.snapshot.systemPrompt, axis: .vertical
                    )
                    .lineLimit(4...12)
                    .textFieldStyle(.plain)
                    .padding(8)
                    .roshiField()
                    .disabled(composerLocked)
                    .accessibilityLabel(
                        L10n.string(evalMode ? "eval.evalSystemPromptAria" : "request.systemPrompt"))
                    Spacer(minLength: 0)
                case .headers:
                    ScrollView { headers }.roshiScroll()
                case .parameters:
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            parameters
                            if !evalMode { compatibilitySummary }
                        }
                    }
                    .roshiScroll()
                }
            }
            .frame(minHeight: 80, maxHeight: .infinity)
            .onChange(of: composer.snapshot.scrollGeneration) { _, _ in
                sectionBinding.wrappedValue = .messages
            }

            HStack {
                Toggle(L10n.string("request.stream"), isOn: streamBinding)
                    .toggleStyle(RoshiCheckboxToggleStyle())
                    .disabled(composerLocked || !supportsStreaming)
                    .help(
                        !supportsStreaming
                            ? L10n.string("request.streamUnsupported") : L10n.string("request.paramInfoStream"))
                if tokenEstimate > 0 {
                    Text(L10n.string("request.tokenEstimate", ["count": formatCount(tokenEstimate)]))
                        .font(.caption)
                        .roshiMuted()
                        .help(
                            L10n.string(
                                "request.tokenEstimateDetail",
                                ["count": L10n.formatNumber(Double(tokenEstimate))]))
                }
                Spacer()
                if model.ui.mainView != .eval {
                    Button(L10n.string("request.compareAcrossModels")) { model.comparePromptAcrossModels() }
                        .buttonStyle(RoshiQuietButtonStyle())
                        .disabled(model.response.isLoading)
                    if let reason = model.sendDisabledReason, !model.response.isLoading {
                        Text(reason).font(.caption).roshiMuted()
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
    }

    private func messageEditor(index: Int, message: NormalizedMessage) -> some View {
        HStack(alignment: .top, spacing: 8) {
            RoshiSelect(
                selection: roleBinding(index),
                options: roleOptions(message.role),
                accessibilityLabel: roleLabel(message.role)
            )
            .frame(width: 108)
            .disabled(composerLocked)
            VStack(alignment: .leading, spacing: 4) {
                TextEditor(text: contentBinding(index))
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 52)
                    .focused($focusedMessageIndex, equals: index)
                    .overlay(alignment: .topLeading) {
                        if message.content.isEmpty {
                            Text(L10n.string("request.messagePlaceholder", ["role": roleLabel(message.role)]))
                                .font(.system(size: 12, design: .monospaced))
                                .roshiMuted()
                                .padding(.horizontal, 5)
                                .padding(.vertical, 8)
                                .allowsHitTesting(false)
                        }
                    }
                    .padding(6)
                    .roshiField()
                    .disabled(composerLocked)
                    .focusable(!composerLocked)
                    .accessibilityLabel(
                        L10n.string(
                            "request.messageAria",
                            ["role": roleLabel(message.role), "index": String(index + 1)]))
                if let attachments = message.attachments, !attachments.isEmpty {
                    ForEach(attachments) { attachment in
                        HStack {
                            Text(attachment.filename).font(.caption)
                            Button(L10n.string("request.removeAttachment", ["name": attachment.filename])) {
                                composer.removeAttachment(messageIndex: index, attachmentId: attachment.id)
                            }
                            .buttonStyle(RoshiQuietButtonStyle())
                        }
                    }
                }
                if urlInputIndex == index {
                    HStack {
                        TextField("https://example.com/image.png", text: $urlValue)
                            .roshiInput()
                            .onSubmit { submitURL(index) }
                        Button(L10n.string("common.add")) { submitURL(index) }
                            .buttonStyle(RoshiQuietButtonStyle())
                            .disabled(urlValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Button(L10n.string("common.cancel")) {
                            urlInputIndex = nil
                            urlValue = ""
                        }
                        .buttonStyle(RoshiQuietButtonStyle())
                    }
                }
            }
            RoshiIconMenu(
                systemName: "ellipsis",
                accessibilityLabel: L10n.string("request.messageOptions"),
                bordered: false
            ) {
                Button(L10n.string("request.attachFile")) { model.attachFile(to: index) }
                    .disabled(composerLocked || message.role == .assistant)
                Button(L10n.string("request.attachUrl")) {
                    urlInputIndex = index
                    urlValue = ""
                }
                .disabled(composerLocked || message.role == .assistant)
                RoshiMenuSeparator()
                Button(L10n.string("request.clearMessage")) {
                    presentMessageAction(.clear(index))
                }
                .disabled(
                    composerLocked
                        || (message.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            && !message.hasAttachments)
                )
                Button(L10n.string("request.deleteMessage"), role: .destructive) {
                    requestDeleteMessage(index, message)
                }
                .disabled(composerLocked || composer.messages.count <= 1)
            }
            .disabled(composerLocked)
            .help(L10n.string("request.messageOptions"))
        }
    }

    private var messageActionTitle: String {
        switch pendingMessageAction {
        case .clear: L10n.string("request.clearMessageQuestion")
        case .delete: L10n.string("request.deleteMessageQuestion")
        case nil: ""
        }
    }

    private var messageActionDescription: String {
        switch pendingMessageAction {
        case .clear: L10n.string("request.clearMessageDescription")
        case .delete: L10n.string("request.deleteMessageDescription")
        case nil: ""
        }
    }

    private var messageActionConfirmLabel: String {
        switch pendingMessageAction {
        case .clear: L10n.string("request.clearAction")
        case .delete, nil: L10n.string("common.delete")
        }
    }

    private func requestDeleteMessage(_ index: Int, _ message: NormalizedMessage) {
        guard composer.messages.count > 1 else { return }
        let hasContent = !message.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasContent || message.hasAttachments {
            presentMessageAction(.delete(index))
        } else {
            composer.removeMessage(at: index)
        }
    }

    private func presentMessageAction(_ action: PendingMessageAction) {
        pendingMessageAction = action
        confirmMessageAction = true
        model.windowConfirm = WindowConfirm(
            title: messageActionTitle,
            message: messageActionDescription,
            confirmTitle: messageActionConfirmLabel,
            onConfirm: {
                let pending = pendingMessageAction
                pendingMessageAction = nil
                confirmMessageAction = false
                performMessageAction(pending)
            },
            onCancel: {
                pendingMessageAction = nil
                confirmMessageAction = false
            }
        )
    }

    private func performMessageAction(_ pending: PendingMessageAction?) {
        switch pending {
        case .clear(let index):
            guard composer.messages.indices.contains(index) else { return }
            var message = composer.messages[index]
            message.content = ""
            message.attachments = []
            composer.updateMessage(at: index, message)
        case .delete(let index):
            guard composer.messages.count > 1 else { return }
            composer.removeMessage(at: index)
        case nil:
            break
        }
    }

    private func submitURL(_ index: Int) {
        model.attachURL(urlValue, to: index, composer: composer)
        urlInputIndex = nil
        urlValue = ""
    }

    private var evalMode: Bool {
        model.ui.mainView == .eval && composer === model.evalComposer
    }

    private var supportsStreaming: Bool {
        evalMode || model.providers.selectedCapabilities?.streaming != false
    }

    private var streamBinding: Binding<Bool> {
        Binding(
            get: { composer.snapshot.stream && supportsStreaming },
            set: { composer.snapshot.stream = $0 })
    }

    private var tokenEstimate: Int {
        estimateTokenCount(messages: composer.messages, systemPrompt: composer.snapshot.systemPrompt)
    }

    private var parameters: some View {
        let capabilities = evalMode ? nil : model.providers.selectedCapabilities
        return VStack(alignment: .leading, spacing: 6) {
            Text(L10n.string("request.paramsIntro"))
                .font(.caption)
                .roshiMuted()
                .fixedSize(horizontal: false, vertical: true)
            sectionHeader("request.sampling")
            if showsParam(capabilities?.params.temperature, capabilities: capabilities) {
                paramRow(
                    "request.temperature", enabled: .temperature, value: $composer.snapshot.temperature,
                    support: capabilities?.params.temperature, info: "request.paramInfoTemperature",
                    fallback: 0...2)
                if paramEditable(capabilities?.params.temperature) {
                    HStack {
                        ForEach(temperaturePresets, id: \.value) { preset in
                            Button(L10n.string(preset.label)) {
                                composer.setParamEnabled(.temperature, true)
                                let range = sliderRange(capabilities?.params.temperature, fallback: 0...2)
                                composer.snapshot.temperature = min(
                                    range.upperBound, max(range.lowerBound, preset.value))
                            }
                            .buttonStyle(RoshiQuietButtonStyle())
                            .help(L10n.string(preset.title))
                            .disabled(composerLocked)
                        }
                    }
                }
            }
            if showsParam(capabilities?.params.topP, capabilities: capabilities) {
                paramRow(
                    "request.topP", enabled: .topP, value: $composer.snapshot.topP,
                    support: capabilities?.params.topP, info: "request.paramInfoTopP", fallback: 0...1)
            }
            if showsParam(capabilities?.params.topK, capabilities: capabilities) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Toggle(L10n.string("request.topK"), isOn: enabledBinding(.topK))
                            .toggleStyle(RoshiCheckboxToggleStyle())
                            .disabled(!topKEditable(capabilities?.params.topK))
                        TextField("", value: $composer.snapshot.topK, format: .number)
                            .roshiInput()
                            .frame(width: 80)
                            .help(L10n.string("request.paramInfoTopK"))
                            .disabled(
                                !composer.snapshot.paramEnabled.topK
                                    || !topKEditable(capabilities?.params.topK)
                            )
                            .onChange(of: composer.snapshot.topK) { _, value in
                                let range = topKRange(capabilities?.params.topK)
                                let clamped = min(range.upperBound, max(range.lowerBound, value))
                                if clamped != value { composer.snapshot.topK = clamped }
                            }
                    }
                    if !topKEditable(capabilities?.params.topK) {
                        Text(disabledReason(capabilities?.params.topK))
                            .font(.caption)
                            .roshiMuted()
                    }
                }
            }
            sectionHeader("request.penalties")
            if showsParam(capabilities?.params.frequencyPenalty, capabilities: capabilities) {
                paramRow(
                    "request.frequencyPenalty", enabled: .frequencyPenalty,
                    value: $composer.snapshot.frequencyPenalty, support: capabilities?.params.frequencyPenalty,
                    info: "request.paramInfoFrequencyPenalty", fallback: 0...2)
            }
            if showsParam(capabilities?.params.presencePenalty, capabilities: capabilities) {
                paramRow(
                    "request.presencePenalty", enabled: .presencePenalty,
                    value: $composer.snapshot.presencePenalty, support: capabilities?.params.presencePenalty,
                    info: "request.paramInfoPresencePenalty", fallback: 0...2)
            }
            sectionHeader("request.output")
            let maxTokensEditable = maxTokensSupported(capabilities)
            HStack {
                Toggle(L10n.string("request.maxTokens"), isOn: enabledBinding(.maxTokens))
                    .toggleStyle(RoshiCheckboxToggleStyle())
                    .disabled(!maxTokensEditable)
                TextField("", value: $composer.snapshot.maxTokens, format: .number)
                    .roshiInput()
                    .frame(width: 80)
                    .disabled(!maxTokensEditable || !composer.snapshot.paramEnabled.maxTokens)
                    .help(maxTokensHelp(editable: maxTokensEditable))
                    .onChange(of: composer.snapshot.maxTokens) { _, value in
                        if evalMode && value < 1 { composer.snapshot.maxTokens = 1 }
                    }
                if let output = capabilities?.tokenLimits?.output {
                    Text(L10n.string("request.modelLimit", ["count": String(output)]))
                        .font(.caption)
                        .roshiMuted()
                }
            }
            if !maxTokensEditable {
                Text(L10n.string("request.maxTokensUnsupported"))
                    .font(.caption)
                    .roshiMuted()
            }
            if !evalMode {
                sectionHeader("request.advanced")
                thinkingControls(capabilities: capabilities)
            }
            if !evalMode, let effort = capabilities?.params.effort {
                levelPicker(
                    effort.wireName.hasSuffix("thinkingLevel") ? "request.thinkingLevel" : "request.effort",
                    selection: $composer.snapshot.effort, support: effort,
                    info: effort.wireName.hasSuffix("thinkingLevel")
                        ? "request.paramInfoThinkingLevel" : "request.paramInfoEffort")
            }
            if !evalMode, let reasoning = capabilities?.params.reasoningMode {
                levelPicker(
                    "request.reasoningMode", selection: $composer.snapshot.reasoningMode, support: reasoning,
                    info: "request.paramInfoReasoningMode")
            }
            if !evalMode, let verbosity = capabilities?.params.verbosity {
                levelPicker(
                    "request.verbosity", selection: $composer.snapshot.verbosity, support: verbosity,
                    info: "request.paramInfoVerbosity")
            }
            if let quirks = capabilities?.quirks, !quirks.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.string("request.modelNotes"))
                        .font(.caption)
                        .roshiMuted()
                    ForEach(quirks, id: \.self) { quirk in
                        Text("· \(L10n.string(quirk))").font(.caption).roshiMuted()
                    }
                }
            }
            HStack {
                Spacer()
                Button(L10n.string("request.resetToDefaults")) {
                    composer.resetParameters(
                        capabilities: model.providers.selectedCapabilities,
                        resetReasoning: model.ui.mainView != .eval)
                }
                .buttonStyle(RoshiQuietButtonStyle())
            }
        }
        .font(.callout)
    }

    private var compatibilitySummary: some View {
        let items = buildModelCompatibilitySummary(model.providers.selectedCapabilities)
        return VStack(alignment: .leading, spacing: 6) {
            Text(L10n.string("request.modelCompatibility"))
                .font(.caption)
                .roshiMuted()
            LazyVGrid(
                columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading
            ) {
                ForEach(items, id: \.labelKey) { item in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L10n.string(item.labelKey)).font(.caption2).roshiMuted()
                        Text(item.valueKey.map { L10n.string($0) } ?? item.value ?? L10n.string("common.unknown"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(
                                item.supported
                                    ? RoshiTheme.foreground(colorScheme) : RoshiTheme.warning(colorScheme)
                            )
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(8)
        .roshiField()
    }

    private var headers: some View {
        VStack(alignment: .leading) {
            Text(L10n.string(evalMode ? "eval.customHeadersLabel" : "request.headers"))
                .font(.caption)
                .roshiMuted()
            if !evalMode, !providerHeaders.isEmpty {
                Text(L10n.string("request.fromProvider")).font(.caption2).roshiMuted()
                ForEach(providerHeaders, id: \.key) { header in
                    HStack {
                        TextField(
                            L10n.string("request.customHeaderName"), text: .constant(header.key),
                            prompt: Text(L10n.string("request.headerName"))
                        )
                        .roshiInput()
                        .disabled(true)
                        TextField(
                            L10n.string("request.customHeaderValue"), text: .constant(header.value),
                            prompt: Text(L10n.string("request.headerValue"))
                        )
                        .roshiInput()
                        .disabled(true)
                        Image(systemName: "lock")
                            .roshiMuted()
                            .help(L10n.string("request.fromProvider"))
                    }
                }
                Text(L10n.string("request.customLabel")).font(.caption2).roshiMuted()
            }
            ForEach(Array(composer.snapshot.customHeaders.enumerated()), id: \.element.id) { index, _ in
                HStack {
                    TextField(
                        L10n.string("request.customHeaderName"), text: headerKey(index),
                        prompt: Text(L10n.string("request.headerName"))
                    )
                    .roshiInput()
                    .disabled(composerLocked)
                    TextField(
                        L10n.string("request.customHeaderValue"), text: headerValue(index),
                        prompt: Text(L10n.string("request.headerValue"))
                    )
                    .roshiInput()
                    .disabled(composerLocked)
                    Button(role: .destructive) {
                        composer.snapshot.customHeaders.remove(at: index)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .disabled(composerLocked || composer.snapshot.customHeaders.count <= 1)
                    .help(L10n.string("request.removeHeader"))
                    .accessibilityLabel(L10n.string("request.removeHeader"))
                }
            }
            Button(L10n.string(evalMode ? "eval.addHeader" : "request.addHeader")) {
                composer.snapshot.customHeaders.append(HeaderEntry())
            }
            .buttonStyle(RoshiQuietButtonStyle())
            .disabled(composerLocked)
        }
    }

    private var providerHeaders: [(key: String, value: String)] {
        guard let provider = model.providers.selectedProvider else { return [] }
        let built = adapter(for: provider, model: model.providers.selectedModelId)
            .buildRequestHeaders(provider, customHeaders: provider.customHeaders)
        return built.entries.map {
            (
                key: $0.key,
                value: maskComposerHeaderValue($0.key, $0.value, apiKey: provider.apiKey)
            )
        }
    }

    private var temperaturePresets: [(label: String, title: String, value: Double)] {
        [
            ("request.presetDeterministic", "request.presetDeterministicTitle", 0),
            ("request.presetBalanced", "request.presetBalancedTitle", 0.7),
            ("request.presetCreative", "request.presetCreativeTitle", 1.2),
            ("request.presetRandom", "request.presetRandomTitle", 2),
        ]
    }

    private func maxTokensHelp(editable: Bool) -> String {
        if !editable { return L10n.string("request.maxTokensUnsupported") }
        if !composer.snapshot.paramEnabled.maxTokens { return L10n.string("request.enableMaxTokensHint") }
        return L10n.string("request.paramInfoMaxTokens")
    }

    private func paramControlHint(key: String, enabled: OptionalParamKey, support: ParamSupport?, info: String)
        -> String
    {
        if !paramEditable(support) { return disabledReason(support) }
        if !composer.snapshot.paramEnabled[enabled] {
            return L10n.string("request.enableParamHint", ["label": L10n.string(key)])
        }
        return L10n.string(info)
    }

    private func sectionHeader(_ key: String) -> some View {
        Text(L10n.string(key))
            .font(.caption.weight(.semibold))
            .roshiMuted()
    }

    private func paramRow(
        _ key: String, enabled: OptionalParamKey, value: Binding<Double>, support: ParamSupport?, info: String,
        fallback: ClosedRange<Double>
    ) -> some View {
        let editable = paramEditable(support) && composer.snapshot.paramEnabled[enabled]
        let range = sliderRange(support, fallback: fallback)
        let hint = paramControlHint(key: key, enabled: enabled, support: support, info: info)
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Toggle(L10n.string(key), isOn: enabledBinding(enabled))
                    .toggleStyle(RoshiCheckboxToggleStyle())
                    .disabled(!paramEditable(support))
                    .help(L10n.string(info))
                RoshiSlider(value: value, range: range, accessibilityLabel: L10n.string(key))
                    .disabled(!editable)
                    .help(hint)
                TextField("", value: value, format: .number.precision(.fractionLength(2)))
                    .roshiInput()
                    .frame(width: 64)
                    .disabled(!editable)
                    .help(hint)
                    .onChange(of: value.wrappedValue) { _, next in
                        let clamped = min(range.upperBound, max(range.lowerBound, next))
                        if clamped != next { value.wrappedValue = clamped }
                    }
            }
            if !paramEditable(support) {
                Text(disabledReason(support))
                    .font(.caption)
                    .roshiMuted()
            }
        }
    }

    private func thinkingControls(capabilities: ModelCapabilities?) -> some View {
        let thinking = capabilities?.params.thinking
        let effort = capabilities?.params.effort
        let usesDefaultAdaptive =
            thinking?.defaultMode == .adaptive && effort?.wireName == "output_config.effort"
        let usesDefaultLevel = effort?.wireName.hasSuffix("thinkingLevel") == true
        let supportsThinking = thinking != nil
        let supportsBudget = thinking?.modes.contains(.enabled) == true && thinking?.budget != nil
        let adaptiveOnly =
            supportsThinking && !supportsBudget && thinking?.modes.contains(.adaptive) == true
        return VStack(alignment: .leading, spacing: 4) {
            if usesDefaultAdaptive || usesDefaultLevel {
                Text(
                    L10n.string(
                        usesDefaultLevel
                            ? "request.defaultThinkingLevelNote" : "request.defaultAdaptiveThinkingNote")
                )
                .font(.caption)
                .roshiMuted()
            } else {
                Toggle(
                    L10n.string("request.thinking"),
                    isOn: Binding(
                        get: { composer.snapshot.thinkingEnabled },
                        set: { enabled in
                            if enabled, let budget = thinking?.budget {
                                let maxTokens =
                                    composer.snapshot.paramEnabled.maxTokens
                                    ? composer.snapshot.maxTokens : budget.defaultMaxTokens
                                if composer.snapshot.thinkingBudgetTokens < budget.min
                                    || composer.snapshot.thinkingBudgetTokens >= maxTokens
                                {
                                    composer.snapshot.thinkingBudgetTokens = budget.min
                                }
                            }
                            composer.snapshot.thinkingEnabled = enabled
                        })
                )
                .toggleStyle(RoshiCheckboxToggleStyle())
                .disabled(!supportsThinking)
                .help(
                    supportsThinking
                        ? L10n.string("request.paramInfoThinking") : L10n.string("request.thinkingUnsupported"))
                if composer.snapshot.thinkingEnabled, supportsBudget, let budget = thinking?.budget {
                    HStack {
                        Text(L10n.string("request.budgetTokens"))
                        TextField(
                            L10n.string("request.budgetTokens"),
                            value: $composer.snapshot.thinkingBudgetTokens, format: .number
                        )
                        .roshiInput()
                        .help(L10n.string("request.paramInfoBudgetTokens"))
                        .frame(width: 88)
                        .onChange(of: composer.snapshot.thinkingBudgetTokens) { _, value in
                            let maxBudget = thinkingBudgetMax(budget: budget)
                            let clamped = min(maxBudget, max(budget.min, value))
                            if clamped != value { composer.snapshot.thinkingBudgetTokens = clamped }
                        }
                    }
                }
                if adaptiveOnly, composer.snapshot.thinkingEnabled, !usesDefaultAdaptive, !usesDefaultLevel {
                    Text(L10n.string("request.adaptiveThinkingNote"))
                        .font(.caption)
                        .roshiMuted()
                }
            }
        }
    }

    private func maxTokensSupported(_ capabilities: ModelCapabilities?) -> Bool {
        guard let capabilities else { return true }
        return capabilities.params.maxTokens?.supported == true
    }

    private func thinkingBudgetMax(budget: ThinkingBudget) -> Int {
        let ceiling =
            composer.snapshot.paramEnabled.maxTokens
            ? composer.snapshot.maxTokens : budget.defaultMaxTokens
        return max(budget.min, ceiling - 1)
    }

    private func resolvedSupport(_ support: ParamSupport?) -> ParamSupport? {
        resolveParamSupport(
            support, effort: composer.snapshot.effort,
            thinking: ThinkingConfig(
                enabled: composer.snapshot.thinkingEnabled, budgetTokens: composer.snapshot.thinkingBudgetTokens))
    }

    private func levelPicker(
        _ key: String, selection: Binding<String>, support: LevelSupport, info: String
    ) -> some View {
        let value = support.levels.contains(selection.wrappedValue) ? selection.wrappedValue : support.defaultLevel
        return VStack(alignment: .leading, spacing: 4) {
            Text(L10n.string(key)).font(.system(size: 12, weight: .medium))
            RoshiSelect(
                selection: Binding(get: { value }, set: { selection.wrappedValue = $0 }),
                options: support.levels.map { ($0, levelLabel($0)) },
                accessibilityLabel: L10n.string(key)
            )
        }
        .help(L10n.string(info))
    }

    private func roleOptions(_ role: MessageRole) -> [(MessageRole, String)] {
        var options: [(MessageRole, String)] = [
            (.user, L10n.string("request.user")),
            (.assistant, L10n.string("request.assistant")),
        ]
        if role == .system {
            options.append((.system, L10n.string("request.system")))
        }
        return options
    }

    private func levelLabel(_ level: String) -> String {
        switch level {
        case "none": L10n.string("request.levelNone")
        case "minimal": L10n.string("request.levelMinimal")
        case "low": L10n.string("request.levelLow")
        case "medium": L10n.string("request.levelMedium")
        case "high": L10n.string("request.levelHigh")
        case "xhigh": L10n.string("request.levelXhigh")
        case "max": L10n.string("request.levelMax")
        case "standard": L10n.string("request.levelStandard")
        case "pro": L10n.string("request.levelPro")
        default: level
        }
    }

    private func showsParam(_ support: ParamSupport?, capabilities: ModelCapabilities?) -> Bool {
        true
    }

    private func disabledReason(_ support: ParamSupport?) -> String {
        let resolved = resolvedSupport(support)
        if resolved == nil { return L10n.string("request.paramNotSupported") }
        return paramDisabledReason(resolved)
    }

    private func topKEditable(_ support: ParamSupport?) -> Bool {
        if evalMode { return true }
        guard model.providers.selectedCapabilities != nil else { return false }
        return paramEditable(support)
    }

    private func paramEditable(_ support: ParamSupport?) -> Bool {
        if evalMode || model.providers.selectedCapabilities == nil { return true }
        let thinking = ThinkingConfig(
            enabled: composer.snapshot.thinkingEnabled,
            budgetTokens: composer.snapshot.thinkingBudgetTokens)
        guard
            case .supported = resolveParamSupport(
                support, effort: composer.snapshot.effort, thinking: thinking)
        else { return false }
        return true
    }

    private func sliderRange(_ support: ParamSupport?, fallback: ClosedRange<Double>) -> ClosedRange<Double> {
        if case .supported(let min, let max, _, _, _) = support {
            let lower = min ?? fallback.lowerBound
            let upper = max ?? fallback.upperBound
            return lower...Swift.max(upper, lower)
        }
        return fallback
    }

    private func topKRange(_ support: ParamSupport?) -> ClosedRange<Int> {
        if case .supported(let min, let max, _, _, _) = support {
            let lower = Int(min ?? 0)
            let upper = Int(max ?? 500)
            return lower...Swift.max(upper, lower)
        }
        return 0...500
    }

    private func enabledBinding(_ key: OptionalParamKey) -> Binding<Bool> {
        Binding(
            get: { composer.snapshot.paramEnabled[key] },
            set: { composer.setParamEnabled(key, $0) })
    }

    private func messageScrollID(_ index: Int) -> String { "composer-message-\(index)" }

    private func revealLatestMessage(_ proxy: ScrollViewProxy) {
        guard let index = composer.messages.indices.last else { return }
        proxy.scrollTo(messageScrollID(index), anchor: .bottom)
        let message = composer.messages[index]
        if message.role == .user, message.content.isEmpty, !model.preserveTabKeyboardFocus {
            focusedMessageIndex = index
        }
    }

    private func roleLabel(_ role: MessageRole) -> String {
        switch role {
        case .user: L10n.string("request.user")
        case .assistant: L10n.string("request.assistant")
        case .system: L10n.string("request.system")
        }
    }

    private func roleBinding(_ index: Int) -> Binding<MessageRole> {
        Binding(
            get: { composer.messages.indices.contains(index) ? composer.messages[index].role : .user },
            set: { role in
                guard !composerLocked, composer.messages.indices.contains(index) else { return }
                var message = composer.messages[index]
                message.role = role
                composer.updateMessage(at: index, message)
            })
    }

    private func contentBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: { composer.messages.indices.contains(index) ? composer.messages[index].content : "" },
            set: { text in
                guard !composerLocked, composer.messages.indices.contains(index) else { return }
                var message = composer.messages[index]
                message.content = text
                composer.updateMessage(at: index, message)
            })
    }

    private func headerKey(_ index: Int) -> Binding<String> {
        Binding(
            get: {
                composer.snapshot.customHeaders.indices.contains(index)
                    ? composer.snapshot.customHeaders[index].key : ""
            },
            set: { value in
                guard !composerLocked, composer.snapshot.customHeaders.indices.contains(index) else { return }
                composer.snapshot.customHeaders[index].key = value
            })
    }

    private func headerValue(_ index: Int) -> Binding<String> {
        Binding(
            get: {
                composer.snapshot.customHeaders.indices.contains(index)
                    ? composer.snapshot.customHeaders[index].value : ""
            },
            set: { value in
                guard !composerLocked, composer.snapshot.customHeaders.indices.contains(index) else { return }
                composer.snapshot.customHeaders[index].value = value
            })
    }
}
