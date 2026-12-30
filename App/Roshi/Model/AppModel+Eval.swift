import Foundation
import RoshiKit

extension AppModel {
    var isEvalBusy: Bool { evalRunning || evalJudging }

    var canRunEval: Bool { !isEvalBusy && !evalRunners.isEmpty }

    var evalHasUnsavedChanges: Bool {
        let snapshot = evalComposer.snapshot
        let initial = ComposerSnapshot.initial()
        if !snapshot.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if snapshot.messages.count != 1 || snapshot.messages[0].role != .user
            || !snapshot.messages[0].content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || snapshot.messages[0].hasAttachments
        {
            return true
        }
        if snapshot.temperature != initial.temperature || snapshot.maxTokens != initial.maxTokens
            || snapshot.topP != initial.topP || snapshot.topK != initial.topK
            || snapshot.frequencyPenalty != initial.frequencyPenalty
            || snapshot.presencePenalty != initial.presencePenalty || snapshot.paramEnabled != initial.paramEnabled
            || snapshot.stream != initial.stream
        {
            return true
        }
        if snapshot.customHeaders.contains(where: {
            !$0.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) {
            return true
        }
        if !evalRunners.isEmpty || !evalResults.isEmpty || judgeResult != nil { return true }
        if lastSavedEvalId != nil || !evalCompareIds.isEmpty { return true }
        return judgeConfig.enabled || judgeConfig.runner != nil || judgeConfig.rubric != defaultJudgeRubric
    }

    func toggleEvalCompare(_ id: String) {
        if let index = evalCompareIds.firstIndex(of: id) {
            evalCompareIds.remove(at: index)
        } else if evalCompareIds.count < 2 {
            evalCompareIds.append(id)
        } else {
            evalCompareIds = [evalCompareIds[1], id]
        }
    }

    func loadEvalRun(_ record: EvalRunRecord) {
        guard !evalRunning, !evalJudging else {
            toasts.show(L10n.string("eval.stopActiveEvalToast"))
            return
        }
        let request = record.request
        evalComposer.loadFromHistory(
            messages: request.messages, systemPrompt: request.systemPrompt, temperature: request.temperature,
            maxTokens: request.maxTokens, topP: request.topP, topK: request.topK,
            frequencyPenalty: request.frequencyPenalty, presencePenalty: request.presencePenalty,
            paramEnabled: request.paramEnabled ?? PartialParamEnabledState(), stream: request.stream,
            thinkingEnabled: request.thinkingEnabled ?? evalComposer.snapshot.thinkingEnabled,
            thinkingBudgetTokens: request.thinkingBudgetTokens ?? evalComposer.snapshot.thinkingBudgetTokens,
            effort: request.effort ?? evalComposer.snapshot.effort,
            reasoningMode: request.reasoningMode ?? evalComposer.snapshot.reasoningMode,
            verbosity: request.verbosity ?? evalComposer.snapshot.verbosity,
            customHeaders: request.customHeaders)
        evalRunners = record.runners
        evalResults = Dictionary(uniqueKeysWithValues: record.results.map { ($0.runnerId, $0) })
        evalResultRunners = record.runners
        evalExecutionRequest = record.request
        lastSavedEvalId = record.id
        pendingEvalRecord = record
        judgeConfig = record.judgeConfig
        judgeResult = record.judgeResult
        evalCompareIds = []
        ui.mainView = .eval
    }

    func runEval() {
        guard workspaceReady else { return }
        guard !evalRunning, !evalJudging else { return }
        evalError = nil
        if evalRunners.isEmpty {
            evalError = L10n.string("eval.noRunnersError")
            return
        }
        let shared = EvalSharedRequest(
            messages: filterComposerMessages(evalComposer.messages), systemPrompt: evalComposer.snapshot.systemPrompt,
            temperature: evalComposer.snapshot.temperature, maxTokens: evalComposer.snapshot.maxTokens,
            topP: evalComposer.snapshot.topP,
            topK: evalComposer.snapshot.topK, frequencyPenalty: evalComposer.snapshot.frequencyPenalty,
            presencePenalty: evalComposer.snapshot.presencePenalty,
            paramEnabled: PartialParamEnabledState(evalComposer.snapshot.paramEnabled),
            stream: evalComposer.snapshot.stream,
            customHeaders: headersToHistoryEntries(evalComposer.snapshot.customHeaders),
            thinkingEnabled: false, thinkingBudgetTokens: 0, effort: "", reasoningMode: "", verbosity: "")
        let prepared: EvalSharedRequest
        switch prepareEvalSharedRequest(shared, environment: environments.selectedEnvironment) {
        case .ready(let request):
            prepared = request
        case .missingVariables(let names):
            let notice = missingEnvironmentVariablesNotice(
                names: names, hasEnvironment: environments.selectedEnvironment != nil)
            evalError = notice.message
            return
        case .noMessages:
            evalError = L10n.string("eval.noMessagesError")
            return
        }
        let runners = evalRunners
        let providers = providers.providers
        let engine = EvalRunnerEngine(client: client)
        evalRunning = true
        lastSavedEvalId = nil
        pendingEvalRecord = nil
        evalResultRunners = runners
        evalExecutionRequest = prepared
        evalResults = Dictionary(uniqueKeysWithValues: runners.map { ($0.id, EvalRunResult(runnerId: $0.id)) })
        evalTask = Task {
            let results = await engine.run(runners: runners, providers: providers, request: prepared) { result in
                await MainActor.run { self.evalResults[result.runnerId] = result }
            }
            for result in results { evalResults[result.runnerId] = result }
            evalRunning = false
            if judgeConfig.enabled {
                evalJudging = true
                judgeResult = await engine.judge(
                    config: judgeConfig, providers: providers, request: prepared, runners: runners, results: results)
                evalJudging = false
            }
            let finished = EvalRunRecord(
                request: prepared, runners: runners, results: results, judgeConfig: judgeConfig,
                judgeResult: judgeResult)
            pendingEvalRecord =
                (try? redactedEvalRunRecord(
                    finished, providers: providers,
                    secrets: executionRedactionSecrets(environments.selectedEnvironment))) ?? finished
            lastSavedEvalId = nil
            evalRunning = false
            evalJudging = false
            evalTask = nil
        }
    }

    func cancelEval() { evalTask?.cancel() }

    var canSaveCurrentEvalRun: Bool {
        !evalRunning && !evalJudging && !evalRecordRunners.isEmpty
    }

    var evalRecordRunners: [EvalRunner] {
        evalResultRunners.isEmpty ? evalRunners : evalResultRunners
    }

    func beginSaveEvalRun() {
        guard canSaveCurrentEvalRun else { return }
        if let id = lastSavedEvalId, let record = evalRuns.records.first(where: { $0.id == id }) {
            evalSaveName = record.name ?? ""
            evalSaveCollectionId = record.collectionId
        } else {
            evalSaveName = pendingEvalRecord?.name ?? ""
            evalSaveCollectionId = pendingEvalRecord?.collectionId
        }
        showEvalSaveDialog = true
    }

    func saveFinishedEvalRun() async {
        guard var record = currentEvalExportRecord() else {
            showEvalSaveDialog = false
            return
        }
        let name = evalSaveName.trimmingCharacters(in: .whitespacesAndNewlines)
        record.name = name.isEmpty ? nil : name
        record.collectionId = evalSaveCollectionId
        do {
            record = try redactedEvalRunRecord(
                record, providers: providers.providers,
                secrets: executionRedactionSecrets(environments.selectedEnvironment))
            let saved = try await evalRuns.save(record)
            lastSavedEvalId = saved.id
            pendingEvalRecord = saved
            showEvalSaveDialog = false
            toasts.show(L10n.string("eval.savedToast"))
        } catch {
            toasts.show(error.localizedDescription)
        }
    }

    var canExportCurrentEvalRun: Bool {
        !evalRunning && currentEvalExportRecord() != nil
    }

    func currentEvalExportRecord() -> EvalRunRecord? {
        if let pendingEvalRecord { return pendingEvalRecord }
        if let id = lastSavedEvalId, let record = evalRuns.records.first(where: { $0.id == id }) { return record }
        let runners = evalRecordRunners
        guard !runners.isEmpty else { return nil }
        let request = evalExecutionRequest ?? evalComposerSharedRequest()
        return EvalRunRecord(
            request: request, runners: runners,
            results: runners.map { evalResults[$0.id] ?? EvalRunResult(runnerId: $0.id) },
            judgeConfig: judgeConfig, judgeResult: judgeResult)
    }

    func evalComposerSharedRequest() -> EvalSharedRequest {
        let snapshot = evalComposer.snapshot
        return EvalSharedRequest(
            messages: filterComposerMessages(evalComposer.messages), systemPrompt: snapshot.systemPrompt,
            temperature: snapshot.temperature, maxTokens: snapshot.maxTokens, topP: snapshot.topP, topK: snapshot.topK,
            frequencyPenalty: snapshot.frequencyPenalty, presencePenalty: snapshot.presencePenalty,
            paramEnabled: PartialParamEnabledState(snapshot.paramEnabled), stream: snapshot.stream,
            customHeaders: headersToHistoryEntries(snapshot.customHeaders))
    }

    func moveEvalRun(_ id: String, to collectionId: String?) async {
        do {
            try await evalRuns.moveRun(id, to: collectionId)
            let name =
                collectionId.flatMap { target in evalRuns.collections.first { $0.id == target }?.name }
                ?? L10n.string("collections.ungrouped")
            toasts.show(L10n.string("eval.movedToToast", ["name": name]))
        } catch {
            toasts.show(error.localizedDescription)
        }
    }

    func updateEvalResult(_ runnerId: String, _ update: (inout EvalRunResult) -> Void) {
        guard var result = evalResults[runnerId] else { return }
        update(&result)
        evalResults[runnerId] = result
        if var pending = pendingEvalRecord,
            let index = pending.results.firstIndex(where: { $0.runnerId == runnerId })
        {
            pending.results[index] = result
            pendingEvalRecord = pending
        }
        guard let id = lastSavedEvalId, var record = evalRuns.records.first(where: { $0.id == id }),
            let index = record.results.firstIndex(where: { $0.runnerId == runnerId })
        else { return }
        record.results[index] = result
        pendingEvalRecord = record
        Task { try? await evalRuns.save(record) }
    }

    func comparePromptAcrossModels() {
        evalComposer.apply(composer.snapshot)
        if let providerId = providers.selectedProviderId, let modelId = providers.selectedModelId {
            addEvalRunner(providerId: providerId, modelId: modelId)
        }
        evalError = nil
        evalCompareIds = []
        // A finished run keeps its judge scores when the request prompt is copied over, matching the web eval store.
        if evalExecutionRequest == nil && lastSavedEvalId == nil { judgeResult = nil }
        ui.mainView = .eval
        toasts.show(L10n.string("request.compareToast"))
    }

    func addEvalRunner(providerId: String, modelId: String) {
        guard let provider = providers.providers.first(where: { $0.id == providerId }) else { return }
        guard provider.models.contains(where: { $0.id == modelId }) else { return }
        guard !evalRunners.contains(where: { $0.providerId == provider.id && $0.modelId == modelId }) else { return }
        evalRunners.append(
            EvalRunner(
                providerId: provider.id, providerName: provider.name, modelId: modelId,
                label: "\(provider.name) / \(modelId)"))
    }
}
