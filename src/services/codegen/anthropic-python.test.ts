import { anthropicPythonGenerator } from './anthropic-python';
import {
  makeCodeGenParams,
  makeMessage,
  makeRequest,
} from '@/__tests__/fixtures';

describe('anthropicPythonGenerator', () => {
  it('has correct label and language', () => {
    expect(anthropicPythonGenerator.label).toBe('Python');
    expect(anthropicPythonGenerator.language).toBe('python');
  });

  it('generates non-streaming code', () => {
    const code = anthropicPythonGenerator.generate(
      makeCodeGenParams({
        request: makeRequest({
          model: 'claude-sonnet-4-20250514',
          temperature: undefined,
          topP: 0.9,
          maxTokens: 2048,
        }),
      }),
    );

    expect(code).toContain('import anthropic');
    expect(code).toContain('message = client.messages.create(');
    expect(code).toContain('model="claude-sonnet-4-20250514"');
    expect(code).toContain('top_p=0.9');
    expect(code).not.toContain('stream=True');
  });

  it('generates streaming code', () => {
    const code = anthropicPythonGenerator.generate(
      makeCodeGenParams({
        model: 'claude-sonnet-4-20250514',
        topP: 1,
        stream: true,
      }),
    );

    expect(code).toContain('with client.messages.stream(');
    expect(code).toContain('stream=True');
    expect(code).toContain('for text in stream.text_stream:');
  });

  it('includes system prompt and skips empty messages', () => {
    const code = anthropicPythonGenerator.generate(
      makeCodeGenParams({
        model: 'claude-sonnet-4-20250514',
        topP: 1,
        systemPrompt: 'Be direct',
        messages: [
          makeMessage({ content: '' }),
          makeMessage({ content: 'Ping' }),
        ],
      }),
    );

    expect(code).toContain('system="Be direct"');
    expect(code).toContain('{"role": "user", "content": "Ping"}');
    expect(code).not.toContain('{"role": "user", "content": ""}');
  });

  it('escapes multiline strings', () => {
    const code = anthropicPythonGenerator.generate(
      makeCodeGenParams({
        model: 'claude-sonnet-4-20250514',
        topP: 1,
        messages: [makeMessage({ content: 'line1\nline2' })],
      }),
    );

    expect(code).toContain('"content": "line1\\nline2"');
  });

  it('matches adapter precedence and clamping for temperature and top_p', () => {
    const code = anthropicPythonGenerator.generate(
      makeCodeGenParams({
        request: makeRequest({
          model: 'claude-sonnet-4-20250514',
          temperature: 1.5,
          topP: 0.9,
        }),
      }),
    );

    expect(code).toContain('temperature=1');
    expect(code).not.toContain('top_p=');
  });

  it('uses higher default max_tokens fallback for adaptive thinking models', () => {
    const code = anthropicPythonGenerator.generate(
      makeCodeGenParams({
        request: makeRequest({
          model: 'claude-haiku-5-5',
          maxTokens: undefined,
          temperature: undefined,
        }),
      }),
    );

    expect(code).toContain('max_tokens=16384,');
  });

  it('omits disabled sampling parameters and keeps required max_tokens', () => {
    const code = anthropicPythonGenerator.generate(
      makeCodeGenParams({
        request: makeRequest({
          model: 'claude-sonnet-4-20250514',
          temperature: undefined,
          maxTokens: undefined,
          topP: undefined,
        }),
      }),
    );

    expect(code).toContain('max_tokens=4096');
    expect(code).not.toContain('temperature=');
    expect(code).not.toContain('top_p=');
  });

  it('uses adaptive thinking for opus 4.7 models', () => {
    const code = anthropicPythonGenerator.generate(
      makeCodeGenParams({
        model: 'claude-opus-4-7',
        topP: 0.5,
        thinking: { enabled: true, budgetTokens: 1024 },
      }),
    );

    expect(code).toContain('thinking={"type": "adaptive"}');
    expect(code).not.toContain('top_p=');
  });
});
