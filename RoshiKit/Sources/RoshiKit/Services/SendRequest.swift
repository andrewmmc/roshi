import Foundation

public struct SendSession {
    public var providers: ProviderStore
    public var composer: ComposerStore
    public var response: ResponseStore
    public var history: HistoryStore
    public var environments: EnvironmentStore
    public var toasts: ToastStore
    public var client: LLMClient

    public init(
        providers: ProviderStore, composer: ComposerStore, response: ResponseStore, history: HistoryStore,
        environments: EnvironmentStore, toasts: ToastStore, client: LLMClient
    ) {
        self.providers = providers
        self.composer = composer
        self.response = response
        self.history = history
        self.environments = environments
        self.toasts = toasts
        self.client = client
    }

    @MainActor
    public func send() async {
        guard let provider = providers.selectedProvider else {
            response.failValidation(L10n.string("request.providerAndModelRequired"))
            return
        }
        guard let model = providers.selectedModel else {
            response.failValidation(L10n.string("request.providerAndModelRequired"))
            return
        }
        let interpolated = interpolateComposerFields(
            messages: filterComposerMessages(composer.messages), systemPrompt: composer.snapshot.systemPrompt,
            customHeaders: composer.snapshot.customHeaders, environment: environments.selectedEnvironment)
        if !interpolated.missingVariables.isEmpty {
            let notice = missingEnvironmentVariablesNotice(
                names: interpolated.missingVariables,
                hasEnvironment: environments.selectedEnvironment != nil)
            response.failValidation(notice.message, detail: notice.detail)
            return
        }
        if interpolated.messages.isEmpty {
            let message = L10n.string("request.messageRequired")
            response.failValidation(message)
            toasts.show(message)
            return
        }

        var fields = composer.snapshot.requestFields
        fields.messages = interpolated.messages
        fields.systemPrompt = interpolated.systemPrompt
        let compatibility = buildCompatibleRequestFromComposer(
            composer: fields, messages: interpolated.messages, model: model, provider: provider,
            selectedModelId: providers.selectedModelId)
        if !compatibility.blockingErrors.isEmpty {
            response.failValidation(compatibility.blockingErrors.joined(separator: "\n"))
            return
        }

        let request = compatibility.request
        response.startRequest(request, warnings: compatibility.warnings)
        let headers = headersToRecord(interpolated.customHeaders)
        do {
            let responseStore = response
            let result = try await client.send(
                SendRequestOptions(provider: provider, request: request, customHeaders: headers)
            ) { chunk in
                Task { @MainActor in
                    responseStore.appendStream(chunk.content)
                }
            }
            response.complete(result)
            composer.appendAssistantTurn(result.response.content)
            if let warning = result.warning, !response.compatibilityWarnings.contains(warning) {
                response.compatibilityWarnings.append(warning)
            }
            await saveHistory(provider: provider, request: request, result: result, error: nil)
        } catch is CancellationError {
            response.error = L10n.string("request.cancelled")
        } catch let error as RequestError {
            if let partial = error.partialResponse {
                response.response = partial
                response.rawRequest = error.rawRequest
                response.rawResponse = error.rawResponse
                response.requestUrl = error.requestUrl
                response.requestHeaders = error.requestHeaders
                response.responseHeaders = error.responseHeaders
                response.durationMs = error.durationMs
                response.statusCode = error.status
                response.error = L10n.string("response.responseInterrupted")
                response.errorDetail = providerErrorDetail(error.rawResponse) ?? error.message
                if !partial.content.isEmpty {
                    composer.appendAssistantTurn(partial.content)
                }
            } else {
                response.error = L10n.string("request.providerHttpError", ["status": String(error.status)])
                response.errorDetail = providerErrorDetail(error.rawResponse)
                response.rawRequest = error.rawRequest
                response.rawResponse = error.rawResponse
                response.requestUrl = error.requestUrl
                response.requestHeaders = error.requestHeaders
                response.responseHeaders = error.responseHeaders
                response.durationMs = error.durationMs
                response.statusCode = error.status
            }
            await saveHistory(
                provider: provider, request: request,
                result: SendRequestResult(
                    response: error.partialResponse
                        ?? NormalizedResponse(id: "", model: request.model, content: "", finishReason: nil, usage: nil),
                    rawRequest: error.rawRequest, rawResponse: error.rawResponse, requestUrl: error.requestUrl,
                    requestHeaders: error.requestHeaders, responseHeaders: error.responseHeaders,
                    durationMs: error.durationMs, statusCode: error.status),
                error: response.errorDetail ?? response.error)
        } catch {
            if let classified = classifiedTransportError(error) {
                response.error = classified.message
                response.errorDetail = classified.detail
                response.rawResponse = [
                    "type": .string(
                        classified.message == L10n.string("request.timedOut") ? "timeout" : "network_error"),
                    "message": .string(error.localizedDescription),
                ]
            } else {
                response.error = L10n.string("request.unexpectedError")
                response.errorDetail = toErrorMessage(error, fallback: error.localizedDescription)
            }
        }
        response.finish()
    }

    @MainActor
    private func saveHistory(
        provider: ProviderConfig, request: NormalizedRequest, result: SendRequestResult, error: String?
    ) async {
        let redactedHeaders = redactHeaders(result.requestHeaders, apiKey: provider.apiKey)
        let entry = HistoryEntry(
            providerId: provider.id, providerName: provider.name, modelId: request.model,
            collectionId: composer.snapshot.activeCollectionId, savedRequestId: composer.snapshot.activeSavedRequestId,
            request: request,
            customHeaders: redactHeaderEntries(
                headersToHistoryEntries(composer.snapshot.customHeaders), apiKey: provider.apiKey),
            rawRequest: result.rawRequest,
            requestUrl: redactApiKeyInString(result.requestUrl, apiKey: provider.apiKey),
            requestHeaders: redactedHeaders, responseHeaders: result.responseHeaders,
            response: result.response.content.isEmpty && error != nil ? nil : result.response,
            rawResponse: result.rawResponse, error: error, durationMs: Double(result.durationMs),
            statusCode: result.statusCode)
        do {
            _ = try await history.addEntry(entry)
        } catch {
            _ = toasts.show(L10n.string("request.historySaveFailed"), duration: 4)
        }
    }
}
