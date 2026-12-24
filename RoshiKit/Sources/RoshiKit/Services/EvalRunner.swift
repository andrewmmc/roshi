import Foundation

public let defaultJudgeRubric = """
    You are an impartial judge evaluating responses from multiple AI models.

    For each candidate response, score the following criteria from 1 (poor) to 5 (excellent):
    - helpfulness: does it actually answer the request?
    - accuracy: is it factually correct and free of hallucinations?
    - clarity: is it well-organized and easy to read?

    Then assign an "overall" 1-5 score and a one-sentence "rationale".
    Finally, pick the single best candidate as "winner".

    Respond with ONLY a JSON object in this exact shape and no extra commentary:
    {
      "scores": {
        "<candidateId>": {
          "helpfulness": 1-5,
          "accuracy": 1-5,
          "clarity": 1-5,
          "overall": 1-5,
          "rationale": "..."
        }
      },
      "winner": "<candidateId>"
    }
    """

/// Web eval rounds time to first token to a whole millisecond.
public func roundedEvalTTFT(_ elapsedSeconds: TimeInterval) -> Double {
    max(0, (elapsedSeconds * 1000).rounded())
}

public func tokensPerSecond(completionTokens: Int?, durationMs: Double?, ttftMs: Double?) -> Double? {
    guard let completionTokens, completionTokens > 0, let durationMs, durationMs > 0 else { return nil }
    let generationMs: Double
    if let ttftMs, ttftMs > 0, ttftMs < durationMs {
        generationMs = durationMs - ttftMs
    } else {
        generationMs = durationMs
    }
    guard generationMs > 0 else { return nil }
    return Double(completionTokens) / (generationMs / 1000)
}

func evalMetrics(
    response: NormalizedResponse?, durationMs: Double?, statusCode: Int?, ttftMs: Double?, pricing: ModelPricing?
) -> EvalMetrics {
    let prompt = response?.usage?.promptTokens
    let completion = response?.usage?.completionTokens
    return EvalMetrics(
        durationMs: durationMs, ttftMs: ttftMs,
        tokensPerSec: tokensPerSecond(completionTokens: completion, durationMs: durationMs, ttftMs: ttftMs),
        promptTokens: prompt, completionTokens: completion, totalTokens: response?.usage?.totalTokens,
        costUsd: estimateCostUsd(pricing: pricing, promptTokens: prompt, completionTokens: completion),
        responseChars: response?.content.count, finishReason: response?.finishReason, statusCode: statusCode)
}

public struct EvalRunnerEngine: Sendable {
    public var client: LLMClient

    public init(client: LLMClient) { self.client = client }

    public func run(
        runners: [EvalRunner], providers: [ProviderConfig], request: EvalSharedRequest,
        onUpdate: @escaping @Sendable (EvalRunResult) async -> Void
    ) async -> [EvalRunResult] {
        await withTaskGroup(of: (Int, EvalRunResult).self) { group in
            for (index, runner) in runners.enumerated() {
                group.addTask {
                    (
                        index,
                        await self.runOne(runner: runner, providers: providers, request: request, onUpdate: onUpdate)
                    )
                }
            }
            var results = Array(repeating: EvalRunResult(runnerId: ""), count: runners.count)
            for await (index, result) in group { results[index] = result }
            return results
        }
    }

    private func runOne(
        runner: EvalRunner, providers: [ProviderConfig], request: EvalSharedRequest,
        onUpdate: @escaping @Sendable (EvalRunResult) async -> Void
    ) async -> EvalRunResult {
        guard let provider = providers.first(where: { $0.id == runner.providerId }) else {
            let result = EvalRunResult(
                runnerId: runner.id, status: .error,
                error: L10n.string("eval.providerNotFound", ["id": runner.providerId]))
            await onUpdate(result)
            return result
        }
        let model = provider.models.first { $0.id == runner.modelId }
        let base = buildNormalizedRequestForRunner(request, modelId: runner.modelId)
        let fields = ComposerRequestFields(
            messages: base.messages, systemPrompt: base.systemPrompt ?? "", temperature: request.temperature,
            maxTokens: request.maxTokens, topP: request.topP, topK: request.topK,
            frequencyPenalty: request.frequencyPenalty, presencePenalty: request.presencePenalty,
            paramEnabled: paramEnabledFromRequest(base), stream: request.stream,
            thinkingEnabled: request.thinkingEnabled ?? false,
            thinkingBudgetTokens: request.thinkingBudgetTokens ?? 0, effort: request.effort ?? "",
            reasoningMode: request.reasoningMode ?? "", verbosity: request.verbosity ?? "")
        let compatibility = buildCompatibleRequestFromComposer(
            composer: fields, messages: base.messages, model: model, provider: provider,
            selectedModelId: runner.modelId,
            streamOverride: request.stream)
        let normalized = compatibility.request
        let inProgress = EvalRunResult(runnerId: runner.id, status: normalized.stream ? .streaming : .pending)
        await onUpdate(inProgress)

        let started = Date()
        let ttft = TTFTBox()
        let streamed = ContentBox()
        do {
            let sendResult = try await client.send(
                SendRequestOptions(
                    provider: provider, request: normalized, customHeaders: headersToRecord(request.customHeaders))
            ) { chunk in
                if ttft.value == nil, !chunk.content.isEmpty {
                    ttft.value = roundedEvalTTFT(Date().timeIntervalSince(started))
                }
                streamed.value += chunk.content
                var partial = EvalRunResult(runnerId: runner.id, status: .streaming, content: streamed.value)
                partial.metrics.ttftMs = ttft.value
                await onUpdate(partial)
            }
            let result = EvalRunResult(
                runnerId: runner.id, status: sendResult.warning == nil ? .success : .partial,
                content: sendResult.response.content, warning: sendResult.warning,
                metrics: evalMetrics(
                    response: sendResult.response, durationMs: Double(sendResult.durationMs),
                    statusCode: sendResult.statusCode, ttftMs: ttft.value, pricing: model?.pricing))
            await onUpdate(result)
            return result
        } catch is CancellationError {
            let result = EvalRunResult(
                runnerId: runner.id, status: .cancelled, content: streamed.value, error: L10n.string("eval.cancelled"),
                metrics: EvalMetrics(ttftMs: ttft.value))
            await onUpdate(result)
            return result
        } catch let error as RequestError {
            if let partial = error.partialResponse {
                let content = partial.content.isEmpty ? streamed.value : partial.content
                let result = EvalRunResult(
                    runnerId: runner.id, status: .partial, content: content,
                    error: L10n.string("eval.streamInterrupted", ["detail": error.message]),
                    metrics: evalMetrics(
                        response: partial, durationMs: Double(error.durationMs), statusCode: error.status,
                        ttftMs: ttft.value, pricing: model?.pricing))
                await onUpdate(result)
                return result
            }
            let result = EvalRunResult(
                runnerId: runner.id, status: .error, content: streamed.value, error: error.message,
                metrics: evalMetrics(
                    response: nil, durationMs: Double(error.durationMs), statusCode: error.status, ttftMs: ttft.value,
                    pricing: model?.pricing))
            await onUpdate(result)
            return result
        } catch {
            let result = EvalRunResult(
                runnerId: runner.id, status: .error, content: streamed.value,
                error: L10n.string("eval.unknownError", ["detail": error.localizedDescription]),
                metrics: EvalMetrics(ttftMs: ttft.value))
            await onUpdate(result)
            return result
        }
    }

    public func judge(
        config: JudgeConfig, providers: [ProviderConfig], request: EvalSharedRequest, runners: [EvalRunner],
        results: [EvalRunResult]
    ) async -> JudgeResult {
        guard config.enabled, let selection = config.runner else {
            return JudgeResult(
                scores: [:], winnerRunnerId: nil, rawContent: "", error: L10n.string("eval.judgeNotEnabled"))
        }
        guard let provider = providers.first(where: { $0.id == selection.providerId }) else {
            return JudgeResult(
                scores: [:], winnerRunnerId: nil, rawContent: "", error: L10n.string("eval.judgeProviderNotFound"))
        }
        guard !provider.apiKey.isEmpty else {
            return JudgeResult(
                scores: [:], winnerRunnerId: nil, rawContent: "", error: L10n.string("eval.judgeProviderNoApiKey"))
        }
        let candidates = runners.compactMap { runner -> (EvalRunner, EvalRunResult)? in
            guard let result = results.first(where: { $0.runnerId == runner.id }), result.status == .success,
                !result.content.isEmpty
            else { return nil }
            return (runner, result)
        }
        guard !candidates.isEmpty else {
            return JudgeResult(
                scores: [:], winnerRunnerId: nil, rawContent: "", error: L10n.string("eval.noSuccessfulCandidates"))
        }
        let rubric = config.rubric.isEmpty ? defaultJudgeRubric : config.rubric
        let judgeRequest = NormalizedRequest(
            messages: [
                NormalizedMessage(role: .user, content: judgeUserContent(request: request, candidates: candidates))
            ],
            model: selection.modelId, temperature: 0, stream: false, systemPrompt: rubric)
        do {
            let sendResult = try await client.send(SendRequestOptions(provider: provider, request: judgeRequest))
            return parseJudgeContent(sendResult.response.content, candidateIds: candidates.map(\.0.id))
        } catch is CancellationError {
            return JudgeResult(
                scores: [:], winnerRunnerId: nil, rawContent: "", error: L10n.string("eval.judgeRunCancelled"))
        } catch {
            let detail = (error as? RequestError)?.message ?? error.localizedDescription
            return JudgeResult(
                scores: [:], winnerRunnerId: nil, rawContent: "",
                error: L10n.string("eval.judgeCallFailed", ["detail": detail]))
        }
    }
}

private final class TTFTBox: @unchecked Sendable {
    var value: Double?
}

private final class ContentBox: @unchecked Sendable {
    var value = ""
}

func judgeUserContent(request: EvalSharedRequest, candidates: [(EvalRunner, EvalRunResult)]) -> String {
    var parts: [String] = []
    if !request.systemPrompt.isEmpty { parts.append("(system) \(request.systemPrompt)") }
    for message in request.messages where !message.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        parts.append("(\(message.role.rawValue)) \(message.content)")
    }
    let blocks = candidates.enumerated().map { index, pair in
        let label = String(UnicodeScalar(65 + index)!)
        return "# Candidate \(label) (id: \(pair.0.id))\nModel: \(pair.0.label)\n\n\(pair.1.content)"
    }.joined(separator: "\n\n---\n\n")
    return [
        "You will receive the original prompt and several candidate responses.",
        "Apply the rubric and respond with ONLY the JSON object described.",
        "",
        "## Original prompt",
        parts.joined(separator: "\n"),
        "",
        "## Candidate responses",
        blocks,
        "",
        "IMPORTANT: keys of the \"scores\" object MUST be the exact candidate ids above.",
    ].joined(separator: "\n")
}

public func parseJudgeContent(_ content: String, candidateIds: [String]) -> JudgeResult {
    guard let json = extractJudgeJSON(content) else {
        return JudgeResult(
            scores: [:], winnerRunnerId: nil, rawContent: content, error: L10n.string("eval.judgeNonJson"))
    }
    guard let parsed = try? JSONValue.parse(json) else {
        return JudgeResult(
            scores: [:], winnerRunnerId: nil, rawContent: content,
            error: L10n.string("eval.judgeJsonParseFailed", ["detail": "invalid JSON"]))
    }
    guard case .object = parsed else {
        return invalidJudge(content, L10n.string("eval.judgeJsonNotObject"))
    }
    guard let rawScores = parsed["scores"], case .object = rawScores else {
        return invalidJudge(content, L10n.string("eval.judgeScoresNotObject"))
    }
    var scores: [String: JudgeCriterionScore] = [:]
    for id in candidateIds {
        guard let entry = rawScores[id], case .object = entry else {
            return invalidJudge(content, L10n.string("eval.judgeMissingCandidateScore", ["candidateId": id]))
        }
        var values: [String: Double] = [:]
        for criterion in ["helpfulness", "accuracy", "clarity", "overall"] {
            guard let value = entry[criterion]?.doubleValue, value.isFinite else {
                return invalidJudge(
                    content, L10n.string("eval.judgeScoreNotFinite", ["candidateId": id, "criterion": criterion]))
            }
            if value < 1 || value > 5 {
                return invalidJudge(
                    content, L10n.string("eval.judgeScoreOutOfRange", ["candidateId": id, "criterion": criterion]))
            }
            values[criterion] = value
        }
        guard let rationale = entry["rationale"]?.stringValue else {
            return invalidJudge(content, L10n.string("eval.judgeInvalidRationale", ["candidateId": id]))
        }
        scores[id] = JudgeCriterionScore(
            helpfulness: values["helpfulness"]!, accuracy: values["accuracy"]!, clarity: values["clarity"]!,
            overall: values["overall"]!, rationale: rationale.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    guard let winner = parsed["winner"]?.stringValue, scores[winner] != nil else {
        return invalidJudge(content, L10n.string("eval.judgeInvalidWinner"))
    }
    let highest = scores.values.map(\.overall).max() ?? 0
    if scores[winner]!.overall < highest {
        return invalidJudge(content, L10n.string("eval.judgeWinnerScoreMismatch", ["winner": winner]))
    }
    return JudgeResult(scores: scores, winnerRunnerId: winner, rawContent: content, error: nil)
}

func invalidJudge(_ content: String, _ error: String) -> JudgeResult {
    JudgeResult(scores: [:], winnerRunnerId: nil, rawContent: content, error: error)
}

func extractJudgeJSON(_ text: String) -> String? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if let match = trimmed.range(of: #"```(?:json)?\s*([\s\S]*?)```"#, options: [.regularExpression, .caseInsensitive])
    {
        var inner = String(trimmed[match])
        inner = inner.replacingOccurrences(
            of: #"^```(?:json)?\s*"#, with: "", options: [.regularExpression, .caseInsensitive])
        inner = inner.replacingOccurrences(of: #"```$"#, with: "", options: .regularExpression)
        return inner.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    guard let start = trimmed.firstIndex(of: "{"), let end = trimmed.lastIndex(of: "}"), end > start else { return nil }
    return String(trimmed[start...end])
}
