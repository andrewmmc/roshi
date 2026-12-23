import {
  clearModelsCache,
  fetchModelsFromApi,
  fetchModelsForProvider,
} from './models-api';

const mockModels = {
  openai: {
    id: 'openai',
    name: 'OpenAI',
    models: {
      'gpt-4': {
        id: 'gpt-4',
        name: 'GPT-4',
        release_date: '2023-03-14',
        modalities: { input: ['text'], output: ['text'] },
        limit: { context: 8192, output: 4096 },
      },
      'gpt-3.5-turbo': {
        id: 'gpt-3.5-turbo',
        name: 'GPT-3.5 Turbo',
        release_date: '2023-01-01',
        modalities: { input: ['text'], output: ['text'] },
      },
      'text-embedding-ada-002': {
        id: 'text-embedding-ada-002',
        name: 'Embedding',
        modalities: { input: ['text'], output: ['text'] },
      },
    },
  },
  anthropic: {
    id: 'anthropic',
    name: 'Anthropic',
    models: {
      'claude-3-opus': {
        id: 'claude-3-opus',
        name: 'Claude 3 Opus',
        release_date: '2024-03-04',
        modalities: { input: ['text'], output: ['text'] },
      },
    },
  },
  google: {
    id: 'google',
    name: 'Google Gemini',
    models: {
      'gemini-2.5-pro': {
        id: 'gemini-2.5-pro',
        name: 'Gemini 2.5 Pro',
        release_date: '2025-06-17',
        modalities: { input: ['text', 'image'], output: ['text'] },
      },
      'gemini-2.0-flash': {
        id: 'gemini-2.0-flash',
        name: 'Gemini 2.0 Flash',
        release_date: '2025-02-05',
        modalities: { input: ['text'], output: ['text'] },
      },
      'gemini-embedding-001': {
        id: 'gemini-embedding-001',
        name: 'Gemini Embedding',
        release_date: '2025-03-07',
        modalities: { input: ['text'], output: ['text'] },
      },
      'gemini-old': {
        id: 'gemini-old',
        name: 'Old Gemini',
        status: 'deprecated',
        modalities: { input: ['text'], output: ['text'] },
      },
      'gemini-image-only': {
        id: 'gemini-image-only',
        name: 'Gemini Image Only',
        modalities: { input: ['text'], output: ['image'] },
      },
    },
  },
  openrouter: {
    id: 'openrouter',
    name: 'OpenRouter',
    models: {
      'openai/gpt-4': {
        id: 'openai/gpt-4',
        name: 'GPT-4 via OR',
        release_date: '2023-03-14',
        modalities: { input: ['text'], output: ['text'] },
      },
      'anthropic/claude-3': {
        id: 'anthropic/claude-3',
        name: 'Claude 3 via OR',
        release_date: '2024-03-04',
        modalities: { input: ['text'], output: ['text'] },
      },
      'meta/llama-3': {
        id: 'meta/llama-3',
        name: 'Llama 3 via OR',
        release_date: '2024-04-18',
        modalities: { input: ['text'], output: ['text'] },
      },
    },
  },
};

describe('models-api', () => {
  beforeEach(() => {
    vi.restoreAllMocks();
    localStorage.clear();
    clearModelsCache();
  });

  describe('fetchModelsFromApi', () => {
    beforeEach(() => {
      vi.setSystemTime(new Date('2026-01-02T03:04:05Z'));
    });

    afterEach(() => {
      vi.useRealTimers();
    });

    it('discovers the current OpenAI and Claude lineup without a model allowlist', async () => {
      const currentIds = {
        openai: ['gpt-6-astra', 'gpt-6.1-sol', 'gpt-6-sol', 'gpt-6-luna'],
        anthropic: [
          'claude-fable-5-1',
          'claude-opus-5-5',
          'claude-sonnet-5-5',
          'claude-haiku-4-5',
          'claude-haiku-4-5-20251001',
        ],
      };
      const data = Object.fromEntries(
        Object.entries(currentIds).map(([provider, ids]) => [
          provider,
          {
            models: Object.fromEntries(
              ids.map((id) => [
                id,
                {
                  id,
                  name: id,
                  modalities: { input: ['text', 'image'], output: ['text'] },
                },
              ]),
            ),
          },
        ]),
      );
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({ ok: true, json: async () => data }),
      );
      const result = await fetchModelsFromApi();
      for (const provider of ['openai', 'anthropic'] as const) {
        expect(result[provider].map((model) => model.id)).toEqual(
          currentIds[provider],
        );
        expect(result[provider].every((model) => model.supportsStreaming)).toBe(
          true,
        );
      }
    });

    it('fetches and returns models for all providers', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () => Promise.resolve(mockModels),
        }),
      );

      const result = await fetchModelsFromApi();

      expect(result.openai).toHaveLength(2); // excludes embedding
      expect(result.anthropic).toHaveLength(1);
      expect(result.google).toHaveLength(2); // excludes embedding, deprecated, and non-text-output models
      expect(result.openrouter).toHaveLength(5); // hardcoded (auto, free) + all chat models
    });

    it('excludes embedding models', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () => Promise.resolve(mockModels),
        }),
      );

      const result = await fetchModelsFromApi();
      const ids = result.openai.map((m) => m.id);
      expect(ids).not.toContain('text-embedding-ada-002');
    });

    it('excludes realtime, audio, moderation, and Live API models', async () => {
      const textModel = (id: string) => ({
        id,
        name: id,
        modalities: { input: ['text', 'audio'], output: ['text'] },
      });
      const ids = [
        'gpt-realtime',
        'gpt-4o-realtime-preview',
        'gpt-4o-mini-transcribe',
        'gpt-4o-mini-tts',
        'omni-moderation-latest',
        'gpt-5.5',
        'gpt-4o-search-preview',
      ];
      const googleIds = [
        'gemini-2.5-flash-preview-tts',
        'gemini-live-2.5-flash',
        'gemini-2.0-flash-live-001',
        'gemini-3-flash',
      ];
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () =>
            Promise.resolve({
              openai: {
                id: 'openai',
                name: 'OpenAI',
                models: Object.fromEntries(
                  ids.map((id) => [id, textModel(id)]),
                ),
              },
              google: {
                id: 'google',
                name: 'Google',
                models: Object.fromEntries(
                  googleIds.map((id) => [id, textModel(id)]),
                ),
              },
            }),
        }),
      );

      const result = await fetchModelsFromApi();

      expect(result.openai.map((m) => m.id).sort()).toEqual([
        'gpt-4o-search-preview',
        'gpt-5.5',
      ]);
      expect(result.google.map((m) => m.id)).toEqual(['gemini-3-flash']);
    });

    it('excludes Interactions-only Gemini Deep Research agents', async () => {
      const textModel = (id: string) => ({
        id,
        name: id,
        modalities: { input: ['text'], output: ['text'] },
      });
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () =>
            Promise.resolve({
              openai: {
                id: 'openai',
                name: 'OpenAI',
                models: { 'o3-deep-research': textModel('o3-deep-research') },
              },
              google: {
                id: 'google',
                name: 'Google',
                models: Object.fromEntries(
                  [
                    'deep-research-preview-04-2026',
                    'deep-research-max-preview-04-2026',
                    'gemini-helium',
                  ].map((id) => [id, textModel(id)]),
                ),
              },
            }),
        }),
      );

      const result = await fetchModelsFromApi();

      expect(result.google.map((m) => m.id)).toEqual(['gemini-helium']);
      expect(result.openai.map((m) => m.id)).toEqual(['o3-deep-research']);
    });

    it('excludes Gemini embedding, deprecated, and non-text-output models', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () => Promise.resolve(mockModels),
        }),
      );

      const result = await fetchModelsFromApi();
      const ids = result.google.map((m) => m.id);

      expect(ids).toEqual(['gemini-2.5-pro', 'gemini-2.0-flash']);
      expect(ids).not.toContain('gemini-embedding-001');
      expect(ids).not.toContain('gemini-old');
      expect(ids).not.toContain('gemini-image-only');
    });

    it('sorts by release_date descending', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () => Promise.resolve(mockModels),
        }),
      );

      const result = await fetchModelsFromApi();
      expect(result.openai[0].id).toBe('gpt-4'); // 2023-03-14
      expect(result.openai[1].id).toBe('gpt-3.5-turbo'); // 2023-01-01
    });

    it('openrouter: hardcoded models first, then all chat models by release date', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () => Promise.resolve(mockModels),
        }),
      );

      const result = await fetchModelsFromApi();
      expect(result.openrouter.map((m) => m.id)).toEqual([
        'openrouter/auto',
        'openrouter/free',
        'meta/llama-3', // 2024-04-18
        'anthropic/claude-3', // 2024-03-04
        'openai/gpt-4', // 2023-03-14
      ]);
    });

    it('throws on non-ok response', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({ ok: false, status: 500 }),
      );
      await expect(fetchModelsFromApi()).rejects.toThrow(
        'Failed to fetch models: 500',
      );
    });

    it('returns empty arrays for missing providers', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () => Promise.resolve({}),
        }),
      );

      const result = await fetchModelsFromApi();
      expect(result.openai).toEqual([]);
      expect(result.anthropic).toEqual([]);
      expect(result.google).toEqual([]);
      expect(result.openrouter).toHaveLength(2); // hardcoded auto + free
      expect(result.openrouter[0].id).toBe('openrouter/auto');
      expect(result.openrouter[1].id).toBe('openrouter/free');
    });

    it('handles models without release_date', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () =>
            Promise.resolve({
              openai: {
                id: 'openai',
                name: 'OpenAI',
                models: {
                  'model-a': {
                    id: 'model-a',
                    name: 'A',
                    modalities: { output: ['text'] },
                  },
                  'model-b': {
                    id: 'model-b',
                    name: 'B',
                    release_date: '2024-01-01',
                    modalities: { output: ['text'] },
                  },
                },
              },
            }),
        }),
      );

      const result = await fetchModelsFromApi();
      // model-b has date, so comes first
      expect(result.openai[0].id).toBe('model-b');
      expect(result.openai[1].id).toBe('model-a');
    });

    it('uses id as displayName fallback', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () =>
            Promise.resolve({
              openai: {
                id: 'openai',
                name: 'OpenAI',
                models: {
                  'no-name': {
                    id: 'no-name',
                    name: '',
                    modalities: { output: ['text'] },
                  },
                },
              },
            }),
        }),
      );

      const result = await fetchModelsFromApi();
      expect(result.openai[0].displayName).toBe('no-name');
    });

    it('sets supportsStreaming to true', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () => Promise.resolve(mockModels),
        }),
      );

      const result = await fetchModelsFromApi();
      expect(result.openai.every((m) => m.supportsStreaming)).toBe(true);
    });

    it('overrides OpenAI GPT-5.5 Pro streaming support', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () =>
            Promise.resolve({
              openai: {
                id: 'openai',
                name: 'OpenAI',
                models: {
                  'gpt-5.5': {
                    id: 'gpt-5.5',
                    name: 'GPT-5.5',
                    modalities: { output: ['text'] },
                  },
                  'gpt-5.5-pro': {
                    id: 'gpt-5.5-pro',
                    name: 'GPT-5.5 Pro',
                    modalities: { output: ['text'] },
                  },
                },
              },
            }),
        }),
      );

      const result = await fetchModelsFromApi();

      expect(
        result.openai.find((m) => m.id === 'gpt-5.5')?.supportsStreaming,
      ).toBe(true);
      expect(
        result.openai.find((m) => m.id === 'gpt-5.5-pro')?.supportsStreaming,
      ).toBe(false);
    });

    it('maps models.dev metadata onto provider model capabilities', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () => Promise.resolve(mockModels),
        }),
      );

      const result = await fetchModelsFromApi();
      const model = result.openai.find((m) => m.id === 'gpt-4');

      expect(model).toEqual(
        expect.objectContaining({
          source: 'models.dev',
          lastSyncedAt: new Date('2026-01-02T03:04:05Z').getTime(),
          maxTokens: 4096,
          capabilities: expect.objectContaining({
            inputModalities: ['text'],
            outputModalities: ['text'],
            tokenLimits: { context: 8192, output: 4096 },
          }),
        }),
      );
    });

    it('marks OpenRouter hardcoded models as built-in overrides', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () => Promise.resolve(mockModels),
        }),
      );

      const result = await fetchModelsFromApi();

      expect(result.openrouter[0]).toEqual(
        expect.objectContaining({ source: 'builtin-override' }),
      );
      expect(result.openrouter[1]).toEqual(
        expect.objectContaining({ source: 'builtin-override' }),
      );
    });

    it('uses cached models and restores missing hardcoded OpenRouter models', async () => {
      localStorage.setItem(
        'llm-tester-models-cache',
        JSON.stringify({
          timestamp: Date.now(),
          data: {
            openai: [],
            anthropic: [],
            openrouter: [
              {
                id: 'openrouter/auto',
                name: 'openrouter/auto',
                displayName: 'Auto',
                supportsStreaming: true,
              },
            ],
          },
        }),
      );
      vi.stubGlobal('fetch', vi.fn());

      const result = await fetchModelsFromApi();

      expect(fetch).not.toHaveBeenCalled();
      expect(result.google).toEqual([]);
      expect(result.openrouter.map((m) => m.id)).toEqual([
        'openrouter/free',
        'openrouter/auto',
      ]);
    });

    it('ignores expired and invalid cache entries', async () => {
      localStorage.setItem(
        'llm-tester-models-cache',
        JSON.stringify({ timestamp: 0, data: mockModels }),
      );
      vi.stubGlobal(
        'fetch',
        vi
          .fn()
          .mockResolvedValue({ ok: true, json: () => Promise.resolve({}) }),
      );

      await fetchModelsFromApi();
      expect(fetch).toHaveBeenCalledTimes(1);

      localStorage.setItem('llm-tester-models-cache', '{bad json');
      await fetchModelsFromApi();
      expect(fetch).toHaveBeenCalledTimes(2);
    });

    it('ignores cache write failures', async () => {
      vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
        throw new Error('full');
      });
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () => Promise.resolve(mockModels),
        }),
      );

      await expect(fetchModelsFromApi()).resolves.toEqual(
        expect.objectContaining({ openai: expect.any(Array) }),
      );
    });
  });

  describe('fetchModelsForProvider', () => {
    it('returns models for known provider', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () => Promise.resolve(mockModels),
        }),
      );

      const models = await fetchModelsForProvider('openai');
      expect(models.length).toBeGreaterThan(0);
    });

    it('is case-insensitive', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () => Promise.resolve(mockModels),
        }),
      );

      const models = await fetchModelsForProvider('OpenAI');
      expect(models.length).toBeGreaterThan(0);
    });

    it('returns empty array for unknown provider', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () => Promise.resolve(mockModels),
        }),
      );

      const models = await fetchModelsForProvider('unknown');
      expect(models).toEqual([]);
    });

    it('maps the Google Gemini built-in provider to google models', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () => Promise.resolve(mockModels),
        }),
      );

      const models = await fetchModelsForProvider('Google Gemini');
      expect(models.map((m) => m.id)).toEqual([
        'gemini-2.5-pro',
        'gemini-2.0-flash',
      ]);
    });

    it('parses temperature, reasoning, reasoning_options, experimental modes, and canonical_model_id', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () =>
            Promise.resolve({
              openai: {
                id: 'openai',
                name: 'OpenAI',
                models: {
                  'gpt-next': {
                    id: 'gpt-next',
                    name: 'GPT Next',
                    canonical_model_id: 'gpt-6.3',
                    temperature: false,
                    reasoning: true,
                    reasoning_options: ['low', 'medium', 'high', 'xhigh'],
                    experimental: { modes: ['pro'] },
                    modalities: { input: ['text'], output: ['text'] },
                  },
                  'gpt-reasoner-default': {
                    id: 'gpt-reasoner-default',
                    name: 'GPT Reasoner Default',
                    reasoning: true,
                    modalities: { input: ['text'], output: ['text'] },
                  },
                },
              },
              google: {
                id: 'google',
                name: 'Google',
                models: {
                  'gemini-4-neon': {
                    id: 'gemini-4-neon',
                    name: 'Gemini 4 Neon',
                    reasoning: true,
                    reasoning_options: ['low', 'high', 'xhigh'],
                    modalities: { input: ['text'], output: ['text'] },
                  },
                  'gemini-non-reasoning': {
                    id: 'gemini-non-reasoning',
                    name: 'Gemini Non-Reasoning',
                    reasoning: false,
                    modalities: { input: ['text'], output: ['text'] },
                  },
                },
              },
              anthropic: {
                id: 'anthropic',
                name: 'Anthropic',
                models: {
                  'claude-next': {
                    id: 'claude-next',
                    name: 'Claude Next',
                    reasoning: true,
                    reasoning_options: ['low', 'xhigh'],
                    modalities: { input: ['text'], output: ['text'] },
                  },
                },
              },
            }),
        }),
      );

      const openaiModels = await fetchModelsForProvider('openai');
      const gptNext = openaiModels.find((m) => m.id === 'gpt-next');
      expect(gptNext?.capabilities).toMatchObject({
        canonicalModelId: 'gpt-6.3',
        params: {
          temperature: {
            supported: false,
            reason: 'request.reasonUnsupportedSampling',
          },
          effort: {
            levels: ['low', 'medium', 'high', 'xhigh'],
            defaultLevel: 'medium',
            wireName: 'reasoning.effort',
          },
          reasoningMode: {
            levels: ['standard', 'pro'],
            defaultLevel: 'standard',
            wireName: 'reasoning.mode',
          },
        },
      });
      const gptReasoner = openaiModels.find(
        (m) => m.id === 'gpt-reasoner-default',
      );
      expect(gptReasoner?.capabilities?.params?.effort).toEqual({
        levels: ['low', 'medium', 'high'],
        defaultLevel: 'medium',
        wireName: 'reasoning.effort',
      });

      const googleModels = await fetchModelsForProvider('google');
      const neon = googleModels.find((m) => m.id === 'gemini-4-neon');
      expect(neon?.capabilities?.params?.effort).toEqual({
        levels: ['low', 'high', 'xhigh'],
        defaultLevel: 'high',
        wireName: 'generationConfig.thinkingConfig.thinkingLevel',
      });
      const nonReasoning = googleModels.find(
        (m) => m.id === 'gemini-non-reasoning',
      );
      expect(nonReasoning?.capabilities?.params?.thinking).toBeUndefined();

      const anthropicModels = await fetchModelsForProvider('anthropic');
      expect(anthropicModels[0]?.capabilities?.params?.effort).toEqual({
        levels: ['low', 'xhigh'],
        defaultLevel: 'low',
        wireName: 'output_config.effort',
      });
    });

    it('filters incompatible Google endpoints and OpenRouter media/guard models', async () => {
      vi.stubGlobal(
        'fetch',
        vi.fn().mockResolvedValue({
          ok: true,
          json: () =>
            Promise.resolve({
              google: {
                id: 'google',
                name: 'Google',
                models: {
                  'gemini-4-neon': {
                    id: 'gemini-4-neon',
                    name: 'Gemini 4 Neon',
                    modalities: { input: ['text'], output: ['text'] },
                  },
                  'gemini-2.5-flash-live-001': {
                    id: 'gemini-2.5-flash-live-001',
                    name: 'Live',
                    modalities: { input: ['text'], output: ['text'] },
                  },
                  'deep-research-pro-preview-12-2025': {
                    id: 'deep-research-pro-preview-12-2025',
                    name: 'Deep Research',
                    modalities: { input: ['text'], output: ['text'] },
                  },
                  'lyria-realtime-exp': {
                    id: 'lyria-realtime-exp',
                    name: 'Lyria',
                    modalities: { input: ['text'], output: ['text'] },
                  },
                  'gemini-2.5-flash-image-preview': {
                    id: 'gemini-2.5-flash-image-preview',
                    name: 'Image',
                    modalities: { input: ['text'], output: ['text'] },
                  },
                  'gemini-2.5-flash-native-audio-dialog': {
                    id: 'gemini-2.5-flash-native-audio-dialog',
                    name: 'Audio',
                    modalities: { input: ['text'], output: ['text'] },
                  },
                },
              },
              openrouter: {
                id: 'openrouter',
                name: 'OpenRouter',
                models: {
                  'openai/gpt-5.6': {
                    id: 'openai/gpt-5.6',
                    name: 'GPT-5.6',
                    modalities: { input: ['text'], output: ['text'] },
                  },
                  'meta-llama/llama-guard-4-12b': {
                    id: 'meta-llama/llama-guard-4-12b',
                    name: 'Llama Guard',
                    modalities: { input: ['text'], output: ['text'] },
                  },
                  'openai/gpt-image-1.5': {
                    id: 'openai/gpt-image-1.5',
                    name: 'GPT Image',
                    modalities: { input: ['text'], output: ['text'] },
                  },
                  'google/lyria-2': {
                    id: 'google/lyria-2',
                    name: 'Lyria 2',
                    modalities: { input: ['text'], output: ['text'] },
                  },
                  'black-forest-labs/flux-2-pro': {
                    id: 'black-forest-labs/flux-2-pro',
                    name: 'Flux',
                    modalities: { input: ['text'], output: ['text'] },
                  },
                },
              },
            }),
        }),
      );

      const googleModels = await fetchModelsForProvider('google');
      expect(googleModels.map((m) => m.id)).toEqual(['gemini-4-neon']);

      const openRouterModels = await fetchModelsForProvider('openrouter');
      expect(openRouterModels.map((m) => m.id)).toEqual([
        'openrouter/auto',
        'openrouter/free',
        'openai/gpt-5.6',
      ]);
    });
  });
});
