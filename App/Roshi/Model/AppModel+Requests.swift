import AppKit
import RoshiKit

extension AppModel {
    var sendDisabledReason: String? {
        if providers.selectedProvider == nil { return L10n.string("request.selectAProvider") }
        if providers.selectedModel == nil { return L10n.string("request.selectAModel") }
        if providers.selectedProvider?.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true {
            return L10n.string("request.addApiKey")
        }
        return nil
    }

    var discardTitle: String {
        switch discardAction {
        case .closeTab:
            return L10n.string("navigation.closeTabQuestion")
        case .newRequest where ui.mainView == .eval:
            return L10n.string("navigation.discardEvalQuestion")
        default:
            return L10n.string("common.discardUnsentChanges")
        }
    }

    var discardDescription: String {
        switch discardAction {
        case .closeTab:
            return L10n.string(
                closeTabFromPalette ? "navigation.closeTabDescription" : "navigation.closeTabUnsavedDescription")
        case .newRequest where ui.mainView == .eval:
            return L10n.string("navigation.discardEvalDescription")
        default:
            return L10n.string("common.discardUnsentChangesDescription")
        }
    }

    func focusHistorySearch() {
        guard ui.mainView == .request else { return }
        ui.openSidebarSection(.history)
        ui.historySearchFocusGen += 1
    }

    func cancelActiveWork() -> Bool {
        if isEvalBusy {
            cancelEval()
        } else if response.isLoading {
            cancelSend()
        } else {
            return false
        }
        return true
    }

    var client: LLMClient { LLMClient(proxy: proxy.config) }

    func send() {
        guard workspaceReady else { return }
        guard sendTask == nil else { return }
        if let reason = sendDisabledReason {
            toasts.show(reason)
            return
        }
        let session = SendSession(
            providers: providers, composer: composer, response: response, history: history, environments: environments,
            toasts: toasts, client: client)
        sendTask = Task {
            await session.send()
            sendTask = nil
            persistActiveTab()
        }
    }

    func cancelSend() {
        sendTask?.cancel()
    }

    func requestNewRequest() {
        guard workspaceReady else { return }
        if response.isLoading || evalRunning || evalJudging {
            toasts.show(L10n.string("navigation.cmdTaskBusy"))
            return
        }
        if activeWorkspaceHasUnsavedChanges {
            discardAction = .newRequest
            return
        }
        performNewRequest()
    }

    func confirmDiscard() {
        let action = discardAction
        discardAction = nil
        switch action {
        case .newRequest:
            performNewRequest()
        case .closeTab(let id):
            closeTab(id)
        case .restoreHistory(let id):
            if let entry = history.entries.first(where: { $0.id == id }) { restoreHistory(entry) }
        case .loadSavedRequest(let id):
            if let saved = collections.savedRequests.first(where: { $0.id == id }) { loadSavedRequest(saved) }
        case nil:
            break
        }
    }

    func performNewRequest() {
        if ui.mainView == .eval {
            cancelEval()
            evalComposer.reset()
            response.reset()
            evalRunners = []
            evalResults = [:]
            evalResultRunners = []
            evalExecutionRequest = nil
            judgeConfig = JudgeConfig(enabled: false, runner: nil, rubric: defaultJudgeRubric)
            judgeResult = nil
            evalError = nil
            evalCompareIds = []
            lastSavedEvalId = nil
            pendingEvalRecord = nil
            return
        }
        composer.reset()
        response.reset()
        persistActiveTab()
    }

    var activeWorkspaceHasUnsavedChanges: Bool {
        if ui.mainView == .eval { return evalHasUnsavedChanges }
        return composer.hasUnsavedChanges(sentRequest: response.sentRequest)
    }

    func insertSamplePrompt() {
        let sample = L10n.string("onboarding.samplePrompt")
        let target = composer
        if let index = target.messages.firstIndex(where: { $0.role == .user }) {
            var message = target.messages[index]
            message.content = sample
            target.updateMessage(at: index, message)
        } else {
            target.addMessage(NormalizedMessage(role: .user, content: sample))
        }
    }

    func copyActiveResponse() {
        let text: String
        if ui.mainView == .eval {
            let runners = evalRunners
            let parts = runners.compactMap { runner -> (String, String)? in
                let content = evalResults[runner.id]?.content.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return content.isEmpty ? nil : (runner.label, content)
            }
            if parts.count == 1 {
                text = parts[0].1
            } else {
                text = parts.map { "## \($0.0)\n\n\($0.1)" }.joined(separator: "\n\n")
            }
        } else {
            let streamed = response.streamingContent.trimmingCharacters(in: .whitespacesAndNewlines)
            text = streamed.isEmpty ? (response.response?.content ?? "") : streamed
        }
        guard !text.isEmpty else {
            toasts.show(L10n.string("navigation.cmdNoResponseToCopy"))
            return
        }
        copyText(text)
    }

    func copyText(_ text: String) {
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        toasts.show(L10n.string("common.copiedToClipboard"))
    }

    var hasComposerDraft: Bool {
        let snapshot = composer.snapshot
        if !snapshot.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if snapshot.messages.contains(where: {
            !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.hasAttachments
        }) {
            return true
        }
        return snapshot.customHeaders.contains {
            !$0.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    var compatibilityPreviewWarnings: [String] {
        guard let provider = providers.selectedProvider else { return [] }
        let source = composer
        let messages = filterComposerMessages(source.messages)
        guard !messages.isEmpty else { return [] }
        let compatibility = buildCompatibleRequestFromComposer(
            composer: source.snapshot.requestFields, messages: messages, model: providers.selectedModel,
            provider: provider, selectedModelId: providers.selectedModelId)
        return compatibility.blockingErrors + compatibility.warnings
    }

    func codeGeneration() -> CodeGenerationState {
        guard let provider = providers.selectedProvider, providers.selectedModel != nil else {
            return .unavailable(title: L10n.string("response.codeNoProvider"))
        }
        let source = workspaceComposer
        let messages = filterComposerMessages(source.messages)
        if messages.isEmpty { return .unavailable(title: L10n.string("response.codeEnterMessage")) }
        if messages.contains(where: { ($0.attachments?.isEmpty == false) }) {
            return .unavailable(
                title: L10n.string("response.codegenAttachmentsUnavailable"),
                detail: L10n.string("response.codegenAttachmentsHint"))
        }
        var fields = source.snapshot.requestFields
        fields.messages = messages
        fields.systemPrompt = source.snapshot.systemPrompt
        let stream = codeStreamOverride ?? source.snapshot.stream
        let compatibility = buildCompatibleRequestFromComposer(
            composer: fields, messages: messages, model: providers.selectedModel, provider: provider,
            selectedModelId: providers.selectedModelId, streamOverride: stream)
        if !compatibility.blockingErrors.isEmpty {
            return .unavailable(title: compatibility.blockingErrors.joined(separator: "\n"))
        }
        return .snippet(
            generateCode(
                language: codeLanguage, provider: provider, request: compatibility.request,
                customHeaders: headersToRecord(source.snapshot.customHeaders)))
    }
}
