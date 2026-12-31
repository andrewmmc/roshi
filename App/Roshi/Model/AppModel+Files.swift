import AppKit
import RoshiKit
import UniformTypeIdentifiers

extension AppModel {
    func exportCurrentRequest() {
        let data = CurrentRequestExport(
            sentRequest: response.sentRequest, response: response.response, rawRequest: response.rawRequest,
            rawResponse: response.rawResponse, requestUrl: response.requestUrl, requestHeaders: response.requestHeaders,
            responseHeaders: response.responseHeaders, error: response.error,
            durationMs: response.durationMs.map(Double.init), statusCode: response.statusCode)
        if let file = try? currentRequestExportFile(data, providers: providers.providers) { export(file) }
    }

    func attachFile(to index: Int) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = supportedFileAccept.compactMap { UTType(filenameExtension: $0) }
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard isSupportedAttachmentFilename(url.lastPathComponent) else { continue }
            let byteCount = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if byteCount > maxAttachmentBytes {
                toasts.show(L10n.string("request.attachmentTooLarge"))
                continue
            }
            guard let data = try? Data(contentsOf: url) else {
                toasts.show(L10n.string("request.attachmentReadError"))
                continue
            }
            if data.count > maxAttachmentBytes {
                toasts.show(L10n.string("request.attachmentTooLarge"))
                continue
            }
            let mime = guessMimeType(url.lastPathComponent)
            let uri = "data:\(mime);base64,\(data.base64EncodedString())"
            workspaceComposer.addAttachment(
                messageIndex: index,
                MessageAttachment(filename: url.lastPathComponent, mimeType: mime, data: uri))
        }
    }

    func attachURL(_ raw: String, to index: Int, composer: ComposerStore) {
        guard let attachment = urlMessageAttachment(raw) else { return }
        composer.addAttachment(messageIndex: index, attachment)
    }

    func export(_ file: ExportFile) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = file.filename
        panel.allowedContentTypes = [UTType(filenameExtension: file.fileExtension) ?? .json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? file.contents.write(to: url, atomically: true, encoding: .utf8)
    }

    func importProviders() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let json: JSONValue
        do {
            json = try JSONValue.parse(data: Data(contentsOf: url))
        } catch {
            let detail = (error as? JSONParseError)?.description ?? error.localizedDescription
            toasts.show(L10n.string("common.importFailed", ["detail": detail]))
            return
        }
        let items = json["data"]?.arrayValue ?? json.arrayValue ?? []
        Task {
            var imported = 0
            var failure: String?
            for item in items {
                guard let encoded = try? JSONEncoder().encode(item),
                    var provider = try? RoshiJSON.decode(ProviderConfig.self, from: encoded)
                else { continue }
                provider.id = makeID()
                provider.isBuiltIn = false
                if provider.apiKey == redactedValue { provider.apiKey = "" }
                do {
                    _ = try await providers.addProvider(provider)
                    imported += 1
                } catch {
                    failure =
                        error.localizedDescription == "MAX_CUSTOM_PROVIDERS"
                        ? L10n.string("providers.customLimit", ["count": String(maxCustomProviders)])
                        : error.localizedDescription
                    break
                }
            }
            if let failure {
                toasts.show(failure)
            } else if imported == 0 {
                toasts.show(L10n.string("common.importFailed", ["detail": L10n.string("common.unknown")]))
            } else {
                toasts.show(L10n.string("common.import"))
            }
        }
    }

    func exportGeneratedCode() {
        guard case .snippet(let code) = codeGeneration(), !code.isEmpty else { return }
        let label = codeLanguage == .python ? "Python" : "Node"
        export(codeSnippetExportFile(code: code, label: label))
    }

    func exportCurrentEvalRun(csv: Bool) {
        guard !evalRunning, let record = currentEvalExportRecord() else { return }
        if csv {
            if let file = try? evalRunCSVExportFile(record, providers: providers.providers) { export(file) }
        } else if let file = try? evalRunJSONExportFile(record, providers: providers.providers) {
            export(file)
        }
    }
}
