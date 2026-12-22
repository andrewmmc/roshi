import { anthropicNodeGenerator } from './anthropic-node';
import {
  makeCodeGenParams,
  makeMessage,
  makeRequest,
} from '@/__tests__/fixtures';

function makeAnthropicParams() {
  return makeCodeGenParams({
    request: makeRequest({
      model: 'claude-sonnet-4-20250514',
      temperature: undefined,
      topP: 0.95,
      maxTokens: 1024,
    }),
  });
}

describe('anthropicNodeGenerator', () => {
  it('has correct label and language', () => {
    expect(anthropicNodeGenerator.label).toBe('Node.js');
    expect(anthropicNodeGenerator.language).toBe('javascript');
  });

  it('generates non-streaming code', () => {
    const code = anthropicNodeGenerator.generate(makeAnthropicParams());

    expect(code).toContain('import Anthropic from "@anthropic-ai/sdk"');
    expect(code).toContain('const message = await client.messages.create({');
    expect(code).toContain('model: "claude-sonnet-4-20250514"');
    expect(code).toContain('top_p: 0.95');
    expect(code).not.toContain('stream: true');
  });

  it('generates streaming code', () => {
    const code = anthropicNodeGenerator.generate(
      makeCodeGenParams({
        model: 'claude-sonnet-4-20250514',
        topP: 1,
        stream: true,
      }),
    );

    expect(code).toContain('const stream = client.messages.stream({');
    expect(code).toContain('stream: true');
    expect(code).toContain('for await (const event of stream)');
    expect(code).toContain('event.type === "content_block_delta"');
  });

  it('includes system prompt and skips empty messages', () => {
    const code = anthropicNodeGenerator.generate(
      makeCodeGenParams({
        model: 'claude-sonnet-4-20250514',
        topP: 1,
        systemPrompt: 'You are concise',
        messages: [
          makeMessage({ content: '' }),
          makeMessage({ content: 'Hello' }),
        ],
      }),
    );

    expect(code).toContain('system: "You are concise"');
    expect(code).toContain('{ role: "user", content: "Hello" }');
    expect(code).not.toContain('{ role: "user", content: "" }');
  });

  it('escapes multiline strings', () => {
    const code = anthropicNodeGenerator.generate(
      makeCodeGenParams({
        model: 'claude-sonnet-4-20250514',
        topP: 1,
        messages: [makeMessage({ content: 'line1\nline2' })],
      }),
    );

    expect(code).toContain('content: "line1\\nline2"');
  });

  it('includes custom headers and thinking args', () => {
    const code = anthropicNodeGenerator.generate(
      makeCodeGenParams({
        model: 'claude-sonnet-4-20250514',
        topP: 1,
        topK: 40,
        thinking: { enabled: true, budgetTokens: 1024 },
        customHeaders: { 'X-Request': 'trace' },
      }),
    );

    expect(code).toContain('"X-Request": "trace"');
    expect(code).toContain(
      'thinking: { type: "enabled", budget_tokens: 1024 }',
    );
    expect(code).not.toContain('top_k:');
  });

  it('uses higher default max_tokens fallback for adaptive thinking models', () => {
    const code = anthropicNodeGenerator.generate(
      makeCodeGenParams({
        request: makeRequest({
          model: 'claude-haiku-5-5',
          maxTokens: undefined,
          temperature: undefined,
        }),
      }),
    );

    expect(code).toContain('max_tokens: 16384,');
  });

  it('matches adapter precedence and clamping for temperature and top_p', () => {
    const code = anthropicNodeGenerator.generate(
      makeCodeGenParams({
        request: makeRequest({
          model: 'claude-sonnet-4-20250514',
          temperature: 1.5,
          topP: 0.9,
        }),
      }),
    );

    expect(code).toContain('temperature: 1');
    expect(code).not.toContain('top_p:');
  });

  it('omits disabled sampling parameters and keeps required max_tokens', () => {
    const code = anthropicNodeGenerator.generate(
      makeCodeGenParams({
        request: makeRequest({
          model: 'claude-sonnet-4-20250514',
          temperature: undefined,
          maxTokens: undefined,
          topP: undefined,
        }),
      }),
    );

    expect(code).toContain('max_tokens: 4096');
    expect(code).not.toContain('temperature:');
    expect(code).not.toContain('top_p:');
  });

  it('omits temperature controls for opus 4.7 and newer', () => {
    const code = anthropicNodeGenerator.generate(
      makeCodeGenParams({
        model: 'claude-opus-4-7',
        topP: 0.5,
        thinking: { enabled: true, budgetTokens: 1024 },
        effort: 'low',
      }),
    );

    expect(code).not.toContain('temperature:');
    expect(code).not.toContain('top_p:');
    expect(code).toContain('thinking: { type: "adaptive" }');
    expect(code).toContain('output_config: { effort: "low" }');
  });
});
