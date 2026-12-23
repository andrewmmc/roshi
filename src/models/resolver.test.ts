import { makeModel, makeProvider } from '@/__tests__/fixtures';
import { resolveModelCapabilities } from './resolver';

describe('resolveModelCapabilities', () => {
  const openAIProvider = () =>
    makeProvider({
      name: 'OpenAI',
      protocol: 'openai-chat-completions',
      baseUrl: 'https://api.openai.com/v1',
    });

  it.each(['gpt-6-astra', 'gpt-6.1-sol', 'gpt-6.1-sol-2026-09-24'])(
    'exposes supported reasoning controls for %s',
    (model) => {
      const capabilities = resolveModelCapabilities(openAIProvider(), model);
      expect(capabilities.streaming).toBe(true);
      expect(capabilities.params.temperature?.supported).toBe(false);
      expect(capabilities.params.topP?.supported).toBe(false);
      expect(capabilities.params.effort?.levels).toEqual([
        'low',
        'medium',
        'high',
        'xhigh',
        'max',
      ]);
      expect(capabilities.params.reasoningMode?.levels).toEqual([
        'standard',
        'pro',
      ]);
      expect(capabilities.params.verbosity?.levels).toEqual([
        'low',
        'medium',
        'high',
      ]);
    },
  );

  it('excludes reasoningMode for gpt-6.3 models on Responses API', () => {
    const capabilities = resolveModelCapabilities(openAIProvider(), 'gpt-6.3');
    expect(capabilities.params.reasoningMode).toBeUndefined();
    expect(capabilities.params.effort?.levels).toEqual([
      'low',
      'medium',
      'high',
      'xhigh',
      'max',
    ]);
    expect(capabilities.params.verbosity?.levels).toEqual([
      'low',
      'medium',
      'high',
    ]);
  });

  it.each(['gpt-6-sol', 'gpt-6-luna', 'gpt-6.1-terra'])(
    'allows no reasoning and conditional sampling for %s',
    (model) => {
      const capabilities = resolveModelCapabilities(openAIProvider(), model);
      expect(capabilities.params.effort?.levels).toEqual([
        'none',
        'low',
        'medium',
        'high',
        'xhigh',
        'max',
      ]);
      expect(capabilities.params.temperature).toMatchObject({
        supported: true,
        requiresEffort: 'none',
      });
    },
  );

  it.each([
    ['claude-opus-5-5', 'medium'],
    ['claude-sonnet-5-5', 'medium'],
    ['claude-haiku-5-5', 'medium'],
    ['claude-opus-5-6', 'medium'],
    ['claude-sonnet-5-6', 'medium'],
    ['claude-fable-5-1', 'high'],
    ['claude-fable-5-2', 'high'],
  ])(
    'recognizes default adaptive thinking and effort default for %s',
    (model, expectedDefault) => {
      const capabilities = resolveModelCapabilities(
        makeProvider({ type: 'anthropic' }),
        model,
      );
      expect(capabilities.params.thinking).toEqual({
        modes: ['adaptive'],
        defaultMode: 'adaptive',
      });
      expect(capabilities.params.temperature?.supported).toBe(false);
      expect(capabilities.params.effort?.levels).toEqual([
        'low',
        'medium',
        'high',
        'xhigh',
        'max',
      ]);
      expect(capabilities.params.effort?.defaultLevel).toBe(expectedDefault);
    },
  );

  it.each(['claude-opus-4-6', 'claude-sonnet-4-6'])(
    'does not include stale sampling-must-omit quirk on %s',
    (model) => {
      const capabilities = resolveModelCapabilities(
        makeProvider({ type: 'anthropic' }),
        model,
      );
      expect(capabilities.quirks).not.toContain(
        'request.quirkSamplingMustOmit',
      );
      expect(capabilities.quirks).toContain(
        'request.quirkAdaptiveThinkingOnly',
      );
    },
  );
  it('uses provider model streaming metadata for unknown models', () => {
    const provider = makeProvider({
      models: [makeModel({ id: 'custom-model', supportsStreaming: false })],
    });

    const capabilities = resolveModelCapabilities(provider, 'custom-model');

    expect(capabilities.streaming).toBe(false);
    expect(capabilities.params.maxTokens?.wireName).toBe('max_tokens');
  });

  it('uses Responses API defaults for unknown response models', () => {
    const capabilities = resolveModelCapabilities(
      makeProvider({
        protocol: 'openai-responses',
        models: [makeModel({ id: 'custom-response-model' })],
      }),
      'custom-response-model',
    );

    expect(capabilities.params.temperature?.supported).toBe(true);
    expect(capabilities.params.topP?.supported).toBe(true);
    expect(capabilities.params.frequencyPenalty?.supported).toBe(false);
    expect(capabilities.params.presencePenalty?.supported).toBe(false);
    expect(capabilities.params.maxTokens?.wireName).toBe('max_output_tokens');
  });

  it('merges model metadata capabilities into provider defaults', () => {
    const provider = makeProvider({
      models: [
        makeModel({
          id: 'custom-model',
          capabilities: {
            inputModalities: ['text', 'image'],
            tokenLimits: { context: 128_000, output: 16_000 },
          },
        }),
      ],
    });

    const capabilities = resolveModelCapabilities(provider, 'custom-model');

    expect(capabilities.inputModalities).toEqual(['text', 'image']);
    expect(capabilities.tokenLimits).toEqual({
      context: 128_000,
      output: 16_000,
    });
    expect(capabilities.params.temperature?.supported).toBe(true);
  });

  it('lets exact registry overrides win over model metadata quirks', () => {
    const capabilities = resolveModelCapabilities(
      makeProvider({
        models: [
          makeModel({
            id: 'gpt-5.5-pro',
            capabilities: { streaming: true },
          }),
        ],
      }),
      'gpt-5.5-pro',
    );

    expect(capabilities.streaming).toBe(false);
  });

  it('uses Opus 4.7+ capabilities for Claude Opus 4.7', () => {
    const capabilities = resolveModelCapabilities(
      makeProvider({ type: 'anthropic' }),
      'claude-opus-4-7',
    );

    expect(capabilities.streaming).toBe(true);
    expect(capabilities.params.temperature?.supported).toBe(false);
    expect(capabilities.params.thinking?.modes).toEqual(['adaptive']);
    expect(capabilities.params.effort?.wireName).toBe('output_config.effort');
  });

  it('uses Opus 4.7+ capabilities for future Claude Opus 4.x models', () => {
    const capabilities = resolveModelCapabilities(
      makeProvider({ type: 'anthropic' }),
      'claude-opus-4-8',
    );

    expect(capabilities.params.topP?.supported).toBe(false);
    expect(capabilities.params.maxTokens?.wireName).toBe('max_tokens');
  });

  it('uses adaptive thinking and effort for Claude 5 models', () => {
    const capabilities = resolveModelCapabilities(
      makeProvider({ type: 'anthropic' }),
      'claude-sonnet-5',
    );

    expect(capabilities.params.thinking?.modes).toEqual(['adaptive']);
    expect(capabilities.params.effort?.levels).toContain('max');
    expect(capabilities.params.temperature?.supported).toBe(false);
  });

  it('uses GPT-5 capabilities for GPT-5.5 on OpenAI Responses', () => {
    const capabilities = resolveModelCapabilities(openAIProvider(), 'gpt-5.5');

    expect(capabilities.streaming).toBe(true);
    expect(capabilities.params.maxTokens?.wireName).toBe(
      'max_completion_tokens',
    );
    expect(capabilities.params.effort?.wireName).toBe('reasoning.effort');
    expect(capabilities.params.verbosity?.wireName).toBe('text.verbosity');
    expect(capabilities.params.temperature).toMatchObject({
      supported: true,
      requiresEffort: 'none',
    });
  });

  it('includes current reasoning effort levels without minimal for GPT-5.6', () => {
    const capabilities = resolveModelCapabilities(openAIProvider(), 'gpt-5.6');

    expect(capabilities.params.effort?.levels).toEqual([
      'none',
      'low',
      'medium',
      'high',
      'xhigh',
      'max',
    ]);
    expect(capabilities.params.effort?.levels).not.toContain('minimal');
    expect(capabilities.params.temperature).toMatchObject({
      supported: true,
      requiresEffort: 'none',
    });
    expect(capabilities.params.reasoningMode).toEqual({
      levels: ['standard', 'pro'],
      defaultLevel: 'standard',
      wireName: 'reasoning.mode',
    });
  });

  it('keeps reasoning mode for providers configured for the Responses API', () => {
    const capabilities = resolveModelCapabilities(
      makeProvider({ protocol: 'openai-responses' }),
      'gpt-6.1-sol',
    );

    expect(capabilities.params.reasoningMode?.levels).toEqual([
      'standard',
      'pro',
    ]);
  });

  it.each(['gpt-5.6', 'gpt-6.1-sol'])(
    'omits Responses-only reasoning mode and verbosity for %s over Chat Completions',
    (model) => {
      const capabilities = resolveModelCapabilities(makeProvider(), model);

      expect(capabilities.params.reasoningMode).toBeUndefined();
      expect(capabilities.params.verbosity).toBeUndefined();
      expect(capabilities.params.effort).toBeDefined();
    },
  );

  it.each(['o3', 'o3-mini', 'o4-mini', 'o1-pro'])(
    'uses o-series reasoning capabilities for %s',
    (model) => {
      const capabilities = resolveModelCapabilities(makeProvider(), model);

      expect(capabilities.params.temperature?.supported).toBe(false);
      expect(capabilities.params.maxTokens?.wireName).toBe(
        'max_completion_tokens',
      );
      expect(capabilities.params.effort?.levels).toEqual([
        'low',
        'medium',
        'high',
      ]);
      expect(capabilities.params.verbosity).toBeUndefined();
      expect(capabilities.tokenLimits).toEqual({
        context: 200_000,
        output: 100_000,
      });
    },
  );

  it.each([
    'gpt-5',
    'gpt-5-mini',
    'gpt-5-nano',
    'gpt-5-2025-08-07',
    'gpt-5-mini-2025-08-07',
  ])('uses original GPT-5 effort levels for %s', (model) => {
    const capabilities = resolveModelCapabilities(openAIProvider(), model);

    expect(capabilities.params.effort?.levels).toEqual([
      'minimal',
      'low',
      'medium',
      'high',
    ]);
    expect(capabilities.params.verbosity).toBeDefined();
  });

  it.each(['gpt-5.2-pro', 'gpt-5.4-pro', 'gpt-5.5-pro', 'gpt-5.6-pro'])(
    'restricts %s to medium/high/xhigh effort with default high',
    (model) => {
      const capabilities = resolveModelCapabilities(openAIProvider(), model);

      expect(capabilities.params.effort).toEqual({
        levels: ['medium', 'high', 'xhigh'],
        defaultLevel: 'high',
        wireName: 'reasoning.effort',
      });
      expect(capabilities.params.temperature?.supported).toBe(false);
    },
  );

  it.each(['gpt-5-pro', 'gpt-5-pro-2025-10-06'])(
    'limits %s to high reasoning effort',
    (model) => {
      const capabilities = resolveModelCapabilities(makeProvider(), model);

      expect(capabilities.params.effort).toEqual({
        levels: ['high'],
        defaultLevel: 'high',
        wireName: 'reasoning.effort',
      });
    },
  );

  it.each(['gpt-5.1', 'gpt-5.1-2025-11-13', 'gpt-5.1-codex'])(
    'uses GPT-5.1 effort levels for %s',
    (model) => {
      const capabilities = resolveModelCapabilities(makeProvider(), model);

      expect(capabilities.params.effort?.levels).toEqual([
        'none',
        'low',
        'medium',
        'high',
      ]);
    },
  );

  it.each(['gpt-5.1-codex-max', 'gpt-5.2', 'gpt-5.5'])(
    'keeps extended effort levels for %s',
    (model) => {
      const capabilities = resolveModelCapabilities(makeProvider(), model);

      expect(capabilities.params.effort?.levels).toEqual([
        'none',
        'low',
        'medium',
        'high',
        'xhigh',
      ]);
    },
  );

  it('disables streaming for GPT-5.5 Pro aliases and snapshots', () => {
    const provider = makeProvider({
      models: [
        makeModel({ id: 'gpt-5.5-pro' }),
        makeModel({ id: 'gpt-5.5-pro-2026-04-23' }),
      ],
    });

    expect(resolveModelCapabilities(provider, 'gpt-5.5-pro').streaming).toBe(
      false,
    );
    expect(
      resolveModelCapabilities(provider, 'gpt-5.5-pro-2026-04-23').streaming,
    ).toBe(false);
  });

  it('uses Gemini defaults for Gemini model IDs', () => {
    const capabilities = resolveModelCapabilities(
      makeProvider({ type: 'google-gemini' }),
      'gemini-2.5-pro',
    );

    expect(capabilities.streaming).toBe(true);
    expect(capabilities.params.maxTokens?.wireName).toBe('maxOutputTokens');
    expect(capabilities.inputModalities).toContain('video');
  });

  it('uses thinking levels for Gemini 3 models', () => {
    const capabilities = resolveModelCapabilities(
      makeProvider({ type: 'google-gemini' }),
      'gemini-3.6-flash',
    );

    expect(capabilities.params.thinking?.modes).toEqual(['adaptive']);
    expect(capabilities.params.effort).toEqual({
      levels: ['minimal', 'low', 'medium', 'high'],
      defaultLevel: 'medium',
      wireName: 'generationConfig.thinkingConfig.thinkingLevel',
    });
  });

  it.each(['gemini-3-pro', 'gemini-3-pro-preview'])(
    'limits %s to low and high thinking levels',
    (model) => {
      const capabilities = resolveModelCapabilities(
        makeProvider({ type: 'google-gemini' }),
        model,
      );

      expect(capabilities.params.effort?.levels).toEqual(['low', 'high']);
      expect(capabilities.params.effort?.defaultLevel).toBe('high');
    },
  );

  it('limits Gemini 3.1 Pro to its supported thinking levels', () => {
    const capabilities = resolveModelCapabilities(
      makeProvider({ type: 'google-gemini' }),
      'gemini-3.1-pro',
    );

    expect(capabilities.params.effort?.levels).toEqual([
      'low',
      'medium',
      'high',
    ]);
    expect(capabilities.params.effort?.defaultLevel).toBe('high');
  });

  it.each([
    ['gemini-helium', ['minimal', 'low', 'medium', 'high', 'xhigh'], 'high'],
    ['gemini-4-neon', ['low', 'medium', 'high', 'xhigh'], 'high'],
    ['gemini-4-hydrogen', ['low', 'medium', 'high', 'xhigh'], 'high'],
    ['gemini-4-carbon', ['low', 'medium', 'high'], 'medium'],
    ['gemini-4-oxygen', ['low', 'medium', 'high', 'xhigh'], 'high'],
    ['gemini-5-pro', ['low', 'medium', 'high', 'xhigh'], 'high'],
    ['gemini-3.6-flash', ['minimal', 'low', 'medium', 'high'], 'medium'],
    ['gemini-3.8-flash', ['low', 'medium', 'high'], 'medium'],
    ['gemini-flash-latest', ['low', 'medium', 'high'], 'medium'],
    ['gemini-3.5-flash-lite', ['minimal', 'low', 'medium', 'high'], 'minimal'],
    ['gemini-3.1-flash-lite', ['minimal', 'low', 'medium', 'high'], 'minimal'],
    [
      'gemini-flash-lite-latest',
      ['minimal', 'low', 'medium', 'high'],
      'minimal',
    ],
    ['gemini-3-flash-preview', ['minimal', 'low', 'medium', 'high'], 'high'],
    ['gemini-3.1-pro', ['low', 'medium', 'high'], 'high'],
    ['gemini-pro-latest', ['low', 'medium', 'high'], 'high'],
  ])(
    'resolves exact thinkingLevel list and default for %s',
    (model, levels, defaultLevel) => {
      const capabilities = resolveModelCapabilities(
        makeProvider({ type: 'google-gemini' }),
        model,
      );

      expect(capabilities.params.thinking).toEqual({
        modes: ['adaptive'],
        defaultMode: 'adaptive',
      });
      expect(capabilities.params.effort).toEqual({
        levels,
        defaultLevel,
        wireName: 'generationConfig.thinkingConfig.thinkingLevel',
      });
    },
  );

  it('normalizes OpenRouter vendor prefixes and suffixes during capability resolution', () => {
    const openRouter = makeProvider({
      name: 'OpenRouter',
      baseUrl: 'https://openrouter.ai/api/v1',
    });

    const claude = resolveModelCapabilities(
      openRouter,
      'anthropic/claude-haiku-5.5:free',
    );
    expect(claude.params.effort?.defaultLevel).toBe('medium');
    expect(claude.params.temperature?.supported).toBe(false);

    const openai = resolveModelCapabilities(openRouter, '~openai/gpt-5.6:tee');
    expect(openai.params.effort?.levels).toEqual([
      'none',
      'low',
      'medium',
      'high',
      'xhigh',
      'max',
    ]);
    expect(openai.params.reasoningMode).toBeUndefined();
    expect(openai.params.verbosity).toBeUndefined();

    const gemini = resolveModelCapabilities(openRouter, 'google/gemini-helium');
    expect(gemini.params.effort?.levels).toEqual([
      'minimal',
      'low',
      'medium',
      'high',
      'xhigh',
    ]);
  });

  it('respects selected model streaming metadata for Gemini model IDs', () => {
    const capabilities = resolveModelCapabilities(
      makeProvider({
        type: 'google-gemini',
        models: [
          makeModel({ id: 'gemini-2.5-pro-preview', supportsStreaming: false }),
        ],
      }),
      'gemini-2.5-pro-preview',
    );

    expect(capabilities.streaming).toBe(false);
    expect(capabilities.params.maxTokens?.wireName).toBe('maxOutputTokens');
  });
});
