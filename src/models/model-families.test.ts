import { describe, it, expect } from 'vitest';
import {
  anthropicRejectsSamplingParams,
  getAnthropicDefaultMaxTokens,
  getGeminiThinkingConfig,
  isOpenAIGpt5Family,
  isOpenAIGpt6Family,
  isOpenAIReasoningModel,
  isOpenRouterProvider,
  normalizeModelIdForCapabilities,
  prefersOpenAIResponses,
  supportsOpenAINonReasoningSampling,
  usesAnthropicAdaptiveThinking,
  usesGeminiThinkingLevel,
  usesOpenAIResponsesApi,
} from './model-families';
import { makeProvider } from '@/__tests__/fixtures';

describe('model-families', () => {
  describe('usesAnthropicAdaptiveThinking', () => {
    it('matches Opus 4.6 and newer', () => {
      expect(usesAnthropicAdaptiveThinking('claude-opus-4-6')).toBe(true);
      expect(usesAnthropicAdaptiveThinking('claude-opus-4-7-20260219')).toBe(
        true,
      );
      expect(usesAnthropicAdaptiveThinking('claude-opus-4-8')).toBe(true);
    });

    it('matches Sonnet 4.6 and next-gen families including Haiku 5+', () => {
      expect(usesAnthropicAdaptiveThinking('claude-sonnet-4-6')).toBe(true);
      expect(usesAnthropicAdaptiveThinking('claude-sonnet-5')).toBe(true);
      expect(usesAnthropicAdaptiveThinking('claude-haiku-5-5')).toBe(true);
      expect(usesAnthropicAdaptiveThinking('claude-opus-5-20260101')).toBe(
        true,
      );
      expect(usesAnthropicAdaptiveThinking('claude-fable-5')).toBe(true);
    });

    it('does not match older models', () => {
      expect(usesAnthropicAdaptiveThinking('claude-opus-4-5')).toBe(false);
      expect(usesAnthropicAdaptiveThinking('claude-sonnet-4-20250514')).toBe(
        false,
      );
      expect(usesAnthropicAdaptiveThinking('claude-3-5-sonnet')).toBe(false);
    });
  });

  describe('anthropicRejectsSamplingParams', () => {
    it('matches Opus 4.7 and newer including Haiku 5+', () => {
      expect(anthropicRejectsSamplingParams('claude-opus-4-7')).toBe(true);
      expect(anthropicRejectsSamplingParams('claude-opus-4-8')).toBe(true);
      expect(anthropicRejectsSamplingParams('claude-sonnet-5')).toBe(true);
      expect(anthropicRejectsSamplingParams('claude-haiku-5-5')).toBe(true);
    });

    it('uses 16384 default max_tokens for adaptive thinking models', () => {
      expect(getAnthropicDefaultMaxTokens('claude-haiku-5-5')).toBe(16384);
      expect(getAnthropicDefaultMaxTokens('claude-opus-5-6')).toBe(16384);
      expect(getAnthropicDefaultMaxTokens('claude-sonnet-4-6')).toBe(16384);
      expect(getAnthropicDefaultMaxTokens('claude-haiku-4-5')).toBe(4096);
    });

    it('still allows sampling on 4.6 models', () => {
      expect(anthropicRejectsSamplingParams('claude-opus-4-6')).toBe(false);
      expect(anthropicRejectsSamplingParams('claude-sonnet-4-6')).toBe(false);
      expect(anthropicRejectsSamplingParams('claude-3-5-sonnet')).toBe(false);
    });
  });

  describe('OpenAI predicates', () => {
    it.each([
      'gpt-6-astra',
      'gpt-6-sol',
      'gpt-6-luna',
      'gpt-6.1-sol',
      'gpt-6.1-sol-2026-09-24',
    ])('recognizes %s as a reasoning model preferring Responses', (model) => {
      expect(isOpenAIGpt6Family(model)).toBe(true);
      expect(prefersOpenAIResponses(model)).toBe(true);
      expect(isOpenAIReasoningModel(model)).toBe(true);
    });

    it.each(['gpt-4o', 'gpt-60', 'gpt-6other', 'custom-gpt-6'])(
      'does not overmatch %s',
      (model) => {
        expect(isOpenAIGpt6Family(model)).toBe(false);
        expect(prefersOpenAIResponses(model)).toBe(false);
      },
    );
    it('detects the GPT-5 family', () => {
      expect(isOpenAIGpt5Family('gpt-5')).toBe(true);
      expect(isOpenAIGpt5Family('gpt-5.6-sol')).toBe(true);
      expect(isOpenAIGpt5Family('gpt-4o')).toBe(false);
    });

    it.each([
      'o1-pro',
      'o3-pro-2025-06-10',
      'o3-deep-research',
      'o4-mini-deep-research-2025-06-26',
      'codex-mini-latest',
      'computer-use-preview',
    ])('prefers Responses for Responses-only model %s', (model) => {
      expect(prefersOpenAIResponses(model)).toBe(true);
      expect(isOpenAIReasoningModel(model)).toBe(true);
    });

    it.each(['o3', 'o4-mini', 'o1', 'gpt-4.1', 'gpt-4o-mini'])(
      'keeps %s on Chat Completions',
      (model) => {
        expect(prefersOpenAIResponses(model)).toBe(false);
      },
    );

    it('detects reasoning models on chat completions', () => {
      expect(isOpenAIReasoningModel('o3-mini')).toBe(true);
      expect(isOpenAIReasoningModel('o1')).toBe(true);
      expect(isOpenAIReasoningModel('gpt-5.5')).toBe(true);
      expect(isOpenAIReasoningModel('gpt-4o-mini')).toBe(false);
    });
  });

  describe('usesGeminiThinkingLevel', () => {
    it('matches Gemini 3+, Gemini 4, Gemini Helium, and latest aliases', () => {
      expect(usesGeminiThinkingLevel('gemini-3.1-pro-preview')).toBe(true);
      expect(usesGeminiThinkingLevel('gemini-3.6-flash')).toBe(true);
      expect(usesGeminiThinkingLevel('gemini-helium')).toBe(true);
      expect(usesGeminiThinkingLevel('gemini-4-neon')).toBe(true);
      expect(usesGeminiThinkingLevel('gemini-4-carbon')).toBe(true);
      expect(usesGeminiThinkingLevel('gemini-flash-latest')).toBe(true);
      expect(usesGeminiThinkingLevel('gemini-flash-lite-latest')).toBe(true);
      expect(usesGeminiThinkingLevel('gemini-pro-latest')).toBe(true);
      expect(usesGeminiThinkingLevel('gemini-2.5-flash')).toBe(false);
      expect(usesGeminiThinkingLevel('gemini-1.5-pro')).toBe(false);
    });
  });

  describe('OpenAI non-reasoning sampling and OpenRouter helpers', () => {
    it('unlocks sampling at effort none for GPT-5.2/5.4/5.5/5.6 and GPT-6.1-terra', () => {
      for (const model of [
        'gpt-5.2',
        'gpt-5.4',
        'gpt-5.5',
        'gpt-5.6',
        'gpt-6-sol',
        'gpt-6-luna',
        'gpt-6.1-terra',
      ]) {
        expect(supportsOpenAINonReasoningSampling(model, 'none')).toBe(true);
        expect(supportsOpenAINonReasoningSampling(model, 'medium')).toBe(false);
      }
      expect(supportsOpenAINonReasoningSampling('gpt-5.5-pro', 'none')).toBe(
        false,
      );
      expect(supportsOpenAINonReasoningSampling('gpt-6.3', 'none')).toBe(false);
    });

    it('normalizes vendor prefixes, tilde, suffixes, and dotted Claude versions', () => {
      expect(normalizeModelIdForCapabilities('openai/gpt-5.6')).toBe('gpt-5.6');
      expect(normalizeModelIdForCapabilities('anthropic/claude-opus-5.5')).toBe(
        'claude-opus-5-5',
      );
      expect(normalizeModelIdForCapabilities('google/gemini-4-neon:free')).toBe(
        'gemini-4-neon',
      );
      expect(normalizeModelIdForCapabilities('~openai/gpt-6.3:tee')).toBe(
        'gpt-6.3',
      );
    });

    it('detects OpenRouter providers by baseUrl', () => {
      expect(
        isOpenRouterProvider(
          makeProvider({ baseUrl: 'https://openrouter.ai/api/v1' }),
        ),
      ).toBe(true);
      expect(
        isOpenRouterProvider(
          makeProvider({ baseUrl: 'https://api.openai.com/v1' }),
        ),
      ).toBe(false);
    });
  });

  describe('usesOpenAIResponsesApi', () => {
    it('honors a provider configured for the Responses API', () => {
      expect(
        usesOpenAIResponsesApi(
          makeProvider({ protocol: 'openai-responses' }),
          'gpt-4o',
        ),
      ).toBe(true);
    });

    it('routes OpenAI GPT-5/6 and Responses-only models by protocol or OpenAI base URL', () => {
      const openaiByProtocol = makeProvider({
        name: 'Custom Name',
        protocol: 'openai-chat-completions',
      });
      const openaiByBaseUrl = makeProvider({
        name: 'Custom Name',
        protocol: 'openai-compatible-chat',
        baseUrl: 'https://api.openai.com/v1',
      });
      expect(usesOpenAIResponsesApi(openaiByProtocol, 'o3-pro')).toBe(true);
      expect(usesOpenAIResponsesApi(openaiByProtocol, 'gpt-6.3')).toBe(true);
      expect(usesOpenAIResponsesApi(openaiByProtocol, 'o3')).toBe(false);
      expect(usesOpenAIResponsesApi(openaiByBaseUrl, 'gpt-5.6')).toBe(true);
      expect(
        usesOpenAIResponsesApi(
          makeProvider({
            name: 'OpenAI',
            protocol: 'openai-compatible-chat',
            baseUrl: 'https://openrouter.ai/api/v1',
          }),
          'gpt-5.6',
        ),
      ).toBe(false);
      expect(usesOpenAIResponsesApi(makeProvider(), 'o3-pro')).toBe(false);
      expect(
        usesOpenAIResponsesApi(
          makeProvider({ name: 'OpenAI', type: 'anthropic' }),
          'gpt-5.5',
        ),
      ).toBe(false);
    });
  });

  describe('getGeminiThinkingConfig', () => {
    it('uses the selected Gemini 3 thinking level regardless of the toggle', () => {
      expect(
        getGeminiThinkingConfig({ model: 'gemini-3-flash', effort: 'low' }),
      ).toEqual({ thinkingLevel: 'low' });
    });

    it('defaults Gemini 3 to high only when thinking is enabled', () => {
      const thinking = { enabled: true, budgetTokens: 2048 };
      expect(
        getGeminiThinkingConfig({ model: 'gemini-3-pro', thinking }),
      ).toEqual({ thinkingLevel: 'high' });
      expect(
        getGeminiThinkingConfig({ model: 'gemini-3-pro' }),
      ).toBeUndefined();
    });

    it('uses budgets for Gemini 2.5 only when thinking is enabled', () => {
      expect(
        getGeminiThinkingConfig({
          model: 'gemini-2.5-flash',
          effort: 'high',
          thinking: { enabled: true, budgetTokens: 2048 },
        }),
      ).toEqual({ thinkingBudget: 2048 });
      expect(
        getGeminiThinkingConfig({
          model: 'gemini-2.5-flash',
          thinking: { enabled: false, budgetTokens: 2048 },
        }),
      ).toBeUndefined();
    });
  });
});
