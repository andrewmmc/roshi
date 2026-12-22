import type { CodeGenerator, CodeGenParams } from './types';
import {
  escapePythonString,
  getSendableMessages,
  mergeCodegenCustomHeaders,
  shouldGenerateOpenAIResponses,
} from './shared';
import {
  isOpenAIReasoningModel,
  isOpenRouterProvider,
  supportsOpenAINonReasoningSampling,
} from '@/models/model-families';

function buildClientArgs(
  provider: CodeGenParams['provider'],
  customHeaders?: Record<string, string>,
): string[] {
  const isDefaultOpenAI = provider.baseUrl === 'https://api.openai.com/v1';
  const clientArgs: string[] = [];

  if (!isDefaultOpenAI) {
    clientArgs.push(`    base_url="${provider.baseUrl.replace(/\/$/, '')}"`);
  }

  const mergedHeaders = mergeCodegenCustomHeaders(provider, customHeaders);
  if (provider.auth.type === 'api-key-header') {
    const headerName = provider.auth.headerName || 'x-api-key';
    mergedHeaders[headerName] = '__API_KEY__';
  }
  if (Object.keys(mergedHeaders).length > 0) {
    const headerPairs = Object.entries(mergedHeaders).map(([key, value]) =>
      value === '__API_KEY__'
        ? `"${key}": os.environ.get("API_KEY")`
        : `"${key}": ${escapePythonString(value)}`,
    );
    clientArgs.push(`    default_headers={${headerPairs.join(', ')}}`);
  }

  return clientArgs;
}

function buildChatMessageLines(request: CodeGenParams['request']): string[] {
  const messageLines: string[] = [];
  if (request.systemPrompt?.trim()) {
    messageLines.push(
      `        {"role": "system", "content": ${escapePythonString(request.systemPrompt)}},`,
    );
  }
  for (const msg of getSendableMessages(request.messages)) {
    messageLines.push(
      `        {"role": "${msg.role}", "content": ${escapePythonString(msg.content)}},`,
    );
  }
  return messageLines;
}

function buildResponsesInputLines(
  messages: CodeGenParams['request']['messages'],
): string[] {
  return getSendableMessages(messages).map(
    (msg) =>
      `        {"role": "${msg.role}", "content": ${escapePythonString(msg.content)}},`,
  );
}

export const openaiPythonGenerator: CodeGenerator = {
  label: 'Python',
  language: 'python',

  generate(params: CodeGenParams): string {
    const { provider, request, customHeaders } = params;
    const {
      model,
      messages,
      systemPrompt = '',
      temperature,
      maxTokens,
      topP,
      frequencyPenalty,
      presencePenalty,
      stream = false,
      effort,
      reasoningMode,
      verbosity,
    } = request;

    const clientArgs = buildClientArgs(provider, customHeaders);
    const isResponses = shouldGenerateOpenAIResponses(provider, model);
    const isOpenRouter = isOpenRouterProvider(provider);

    const kwargs: string[] = [];
    kwargs.push(`    model="${model}",`);
    if (isResponses) {
      if (systemPrompt.trim()) {
        kwargs.push(`    instructions=${escapePythonString(systemPrompt)},`);
      }
      if (temperature !== undefined) {
        kwargs.push(`    temperature=${temperature},`);
      }
      if (maxTokens !== undefined) {
        kwargs.push(`    max_output_tokens=${maxTokens},`);
      }
      if (topP !== undefined) {
        kwargs.push(`    top_p=${topP},`);
      }
      kwargs.push(`    input=[`);
      kwargs.push(buildResponsesInputLines(messages).join('\n'));
      kwargs.push(`    ],`);
      const reasoning: string[] = [];
      if (effort) reasoning.push(`"effort": "${effort}"`);
      if (reasoningMode) reasoning.push(`"mode": "${reasoningMode}"`);
      if (reasoning.length > 0) {
        kwargs.push(`    reasoning={${reasoning.join(', ')}},`);
      }
      if (verbosity) {
        kwargs.push(`    text={"verbosity": "${verbosity}"},`);
      }
    } else if (!isOpenRouter && isOpenAIReasoningModel(model)) {
      if (effort !== undefined)
        kwargs.push(`    reasoning_effort="${effort}",`);
      if (supportsOpenAINonReasoningSampling(model, effort)) {
        if (temperature !== undefined)
          kwargs.push(`    temperature=${temperature},`);
        if (topP !== undefined) kwargs.push(`    top_p=${topP},`);
      }
      // Reasoning models on Chat Completions require max_completion_tokens.
      if (maxTokens !== undefined) {
        kwargs.push(`    max_completion_tokens=${maxTokens},`);
      }
      kwargs.push(`    messages=[`);
      kwargs.push(buildChatMessageLines(request).join('\n'));
      kwargs.push(`    ],`);
    } else {
      if (isOpenRouter && effort !== undefined) {
        kwargs.push(`    extra_body={"reasoning": {"effort": "${effort}"}},`);
      }
      if (temperature !== undefined) {
        kwargs.push(`    temperature=${temperature},`);
      }
      if (maxTokens !== undefined) {
        kwargs.push(`    max_tokens=${maxTokens},`);
      }
      if (topP !== undefined) {
        kwargs.push(`    top_p=${topP},`);
      }
      if (frequencyPenalty !== undefined) {
        kwargs.push(`    frequency_penalty=${frequencyPenalty},`);
      }
      if (presencePenalty !== undefined) {
        kwargs.push(`    presence_penalty=${presencePenalty},`);
      }
      kwargs.push(`    messages=[`);
      kwargs.push(buildChatMessageLines(request).join('\n'));
      kwargs.push(`    ],`);
    }
    if (stream) {
      kwargs.push(`    stream=True,`);
      if (!isResponses) {
        kwargs.push(`    stream_options={"include_usage": True},`);
      }
    }

    const needsOs = provider.auth.type === 'api-key-header';
    const importLine = needsOs
      ? 'import os\n\nfrom openai import OpenAI'
      : 'from openai import OpenAI';

    const clientArgsStr =
      clientArgs.length > 0 ? '\n' + clientArgs.join(',\n') + '\n' : '';

    if (isResponses && stream) {
      return `${importLine}\n\nclient = OpenAI(${clientArgsStr})\n\nstream = client.responses.create(\n${kwargs.join('\n')}\n)\n\nfor event in stream:\n    if event.type == "response.output_text.delta":\n        print(event.delta, end="", flush=True)\n`;
    }

    if (isResponses) {
      return `${importLine}\n\nclient = OpenAI(${clientArgsStr})\n\nresponse = client.responses.create(\n${kwargs.join('\n')}\n)\n\ncontent = response.output_text\n`;
    }

    if (stream) {
      return `${importLine}\n\nclient = OpenAI(${clientArgsStr})\n\nstream = client.chat.completions.create(\n${kwargs.join('\n')}\n)\n\nfor chunk in stream:\n    content = chunk.choices[0].delta.content\n    if content is not None:\n        print(content, end="", flush=True)\n`;
    }

    return `${importLine}\n\nclient = OpenAI(${clientArgsStr})\n\nresponse = client.chat.completions.create(\n${kwargs.join('\n')}\n)\n\ncontent = response.choices[0].message.content\n`;
  },
};
