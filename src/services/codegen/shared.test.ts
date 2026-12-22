import {
  buildAnthropicThinkingArgs,
  buildAnthropicThinkingPythonKwargs,
  escapeJSString,
  escapePythonString,
  formatJsHeaderEntries,
  formatPythonHeaderEntries,
  getSendableMessages,
  anthropicRejectsSamplingParams,
  usesAnthropicAdaptiveThinking,
  isSendableMessage,
  mergeCodegenCustomHeaders,
  shouldGenerateOpenAIResponses,
} from './shared';
import { makeMessage, makeProvider, makeRequest } from '@/__tests__/fixtures';
import { runInNewContext } from 'node:vm';

describe('codegen shared helpers', () => {
  describe('escapeJSString', () => {
    it('wraps single-line strings in double quotes with escapes', () => {
      expect(escapeJSString('He said "hello"\\')).toBe(
        '"He said \\"hello\\"\\\\"',
      );
    });

    it('escapes newlines in quoted literals', () => {
      expect(escapeJSString('line1\nline2')).toBe('"line1\\nline2"');
    });

    it.each([
      'Explain this expression:\n${missingVariable}',
      'line1\r\nline2\\',
      'a carriage\rreturn',
      'literal `backticks`\nwith \\slashes',
      'control characters: \0\t\b\f',
    ])('preserves prompt text when evaluated: %j', (text) => {
      expect(runInNewContext(escapeJSString(text))).toBe(text);
    });
  });

  describe('escapePythonString', () => {
    it('wraps single-line strings in double quotes with escapes', () => {
      expect(escapePythonString('He said "hello"\\')).toBe(
        '"He said \\"hello\\"\\\\"',
      );
    });

    it('escapes newlines in quoted literals', () => {
      expect(escapePythonString('line1\nline2')).toBe('"line1\\nline2"');
    });

    it.each([
      'line1\nends with a backslash\\',
      'line1\nends with a quote"',
      'line1\nembedded """ quotes',
      'a carriage\rreturn',
      'control characters: \0\t\b\f',
    ])('preserves difficult text in a portable quoted literal: %j', (text) => {
      expect(JSON.parse(escapePythonString(text))).toBe(text);
    });
  });

  describe('isSendableMessage', () => {
    it('accepts messages with content or attachments', () => {
      expect(isSendableMessage(makeMessage({ content: 'Hi' }))).toBe(true);
      expect(
        isSendableMessage(
          makeMessage({
            content: '',
            attachments: [
              {
                id: 'a1',
                filename: 'image.png',
                mimeType: 'image/png',
                data: 'data:image/png;base64,abc',
              },
            ],
          }),
        ),
      ).toBe(true);
    });

    it('rejects whitespace-only messages without attachments', () => {
      expect(isSendableMessage(makeMessage({ content: '   ' }))).toBe(false);
      expect(isSendableMessage(makeMessage({ content: '' }))).toBe(false);
    });
  });

  describe('getSendableMessages', () => {
    it('filters out empty messages', () => {
      expect(
        getSendableMessages([
          makeMessage({ content: '' }),
          makeMessage({ content: 'Keep me' }),
        ]),
      ).toEqual([makeMessage({ content: 'Keep me' })]);
    });
  });

  describe('shouldGenerateOpenAIResponses', () => {
    it('returns true for responses protocol or OpenAI GPT-5/6 models by protocol or base URL', () => {
      expect(
        shouldGenerateOpenAIResponses(
          makeProvider({ protocol: 'openai-responses' }),
          'gpt-4',
        ),
      ).toBe(true);
      expect(
        shouldGenerateOpenAIResponses(
          makeProvider({
            name: 'My Custom OpenAI',
            type: 'openai-compatible',
            protocol: 'openai-chat-completions',
          }),
          'gpt-5.5',
        ),
      ).toBe(true);
      expect(
        shouldGenerateOpenAIResponses(
          makeProvider({
            name: 'Renamed',
            type: 'openai-compatible',
            protocol: 'openai-compatible-chat',
            baseUrl: 'https://api.openai.com/v1',
          }),
          'gpt-6.3',
        ),
      ).toBe(true);
    });

    it('returns false for non-OpenAI providers even when named OpenAI', () => {
      expect(
        shouldGenerateOpenAIResponses(
          makeProvider({
            name: 'OpenAI',
            protocol: 'openai-compatible-chat',
            baseUrl: 'https://openrouter.ai/api/v1',
          }),
          'gpt-5.5',
        ),
      ).toBe(false);
      expect(shouldGenerateOpenAIResponses(makeProvider(), 'gpt-4')).toBe(
        false,
      );
    });
  });

  describe('mergeCodegenCustomHeaders', () => {
    it('overrides provider headers regardless of casing', () => {
      expect(
        mergeCodegenCustomHeaders(
          makeProvider({ customHeaders: { 'X-Trace': 'provider' } }),
          { 'x-trace': 'request' },
        ),
      ).toEqual({ 'x-trace': 'request' });
    });
    it('merges provider and request headers and drops blank entries', () => {
      expect(
        mergeCodegenCustomHeaders(
          makeProvider({
            customHeaders: {
              'X-Provider': 'provider',
              ' ': 'skip',
              'X-Blank': '   ',
            },
          }),
          {
            'X-Request': 'request',
            'X-Provider': 'override',
            '': 'skip-me',
          },
        ),
      ).toEqual({
        'X-Provider': 'override',
        'X-Request': 'request',
      });
    });
  });

  describe('format header entries', () => {
    it('formats JS header entries', () => {
      expect(formatJsHeaderEntries({ 'X-Test': 'value' })).toEqual([
        '    "X-Test": "value",',
      ]);
    });

    it('formats Python header entries', () => {
      expect(formatPythonHeaderEntries({ 'X-Test': 'value' })).toEqual([
        '        "X-Test": "value",',
      ]);
    });
  });

  describe('anthropic model family predicates', () => {
    it('detects models that reject sampling parameters', () => {
      expect(anthropicRejectsSamplingParams('claude-opus-4-7')).toBe(true);
      expect(anthropicRejectsSamplingParams('claude-opus-4-8')).toBe(true);
      expect(anthropicRejectsSamplingParams('claude-sonnet-5')).toBe(true);
      expect(anthropicRejectsSamplingParams('claude-opus-4-6')).toBe(false);
      expect(anthropicRejectsSamplingParams('claude-sonnet-4-20250514')).toBe(
        false,
      );
    });

    it('detects models limited to adaptive thinking', () => {
      expect(usesAnthropicAdaptiveThinking('claude-opus-4-6')).toBe(true);
      expect(usesAnthropicAdaptiveThinking('claude-opus-4-8')).toBe(true);
      expect(usesAnthropicAdaptiveThinking('claude-sonnet-4-6')).toBe(true);
      expect(usesAnthropicAdaptiveThinking('claude-sonnet-5')).toBe(true);
      expect(usesAnthropicAdaptiveThinking('claude-sonnet-4-20250514')).toBe(
        false,
      );
    });
  });

  describe('buildAnthropicThinkingArgs', () => {
    it('returns nothing when thinking is disabled', () => {
      expect(buildAnthropicThinkingArgs(makeRequest())).toEqual([]);
    });

    it('emits effort even when thinking is disabled', () => {
      expect(
        buildAnthropicThinkingArgs(
          makeRequest({ model: 'claude-opus-4-7', effort: 'high' }),
        ),
      ).toEqual(['  output_config: { effort: "high" },']);
    });

    it('uses adaptive thinking for newer Claude families', () => {
      expect(
        buildAnthropicThinkingArgs(
          makeRequest({
            model: 'claude-sonnet-5',
            thinking: { enabled: true, budgetTokens: 1024 },
            effort: 'high',
          }),
        ),
      ).toEqual([
        '  thinking: { type: "adaptive" },',
        '  output_config: { effort: "high" },',
      ]);
    });

    it('uses adaptive thinking for opus 4.7 and newer', () => {
      expect(
        buildAnthropicThinkingArgs(
          makeRequest({
            model: 'claude-opus-4-7',
            thinking: { enabled: true, budgetTokens: 1024 },
            effort: 'medium',
          }),
        ),
      ).toEqual([
        '  thinking: { type: "adaptive" },',
        '  output_config: { effort: "medium" },',
      ]);
    });

    it('uses enabled thinking with budget for older models', () => {
      expect(
        buildAnthropicThinkingArgs(
          makeRequest({
            model: 'claude-sonnet-4-20250514',
            thinking: { enabled: true, budgetTokens: 2048 },
          }),
        ),
      ).toEqual(['  thinking: { type: "enabled", budget_tokens: 2048 },']);
    });
  });

  describe('buildAnthropicThinkingPythonKwargs', () => {
    it('returns nothing when thinking is disabled', () => {
      expect(buildAnthropicThinkingPythonKwargs(makeRequest())).toEqual([]);
    });

    it('emits effort even when thinking is disabled', () => {
      expect(
        buildAnthropicThinkingArgs(
          makeRequest({ model: 'claude-opus-4-7', effort: 'high' }),
        ),
      ).toEqual(['  output_config: { effort: "high" },']);
    });

    it('uses adaptive thinking for newer Claude families', () => {
      expect(
        buildAnthropicThinkingArgs(
          makeRequest({
            model: 'claude-sonnet-5',
            thinking: { enabled: true, budgetTokens: 1024 },
            effort: 'high',
          }),
        ),
      ).toEqual([
        '  thinking: { type: "adaptive" },',
        '  output_config: { effort: "high" },',
      ]);
    });

    it('uses adaptive thinking for opus 4.7 and newer', () => {
      expect(
        buildAnthropicThinkingPythonKwargs(
          makeRequest({
            model: 'claude-opus-4-7',
            thinking: { enabled: true, budgetTokens: 1024 },
            effort: 'high',
          }),
        ),
      ).toEqual([
        '    thinking={"type": "adaptive"},',
        '    output_config={"effort": "high"},',
      ]);
    });

    it('omits output_config when no effort is set', () => {
      expect(
        buildAnthropicThinkingPythonKwargs(
          makeRequest({
            model: 'claude-opus-4-7',
            thinking: { enabled: true, budgetTokens: 1024 },
          }),
        ),
      ).toEqual(['    thinking={"type": "adaptive"},']);
    });

    it('uses enabled thinking with budget for older models', () => {
      expect(
        buildAnthropicThinkingPythonKwargs(
          makeRequest({
            model: 'claude-sonnet-4-20250514',
            thinking: { enabled: true, budgetTokens: 512 },
          }),
        ),
      ).toEqual(['    thinking={"type": "enabled", "budget_tokens": 512},']);
    });
  });
});
