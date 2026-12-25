import Foundation

public enum CodeLanguage: String, Sendable, CaseIterable {
    case node, python, curl
}

/// Generate a runnable snippet from the same adapter body the live request uses,
/// so generated code cannot drift from what Roshi sends.
public func generateCode(
    language: CodeLanguage, provider: ProviderConfig, request: NormalizedRequest, customHeaders: OrderedHeaders?
) -> String {
    let adapter = adapter(for: provider, model: request.model)
    let builtURL = adapter.buildRequestUrl(provider, request: request)
    let url =
        redactUrlQueryParams(redactApiKeyInString(builtURL, apiKey: provider.apiKey) ?? builtURL) ?? builtURL
    var headers = adapter.buildRequestHeaders(
        provider, customHeaders: mergeHeaderRecords(provider.customHeaders, customHeaders))
    let body = adapter.buildRequestBody(request, provider: provider)
    let redacted = redactHeaders(headers, apiKey: provider.apiKey) ?? headers
    headers = redacted
    switch language {
    case .curl:
        return buildCurlCommand(url: url, headers: headers, body: body) ?? ""
    case .node:
        return nodeSnippet(url: url, headers: headers, body: body, stream: request.stream)
    case .python:
        return pythonSnippet(url: url, headers: headers, body: body, stream: request.stream)
    }
}

private func nodeSnippet(url: String, headers: OrderedHeaders, body: JSONValue, stream: Bool) -> String {
    let headerLines = headers.map { "    \(jsonString($0.key)): \(headerValue($0.key, $0.value, language: .node))," }
        .joined(separator: "\n")
    let read =
        stream
        ? """
        const reader = response.body.getReader();
        const decoder = new TextDecoder();
        while (true) {
          const { done, value } = await reader.read();
          if (done) break;
          process.stdout.write(decoder.decode(value));
        }
        """
        : "  console.log(await response.json());"
    return """
        const response = await fetch(\(jsonString(url)), {
          method: "POST",
          headers: {
        \(headerLines)
          },
          body: JSON.stringify(\(body.serialized())),
        });
        \(read)
        """
}

private func pythonSnippet(url: String, headers: OrderedHeaders, body: JSONValue, stream: Bool) -> String {
    let headerLines = headers.map { "    \(jsonString($0.key)): \(headerValue($0.key, $0.value, language: .python))," }
        .joined(separator: "\n")
    let read =
        stream
        ? """
        with requests.post(url, headers=headers, json=payload, stream=True) as response:
            response.raise_for_status()
            for line in response.iter_lines():
                if line:
                    print(line.decode())
        """
        : """
        response = requests.post(url, headers=headers, json=payload)
        response.raise_for_status()
        print(response.json())
        """
    return """
        import os
        import requests

        url = \(jsonString(url))
        headers = {
        \(headerLines)
        }
        payload = \(pythonLiteral(body))
        \(read)
        """
}

private func headerValue(_ key: String, _ value: String, language: CodeLanguage) -> String {
    let lowered = key.lowercased()
    let secret =
        value.contains("[REDACTED]") || lowered == "authorization" || lowered.contains("api-key")
        || lowered.contains("api_key")
    if secret {
        return language == .python ? "os.environ.get(\"API_KEY\")" : "process.env.API_KEY"
    }
    return jsonString(value)
}

private func jsonString(_ value: String) -> String {
    JSONValue.string(value).serialized()
}

private func pythonLiteral(_ value: JSONValue) -> String {
    switch value {
    case .null: return "None"
    case .bool(let flag): return flag ? "True" : "False"
    case .int(let number): return String(number)
    case .double(let number): return String(number)
    case .string(let string): return jsonString(string)
    case .array(let items): return "[\(items.map(pythonLiteral).joined(separator: ", "))]"
    case .object(let object):
        let pairs = object.entries.map { "\(jsonString($0.key)): \(pythonLiteral($0.value))" }
        return "{\(pairs.joined(separator: ", "))}"
    }
}
