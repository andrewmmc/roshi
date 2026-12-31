import Foundation

func openAIPythonSnippet(provider: ProviderConfig, request: NormalizedRequest, customHeaders: OrderedHeaders?) -> String
{
    let isResponses = usesOpenAIResponsesApi(provider, model: request.model)
    let isOpenRouter = isOpenRouterProvider(provider)
    var kwargs = ["    model=\"\(request.model)\","]
    if isResponses {
        if let system = trimmed(request.systemPrompt) {
            kwargs.append("    instructions=\(escapeCodeString(system)),")
        }
        appendPythonNumber(&kwargs, "temperature", request.temperature)
        if let maxTokens = request.maxTokens { kwargs.append("    max_output_tokens=\(maxTokens),") }
        appendPythonNumber(&kwargs, "top_p", request.topP)
        kwargs.append("    input=[")
        kwargs.append(contentsOf: pythonResponsesInputs(request.messages))
        kwargs.append("    ],")
        var reasoning: [String] = []
        if let effort = request.effort, !effort.isEmpty { reasoning.append("\"effort\": \"\(effort)\"") }
        if let mode = request.reasoningMode, !mode.isEmpty { reasoning.append("\"mode\": \"\(mode)\"") }
        if !reasoning.isEmpty { kwargs.append("    reasoning={\(reasoning.joined(separator: ", "))},") }
        if let verbosity = request.verbosity, !verbosity.isEmpty {
            kwargs.append("    text={\"verbosity\": \"\(verbosity)\"},")
        }
    } else if !isOpenRouter && isOpenAIReasoningModel(request.model) {
        if let effort = request.effort { kwargs.append("    reasoning_effort=\"\(effort)\",") }
        if supportsOpenAINonReasoningSampling(request.model, effort: request.effort) {
            appendPythonNumber(&kwargs, "temperature", request.temperature)
            appendPythonNumber(&kwargs, "top_p", request.topP)
        }
        if let maxTokens = request.maxTokens { kwargs.append("    max_completion_tokens=\(maxTokens),") }
        kwargs.append("    messages=[")
        kwargs.append(contentsOf: pythonChatMessages(request))
        kwargs.append("    ],")
    } else {
        if isOpenRouter, let effort = request.effort {
            kwargs.append("    extra_body={\"reasoning\": {\"effort\": \"\(effort)\"}},")
        }
        appendPythonNumber(&kwargs, "temperature", request.temperature)
        if let maxTokens = request.maxTokens { kwargs.append("    max_tokens=\(maxTokens),") }
        appendPythonNumber(&kwargs, "top_p", request.topP)
        appendPythonNumber(&kwargs, "frequency_penalty", request.frequencyPenalty)
        appendPythonNumber(&kwargs, "presence_penalty", request.presencePenalty)
        kwargs.append("    messages=[")
        kwargs.append(contentsOf: pythonChatMessages(request))
        kwargs.append("    ],")
    }
    if request.stream {
        kwargs.append("    stream=True,")
        if !isResponses { kwargs.append("    stream_options={\"include_usage\": True},") }
    }

    let clientArgs = openAIPythonClientArgs(provider, customHeaders: customHeaders)
    let clientArgsText = clientArgs.isEmpty ? "" : "\n" + clientArgs.joined(separator: ",\n") + "\n"
    let importLine =
        provider.auth.type == .apiKeyHeader ? "import os\n\nfrom openai import OpenAI" : "from openai import OpenAI"
    if isResponses && request.stream {
        return """
            \(importLine)

            client = OpenAI(\(clientArgsText))

            stream = client.responses.create(
            \(kwargs.joined(separator: "\n"))
            )

            for event in stream:
                if event.type == "response.output_text.delta":
                    print(event.delta, end="", flush=True)

            """
    }
    if isResponses {
        return """
            \(importLine)

            client = OpenAI(\(clientArgsText))

            response = client.responses.create(
            \(kwargs.joined(separator: "\n"))
            )

            content = response.output_text

            """
    }
    if request.stream {
        return """
            \(importLine)

            client = OpenAI(\(clientArgsText))

            stream = client.chat.completions.create(
            \(kwargs.joined(separator: "\n"))
            )

            for chunk in stream:
                content = chunk.choices[0].delta.content
                if content is not None:
                    print(content, end="", flush=True)

            """
    }
    return """
        \(importLine)

        client = OpenAI(\(clientArgsText))

        response = client.chat.completions.create(
        \(kwargs.joined(separator: "\n"))
        )

        content = response.choices[0].message.content

        """
}

func openAINodeSnippet(provider: ProviderConfig, request: NormalizedRequest, customHeaders: OrderedHeaders?) -> String {
    let isResponses = usesOpenAIResponsesApi(provider, model: request.model)
    let isOpenRouter = isOpenRouterProvider(provider)
    var args = ["  model: \"\(request.model)\","]
    if isResponses {
        if let system = trimmed(request.systemPrompt) {
            args.append("  instructions: \(escapeCodeString(system)),")
        }
        appendNodeNumber(&args, "temperature", request.temperature)
        if let maxTokens = request.maxTokens { args.append("  max_output_tokens: \(maxTokens),") }
        appendNodeNumber(&args, "top_p", request.topP)
        args.append("  input: [")
        args.append(contentsOf: nodeResponsesInputs(request.messages))
        args.append("  ],")
        var reasoning: [String] = []
        if let effort = request.effort, !effort.isEmpty { reasoning.append("effort: \"\(effort)\"") }
        if let mode = request.reasoningMode, !mode.isEmpty { reasoning.append("mode: \"\(mode)\"") }
        if !reasoning.isEmpty { args.append("  reasoning: { \(reasoning.joined(separator: ", ")) },") }
        if let verbosity = request.verbosity, !verbosity.isEmpty {
            args.append("  text: { verbosity: \"\(verbosity)\" },")
        }
    } else if !isOpenRouter && isOpenAIReasoningModel(request.model) {
        if let effort = request.effort { args.append("  reasoning_effort: \"\(effort)\",") }
        if supportsOpenAINonReasoningSampling(request.model, effort: request.effort) {
            appendNodeNumber(&args, "temperature", request.temperature)
            appendNodeNumber(&args, "top_p", request.topP)
        }
        if let maxTokens = request.maxTokens { args.append("  max_completion_tokens: \(maxTokens),") }
        args.append("  messages: [")
        args.append(contentsOf: nodeChatMessages(request))
        args.append("  ],")
    } else {
        if isOpenRouter, let effort = request.effort {
            args.append("  reasoning: { effort: \"\(effort)\" },")
        }
        appendNodeNumber(&args, "temperature", request.temperature)
        if let maxTokens = request.maxTokens { args.append("  max_tokens: \(maxTokens),") }
        appendNodeNumber(&args, "top_p", request.topP)
        appendNodeNumber(&args, "frequency_penalty", request.frequencyPenalty)
        appendNodeNumber(&args, "presence_penalty", request.presencePenalty)
        args.append("  messages: [")
        args.append(contentsOf: nodeChatMessages(request))
        args.append("  ],")
    }
    if request.stream {
        args.append("  stream: true,")
        if !isResponses { args.append("  stream_options: { include_usage: true },") }
    }

    let clientArgs = openAINodeClientArgs(provider, customHeaders: customHeaders)
    let clientArgsText = clientArgs.isEmpty ? "" : "\n" + clientArgs.joined(separator: "\n") + "\n"
    if isResponses && request.stream {
        return """
            import OpenAI from "openai";

            const client = new OpenAI({\(clientArgsText)});

            const stream = await client.responses.create({
            \(args.joined(separator: "\n"))
            });

            for await (const event of stream) {
              if (event.type === "response.output_text.delta") {
                process.stdout.write(event.delta);
              }
            }

            """
    }
    if isResponses {
        return """
            import OpenAI from "openai";

            const client = new OpenAI({\(clientArgsText)});

            const response = await client.responses.create({
            \(args.joined(separator: "\n"))
            });

            const content = response.output_text;

            """
    }
    if request.stream {
        return """
            import OpenAI from "openai";

            const client = new OpenAI({\(clientArgsText)});

            const stream = await client.chat.completions.create({
            \(args.joined(separator: "\n"))
            });

            for await (const chunk of stream) {
              const content = chunk.choices[0]?.delta?.content;
              if (content) {
                process.stdout.write(content);
              }
            }

            """
    }
    return """
        import OpenAI from "openai";

        const client = new OpenAI({\(clientArgsText)});

        const response = await client.chat.completions.create({
        \(args.joined(separator: "\n"))
        });

        const content = response.choices[0].message.content;

        """
}

func anthropicPythonSnippet(request: NormalizedRequest) -> String {
    var kwargs = [
        "    model=\"\(request.model)\",",
        "    max_tokens=\(request.maxTokens ?? getAnthropicDefaultMaxTokens(request.model)),",
        "    messages=[",
    ]
    kwargs.append(contentsOf: pythonAnthropicMessages(request.messages))
    kwargs.append("    ],")
    if let system = trimmed(request.systemPrompt) {
        kwargs.append("    system=\(escapeCodeString(system)),")
    }
    if !anthropicRejectsSamplingParams(request.model) && request.thinking?.enabled != true {
        if let temperature = request.temperature {
            kwargs.append("    temperature=\(codegenNumber(min(temperature, 1))),")
        } else if let topP = request.topP {
            kwargs.append("    top_p=\(codegenNumber(topP)),")
        }
        if let topK = request.topK, topK > 0 { kwargs.append("    top_k=\(topK),") }
    }
    kwargs.append(contentsOf: anthropicPythonThinking(request))
    if request.stream { kwargs.append("    stream=True,") }
    if request.stream {
        return """
            import anthropic

            client = anthropic.Anthropic()

            with client.messages.stream(
            \(kwargs.joined(separator: "\n"))
            ) as stream:
                for text in stream.text_stream:
                    print(text, end="", flush=True)

            """
    }
    return """
        import anthropic

        client = anthropic.Anthropic()

        message = client.messages.create(
        \(kwargs.joined(separator: "\n"))
        )

        content = "".join(block.text for block in message.content if block.type == "text")

        """
}

func anthropicNodeSnippet(provider: ProviderConfig, request: NormalizedRequest, customHeaders: OrderedHeaders?)
    -> String
{
    var args = [
        "  model: \"\(request.model)\",",
        "  max_tokens: \(request.maxTokens ?? getAnthropicDefaultMaxTokens(request.model)),",
        "  messages: [",
    ]
    args.append(contentsOf: nodeAnthropicMessages(request.messages))
    args.append("  ],")
    if let system = trimmed(request.systemPrompt) {
        args.append("  system: \(escapeCodeString(system)),")
    }
    if !anthropicRejectsSamplingParams(request.model) && request.thinking?.enabled != true {
        if let temperature = request.temperature {
            args.append("  temperature: \(codegenNumber(min(temperature, 1))),")
        } else if let topP = request.topP {
            args.append("  top_p: \(codegenNumber(topP)),")
        }
        if let topK = request.topK, topK > 0 { args.append("  top_k: \(topK),") }
    }
    args.append(contentsOf: anthropicNodeThinking(request))
    if request.stream { args.append("  stream: true,") }

    let headers = codegenCustomHeaders(provider, customHeaders: customHeaders)
    let headerBlock =
        headers.isEmpty
        ? ""
        : "\n  defaultHeaders: {\n"
            + headers.map { "    \"\($0.0)\": \(escapeCodeString($0.1))," }.joined(separator: "\n")
            + "\n  },"
    if request.stream {
        return """
            import Anthropic from "@anthropic-ai/sdk";

            const client = new Anthropic({\(headerBlock)
            });

            const stream = client.messages.stream({
            \(args.joined(separator: "\n"))
            });

            for await (const event of stream) {
              if (
                event.type === "content_block_delta" &&
                event.delta.type === "text_delta"
              ) {
                process.stdout.write(event.delta.text);
              }
            }

            """
    }
    return """
        import Anthropic from "@anthropic-ai/sdk";

        const client = new Anthropic({\(headerBlock)
        });

        const message = await client.messages.create({
        \(args.joined(separator: "\n"))
        });

        const content = message.content
          .filter((block) => block.type === "text")
          .map((block) => block.text)
          .join("");

        """
}

func geminiPythonSnippet(request: NormalizedRequest) -> String {
    var contents: [String] = []
    for message in filterComposerMessages(request.messages) {
        if message.role == .user {
            contents.append("    \(escapeCodeString(message.content)),")
        } else {
            contents.append(
                "    types.Content(role=\"model\", parts=[types.Part.from_text(text=\(escapeCodeString(message.content)))]),"
            )
        }
    }
    var config: [String] = []
    appendPythonConfig(&config, "temperature", request.temperature)
    if let maxTokens = request.maxTokens { config.append("        max_output_tokens=\(maxTokens),") }
    appendPythonConfig(&config, "top_p", request.topP)
    if let topK = request.topK, topK > 0 { config.append("        top_k=\(topK),") }
    appendPythonConfig(&config, "frequency_penalty", request.frequencyPenalty)
    appendPythonConfig(&config, "presence_penalty", request.presencePenalty)
    if let thinking = getGeminiThinkingConfig(
        model: request.model, thinking: request.thinking, effort: request.effort)
    {
        switch thinking {
        case .level(let level):
            config.append("        thinking_config=types.ThinkingConfig(thinking_level=\"\(level)\"),")
        case .budget(let budget):
            config.append("        thinking_config=types.ThinkingConfig(thinking_budget=\(budget)),")
        }
    }
    var kwargs = ["    model=\"\(request.model)\",", "    contents=["]
    kwargs.append(contentsOf: contents)
    kwargs.append("    ],")
    if !config.isEmpty {
        kwargs.append("    config=types.GenerateContentConfig(")
        kwargs.append(contentsOf: config)
        kwargs.append("    ),")
    }
    if let system = trimmed(request.systemPrompt) {
        kwargs.append("    system_instruction=\(escapeCodeString(system)),")
    }
    if request.stream {
        return """
            from google import genai
            from google.genai import types

            client = genai.Client()

            for chunk in client.models.generate_content_stream(
            \(kwargs.joined(separator: "\n"))
            ):
                print(chunk.text, end="", flush=True)

            """
    }
    return """
        from google import genai
        from google.genai import types

        client = genai.Client()

        response = client.models.generate_content(
        \(kwargs.joined(separator: "\n"))
        )

        content = response.text

        """
}

func geminiNodeSnippet(request: NormalizedRequest) -> String {
    var contents: [String] = []
    for message in filterComposerMessages(request.messages) {
        if message.role == .user {
            contents.append("    \(escapeCodeString(message.content)),")
        } else {
            contents.append("    { role: \"model\", parts: [{ text: \(escapeCodeString(message.content)) }] },")
        }
    }
    var config: [String] = []
    appendNodeConfig(&config, "temperature", request.temperature)
    if let maxTokens = request.maxTokens { config.append("      maxOutputTokens: \(maxTokens),") }
    appendNodeConfig(&config, "topP", request.topP)
    if let topK = request.topK, topK > 0 { config.append("      topK: \(topK),") }
    appendNodeConfig(&config, "frequencyPenalty", request.frequencyPenalty)
    appendNodeConfig(&config, "presencePenalty", request.presencePenalty)
    if let thinking = getGeminiThinkingConfig(
        model: request.model, thinking: request.thinking, effort: request.effort)
    {
        switch thinking {
        case .level(let level):
            config.append("      thinkingConfig: { thinkingLevel: \"\(level)\" },")
        case .budget(let budget):
            config.append("      thinkingConfig: { thinkingBudget: \(budget) },")
        }
    }
    var args = ["    model: \"\(request.model)\",", "    contents: ["]
    args.append(contentsOf: contents)
    args.append("    ],")
    if !config.isEmpty {
        args.append("    config: {")
        args.append(contentsOf: config)
        args.append("    },")
    }
    let systemLine =
        trimmed(request.systemPrompt).map { "\n    systemInstruction: \(escapeCodeString($0))," } ?? ""
    if request.stream {
        return """
            import { GoogleGenAI } from "@google/genai";

            const ai = new GoogleGenAI({});

            const response = await ai.models.generateContentStream({
            \(args.joined(separator: "\n"))\(systemLine)
            });

            for await (const chunk of response) {
              process.stdout.write(chunk.text ?? "");
            }

            """
    }
    return """
        import { GoogleGenAI } from "@google/genai";

        const ai = new GoogleGenAI({});

        const response = await ai.models.generateContent({
        \(args.joined(separator: "\n"))\(systemLine)
        });

        const content = response.text;

        """
}

private func openAIPythonClientArgs(_ provider: ProviderConfig, customHeaders: OrderedHeaders?) -> [String] {
    var args: [String] = []
    if provider.baseUrl != "https://api.openai.com/v1" {
        args.append("    base_url=\"\(trimTrailingSlash(provider.baseUrl))\"")
    }
    let headers = openAICodegenHeaders(provider, customHeaders: customHeaders)
    if !headers.isEmpty {
        let pairs = headers.map { key, value in
            value == apiKeyPlaceholder
                ? "\"\(key)\": os.environ.get(\"API_KEY\")" : "\"\(key)\": \(escapeCodeString(value))"
        }
        args.append("    default_headers={\(pairs.joined(separator: ", "))}")
    }
    return args
}

private func openAINodeClientArgs(_ provider: ProviderConfig, customHeaders: OrderedHeaders?) -> [String] {
    var args: [String] = []
    if provider.baseUrl != "https://api.openai.com/v1" {
        args.append("  baseURL: \"\(trimTrailingSlash(provider.baseUrl))\",")
    }
    let headers = openAICodegenHeaders(provider, customHeaders: customHeaders)
    if !headers.isEmpty {
        args.append("  defaultHeaders: {")
        for (key, value) in headers {
            args.append(
                value == apiKeyPlaceholder
                    ? "    \"\(key)\": process.env.API_KEY," : "    \"\(key)\": \(escapeCodeString(value)),")
        }
        args.append("  },")
    }
    return args
}

private let apiKeyPlaceholder = "__API_KEY__"

private func openAICodegenHeaders(_ provider: ProviderConfig, customHeaders: OrderedHeaders?) -> [(String, String)] {
    var headers = codegenCustomHeaders(provider, customHeaders: customHeaders)
    if provider.auth.type == .apiKeyHeader {
        let name = provider.auth.headerName?.isEmpty == false ? provider.auth.headerName! : "x-api-key"
        if let index = headers.firstIndex(where: { $0.0.lowercased() == name.lowercased() }) {
            headers[index] = (name, apiKeyPlaceholder)
        } else {
            headers.append((name, apiKeyPlaceholder))
        }
    }
    return headers
}

private func codegenCustomHeaders(_ provider: ProviderConfig, customHeaders: OrderedHeaders?) -> [(String, String)] {
    mergeHeaderRecords(provider.customHeaders, customHeaders).entries.compactMap { entry in
        let key = entry.key.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = entry.value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !value.isEmpty else { return nil }
        return (entry.key, entry.value)
    }
}

private func pythonChatMessages(_ request: NormalizedRequest) -> [String] {
    var lines: [String] = []
    if let system = trimmed(request.systemPrompt) {
        lines.append("        {\"role\": \"system\", \"content\": \(escapeCodeString(system))},")
    }
    for message in filterComposerMessages(request.messages) {
        lines.append(
            "        {\"role\": \"\(message.role.rawValue)\", \"content\": \(escapeCodeString(message.content))},")
    }
    return lines
}

private func pythonResponsesInputs(_ messages: [NormalizedMessage]) -> [String] {
    filterComposerMessages(messages).map {
        "        {\"role\": \"\($0.role.rawValue)\", \"content\": \(escapeCodeString($0.content))},"
    }
}

private func pythonAnthropicMessages(_ messages: [NormalizedMessage]) -> [String] {
    filterComposerMessages(messages).map {
        "        {\"role\": \"\($0.role.rawValue)\", \"content\": \(escapeCodeString($0.content))},"
    }
}

private func nodeChatMessages(_ request: NormalizedRequest) -> [String] {
    var lines: [String] = []
    if let system = trimmed(request.systemPrompt) {
        lines.append("    { role: \"system\", content: \(escapeCodeString(system)) },")
    }
    for message in filterComposerMessages(request.messages) {
        lines.append("    { role: \"\(message.role.rawValue)\", content: \(escapeCodeString(message.content)) },")
    }
    return lines
}

private func nodeResponsesInputs(_ messages: [NormalizedMessage]) -> [String] {
    filterComposerMessages(messages).map {
        "    { role: \"\($0.role.rawValue)\", content: \(escapeCodeString($0.content)) },"
    }
}

private func nodeAnthropicMessages(_ messages: [NormalizedMessage]) -> [String] {
    filterComposerMessages(messages).map {
        "    { role: \"\($0.role.rawValue)\", content: \(escapeCodeString($0.content)) },"
    }
}

private func anthropicPythonThinking(_ request: NormalizedRequest) -> [String] {
    var kwargs: [String] = []
    if request.thinking?.enabled == true {
        kwargs.append(
            usesAnthropicAdaptiveThinking(request.model)
                ? "    thinking={\"type\": \"adaptive\"},"
                : "    thinking={\"type\": \"enabled\", \"budget_tokens\": \(request.thinking?.budgetTokens ?? 0)},")
    }
    if let effort = request.effort {
        kwargs.append("    output_config={\"effort\": \"\(effort)\"},")
    }
    return kwargs
}

private func anthropicNodeThinking(_ request: NormalizedRequest) -> [String] {
    var args: [String] = []
    if request.thinking?.enabled == true {
        args.append(
            usesAnthropicAdaptiveThinking(request.model)
                ? "  thinking: { type: \"adaptive\" },"
                : "  thinking: { type: \"enabled\", budget_tokens: \(request.thinking?.budgetTokens ?? 0) },")
    }
    if let effort = request.effort {
        args.append("  output_config: { effort: \"\(effort)\" },")
    }
    return args
}

private func appendPythonNumber(_ lines: inout [String], _ name: String, _ value: Double?) {
    if let value { lines.append("    \(name)=\(codegenNumber(value)),") }
}

private func appendNodeNumber(_ lines: inout [String], _ name: String, _ value: Double?) {
    if let value { lines.append("  \(name): \(codegenNumber(value)),") }
}

private func appendPythonConfig(_ lines: inout [String], _ name: String, _ value: Double?) {
    if let value { lines.append("        \(name)=\(codegenNumber(value)),") }
}

private func appendNodeConfig(_ lines: inout [String], _ name: String, _ value: Double?) {
    if let value { lines.append("      \(name): \(codegenNumber(value)),") }
}

private func codegenNumber(_ value: Double) -> String {
    if value.rounded() == value, let integer = Int(exactly: value) { return String(integer) }
    return String(value)
}

private func escapeCodeString(_ value: String) -> String {
    JSONValue.string(value).serialized()
}

private func trimmed(_ value: String?) -> String? {
    guard let value else { return nil }
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : value
}

private func trimTrailingSlash(_ value: String) -> String {
    value.hasSuffix("/") ? String(value.dropLast()) : value
}
