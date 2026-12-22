import { renderHook, act } from '@testing-library/react';
import { useSendRequest } from './use-send-request';
import { useComposerStore } from '@/stores/composer-store';
import { useResponseStore } from '@/stores/response-store';
import { useProviderStore } from '@/stores/provider-store';
import { useHistoryStore } from '@/stores/history-store';
import { useEnvironmentStore } from '@/stores/environment-store';
import { useToastStore } from '@/stores/toast-store';
import { useLanguageStore } from '@/stores/language-store';
import { makeProvider, makeModel, makeMessage } from '@/__tests__/fixtures';

const { mockSendRequest, MockRequestError, MockStreamError } = vi.hoisted(
  () => {
    const mockSendRequest = vi.fn();
    class MockRequestError extends Error {
      status: number;
      rawResponse: Record<string, unknown>;
      rawRequest: Record<string, unknown>;
      requestHeaders: Record<string, string>;
      responseHeaders: Record<string, string>;
      requestUrl: string;
      durationMs: number;
      constructor(
        message: string,
        status: number,
        rawResponse: Record<string, unknown>,
        rawRequest: Record<string, unknown>,
        requestHeaders: Record<string, string>,
        responseHeaders: Record<string, string>,
        requestUrl: string,
        durationMs: number,
      ) {
        super(message);
        this.name = 'RequestError';
        this.status = status;
        this.rawResponse = rawResponse;
        this.rawRequest = rawRequest;
        this.requestHeaders = requestHeaders;
        this.responseHeaders = responseHeaders;
        this.requestUrl = requestUrl;
        this.durationMs = durationMs;
      }
    }
    class MockStreamError extends MockRequestError {
      partialResponse: {
        id: string;
        model: string;
        content: string;
        role: 'assistant';
        finishReason: string | null;
        usage: null;
      };
      constructor(
        message: string,
        status: number,
        rawResponse: Record<string, unknown>,
        rawRequest: Record<string, unknown>,
        requestHeaders: Record<string, string>,
        responseHeaders: Record<string, string>,
        requestUrl: string,
        durationMs: number,
        partialResponse: MockStreamError['partialResponse'],
      ) {
        super(
          message,
          status,
          rawResponse,
          rawRequest,
          requestHeaders,
          responseHeaders,
          requestUrl,
          durationMs,
        );
        this.name = 'StreamError';
        this.partialResponse = partialResponse;
      }
    }
    return { mockSendRequest, MockRequestError, MockStreamError };
  },
);

vi.mock('@/services/llm-client', () => ({
  sendRequest: mockSendRequest,
  RequestError: MockRequestError,
  StreamError: MockStreamError,
}));

// Mock db for the stores that import it
const { mockDb } = vi.hoisted(() => ({
  mockDb: {
    providers: {
      toArray: vi.fn().mockResolvedValue([]),
      add: vi.fn().mockResolvedValue(undefined),
      update: vi.fn().mockResolvedValue(undefined),
      put: vi.fn().mockResolvedValue(undefined),
      delete: vi.fn().mockResolvedValue(undefined),
    },
    history: {
      orderBy: vi.fn().mockReturnValue({
        reverse: vi
          .fn()
          .mockReturnValue({ toArray: vi.fn().mockResolvedValue([]) }),
      }),
      add: vi.fn().mockResolvedValue(undefined),
      delete: vi.fn().mockResolvedValue(undefined),
      clear: vi.fn().mockResolvedValue(undefined),
    },
    environments: {
      toArray: vi.fn().mockResolvedValue([]),
      add: vi.fn().mockResolvedValue(undefined),
      update: vi.fn().mockResolvedValue(undefined),
      delete: vi.fn().mockResolvedValue(undefined),
    },
    settings: {
      get: vi.fn().mockResolvedValue(undefined),
      put: vi.fn().mockResolvedValue(undefined),
    },
  },
}));
vi.mock('@/db', () => ({ db: mockDb }));
vi.mock('@/services/models-api', () => ({
  fetchModelsForProvider: vi.fn().mockResolvedValue([]),
}));

describe('useSendRequest', () => {
  const provider = makeProvider({
    id: 'p1',
    models: [makeModel({ id: 'm1' })],
  });

  beforeEach(() => {
    vi.clearAllMocks();
    // Set up provider store with a valid selection
    useProviderStore.setState({
      providers: [provider],
      selectedProviderId: 'p1',
      selectedModelId: 'm1',
      loaded: true,
    });
    // Set up composer store with a valid message
    useComposerStore.setState({
      messages: [makeMessage({ id: 'msg-1', content: 'Hello' })],
      systemPrompt: '',
      temperature: 1,
      maxTokens: 4096,
      effort: 'medium',
      verbosity: 'medium',
      stream: false,
      customHeaders: [],
    });
    // Reset response store
    useResponseStore.setState({
      isLoading: false,
      isStreaming: false,
      streamingContent: '',
      response: null,
      rawRequest: null,
      rawResponse: null,
      requestHeaders: null,
      responseHeaders: null,
      error: null,
      errorDetail: null,
      durationMs: null,
      statusCode: null,
      sentRequest: null,
    });
    // Reset history store
    useHistoryStore.setState({ entries: [], loaded: true });
    useEnvironmentStore.setState({
      environments: [],
      selectedEnvironmentId: null,
      loaded: true,
    });
    useToastStore.setState({ toasts: [] });
  });

  describe('validation', () => {
    it('blocks invalid thinking budgets and clears the send lock for correction', async () => {
      const model = 'claude-haiku-4-5';
      useProviderStore.setState({
        providers: [
          makeProvider({
            id: 'p1',
            type: 'anthropic',
            models: [makeModel({ id: model })],
          }),
        ],
        selectedProviderId: 'p1',
        selectedModelId: model,
      });
      useComposerStore.setState({
        thinkingEnabled: true,
        thinkingBudgetTokens: 10240,
      });
      const { result } = renderHook(() => useSendRequest());
      await act(async () => {
        await result.current.send();
      });
      expect(useResponseStore.getState().error).toContain(
        'Thinking budget must be',
      );
      expect(mockSendRequest).not.toHaveBeenCalled();
      expect(useResponseStore.getState().isLoading).toBe(false);
      useComposerStore.setState({ thinkingBudgetTokens: 1024 });
      mockSendRequest.mockRejectedValueOnce(new Error('Network test'));
      await act(async () => {
        await result.current.send();
      });
      expect(mockSendRequest).toHaveBeenCalledOnce();
      useComposerStore.setState({ thinkingEnabled: false });
    });
    it('sets error when no provider selected', async () => {
      useProviderStore.setState({
        selectedProviderId: null,
        selectedModelId: null,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(useResponseStore.getState().error).toBe(
        'Please select a provider and model',
      );
      expect(mockSendRequest).not.toHaveBeenCalled();
    });

    it('clears a prior response when validation fails', async () => {
      useResponseStore.setState({
        response: {
          id: '1',
          model: 'm1',
          content: 'Previous answer',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawResponse: { id: '1' },
      });
      useProviderStore.setState({
        selectedProviderId: null,
        selectedModelId: null,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(useResponseStore.getState().response).toBeNull();
      expect(useResponseStore.getState().rawResponse).toBeNull();
      expect(useResponseStore.getState().error).toBe(
        'Please select a provider and model',
      );
    });

    it('sets error when no model selected', async () => {
      useProviderStore.setState({ selectedModelId: null });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(useResponseStore.getState().error).toBe(
        'Please select a provider and model',
      );
    });

    it('sets error when google gemini has no model selected', async () => {
      useProviderStore.setState({
        providers: [
          makeProvider({
            id: 'gemini-provider',
            type: 'google-gemini',
            models: [makeModel({ id: 'gemini-2.5-pro' })],
          }),
        ],
        selectedProviderId: 'gemini-provider',
        selectedModelId: null,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(useResponseStore.getState().error).toBe(
        'Please select a provider and model',
      );
      expect(mockSendRequest).not.toHaveBeenCalled();
    });

    it('sets error and shows a toast when all messages are empty', async () => {
      useComposerStore.setState({ messages: [makeMessage({ content: '' })] });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(useResponseStore.getState().error).toBe(
        'Please enter at least one message',
      );
      expect(useToastStore.getState().toasts[0]?.message).toBe(
        'Please enter at least one message',
      );
    });

    it('accepts messages with only attachments', async () => {
      useComposerStore.setState({
        messages: [
          makeMessage({
            content: '',
            attachments: [{ id: 'a', filename: 'f', mimeType: 't', data: 'd' }],
          }),
        ],
      });
      mockSendRequest.mockResolvedValue({
        response: {
          id: '1',
          model: 'm1',
          content: 'ok',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: {},
        rawResponse: {},
        durationMs: 100,
        statusCode: 200,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(mockSendRequest).toHaveBeenCalled();
    });
  });

  describe('successful request', () => {
    it('sends request and stores result', async () => {
      const sendResult = {
        response: {
          id: '1',
          model: 'm1',
          content: 'Hi',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: { model: 'm1' },
        rawResponse: { id: '1' },
        durationMs: 150,
        statusCode: 200,
      };
      mockSendRequest.mockResolvedValue(sendResult);
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      const state = useResponseStore.getState();
      expect(state.response?.content).toBe('Hi');
      expect(state.rawRequest).toEqual({ model: 'm1' });
      expect(state.rawResponse).toEqual({ id: '1' });
      expect(state.durationMs).toBe(150);
      expect(state.statusCode).toBe(200);
      expect(state.isLoading).toBe(false);
      expect(state.error).toBeNull();
      expect(state.errorDetail).toBeNull();
    });

    it('records new warnings without duplicating existing warnings', async () => {
      const sendResult = {
        response: {
          id: '1',
          model: 'm1',
          content: 'Hi',
          role: 'assistant' as const,
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: {},
        rawResponse: {},
        requestUrl: 'https://api.test.com',
        requestHeaders: {},
        responseHeaders: {},
        durationMs: 1,
        statusCode: 200,
        warning: 'Compatibility warning',
      };
      mockSendRequest.mockResolvedValue(sendResult);
      const { result } = renderHook(() => useSendRequest());

      await act(async () => result.current.send());
      expect(useResponseStore.getState().compatibilityWarnings).toEqual([
        'Compatibility warning',
      ]);

      useComposerStore.setState({
        messages: [makeMessage({ id: 'next', content: 'Again' })],
      });
      useResponseStore.setState({
        compatibilityWarnings: ['Compatibility warning'],
      });
      await act(async () => result.current.send());
      expect(useResponseStore.getState().compatibilityWarnings).toEqual([
        'Compatibility warning',
      ]);
    });

    it('ignores a send while response state is already loading', async () => {
      useResponseStore.setState({ isLoading: true });
      const { result } = renderHook(() => useSendRequest());
      await act(async () => result.current.send());
      expect(mockSendRequest).not.toHaveBeenCalled();
    });

    it('adds entry to history', async () => {
      useComposerStore.setState({
        ...useComposerStore.getState(),
        customHeaders: [{ id: '1', key: 'X-Test', value: 'value' }],
      });
      mockSendRequest.mockResolvedValue({
        response: {
          id: '1',
          model: 'm1',
          content: 'ok',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: {},
        rawResponse: {},
        durationMs: 100,
        statusCode: 200,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(mockDb.history.add).toHaveBeenCalled();
      expect(mockDb.history.add).toHaveBeenCalledWith(
        expect.objectContaining({
          customHeaders: [{ key: 'X-Test', value: 'value' }],
        }),
      );
    });

    it('sends sensitive custom headers but redacts them from history', async () => {
      useComposerStore.setState({
        ...useComposerStore.getState(),
        customHeaders: [
          { id: '1', key: 'X-Custom-Token', value: 'secret-value' },
        ],
      });
      mockSendRequest.mockResolvedValue({
        response: {
          id: '1',
          model: 'm1',
          content: 'ok',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: {},
        rawResponse: {},
        durationMs: 100,
        statusCode: 200,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(mockSendRequest).toHaveBeenCalledWith(
        expect.objectContaining({
          customHeaders: { 'X-Custom-Token': 'secret-value' },
        }),
      );
      expect(mockDb.history.add).toHaveBeenCalledWith(
        expect.objectContaining({
          customHeaders: [{ key: 'X-Custom-Token', value: 'REDACTED' }],
        }),
      );
    });

    it('keeps a completed response and reports a history persistence failure', async () => {
      mockDb.history.add.mockRejectedValueOnce(new Error('Quota exceeded'));
      mockSendRequest.mockResolvedValue({
        response: {
          id: '1',
          model: 'm1',
          content: 'ok',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: {},
        rawResponse: {},
        durationMs: 100,
        statusCode: 200,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
        await Promise.resolve();
      });

      expect(useResponseStore.getState().response?.content).toBe('ok');
      expect(useToastStore.getState().toasts[0]?.message).toBe(
        'Response completed, but history could not be saved locally.',
      );
    });

    it('filters custom headers by non-empty key', async () => {
      useComposerStore.setState({
        ...useComposerStore.getState(),
        customHeaders: [
          { id: '1', key: 'X-Valid', value: 'yes' },
          { id: '2', key: '', value: 'skip' },
        ],
      });
      mockSendRequest.mockResolvedValue({
        response: {
          id: '1',
          model: 'm1',
          content: '',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: {},
        rawResponse: {},
        durationMs: 0,
        statusCode: 200,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(mockSendRequest).toHaveBeenCalledWith(
        expect.objectContaining({
          customHeaders: { 'X-Valid': 'yes' },
        }),
      );
    });

    it('interpolates selected environment variables before sending', async () => {
      useEnvironmentStore.setState({
        environments: [
          {
            id: 'env-1',
            name: 'Local',
            variables: [{ id: 'v1', key: 'customer', value: 'Acme' }],
            createdAt: new Date(),
            updatedAt: new Date(),
          },
        ],
        selectedEnvironmentId: 'env-1',
        loaded: true,
      });
      useComposerStore.setState({
        ...useComposerStore.getState(),
        messages: [makeMessage({ content: 'Hello {{customer}}' })],
        systemPrompt: 'Support {{customer}}',
        customHeaders: [{ id: '1', key: 'X-Customer', value: '{{customer}}' }],
      });
      mockSendRequest.mockResolvedValue({
        response: {
          id: '1',
          model: 'm1',
          content: '',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: {},
        rawResponse: {},
        durationMs: 0,
        statusCode: 200,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(mockSendRequest).toHaveBeenCalledWith(
        expect.objectContaining({
          request: expect.objectContaining({
            messages: [expect.objectContaining({ content: 'Hello Acme' })],
            systemPrompt: 'Support Acme',
          }),
          customHeaders: { 'X-Customer': 'Acme' },
        }),
      );
    });

    it('stops before sending when variables are missing', async () => {
      useComposerStore.setState({
        ...useComposerStore.getState(),
        messages: [makeMessage({ content: 'Hello {{customer}}' })],
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(mockSendRequest).not.toHaveBeenCalled();
      expect(useResponseStore.getState().error).toBe(
        'Missing environment variables: customer',
      );
    });

    it('sends google gemini requests with the selected model id', async () => {
      useProviderStore.setState({
        providers: [
          makeProvider({
            id: 'gemini-provider',
            type: 'google-gemini',
            models: [makeModel({ id: 'gemini-2.5-pro' })],
          }),
        ],
        selectedProviderId: 'gemini-provider',
        selectedModelId: 'gemini-2.5-pro',
      });
      mockSendRequest.mockResolvedValue({
        response: {
          id: '1',
          model: 'gemini-2.5-pro',
          content: '',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: {},
        rawResponse: {},
        durationMs: 0,
        statusCode: 200,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(mockSendRequest).toHaveBeenCalledWith(
        expect.objectContaining({
          request: expect.objectContaining({ model: 'gemini-2.5-pro' }),
        }),
      );
      expect(mockDb.history.add).toHaveBeenCalledWith(
        expect.objectContaining({ modelId: 'gemini-2.5-pro' }),
      );
    });

    it('stores the actual wire stream flag in history when streaming is disabled by compatibility', async () => {
      useProviderStore.setState({
        providers: [
          makeProvider({
            id: 'p1',
            models: [makeModel({ id: 'm1', supportsStreaming: false })],
          }),
        ],
        selectedProviderId: 'p1',
        selectedModelId: 'm1',
      });
      useComposerStore.setState({
        ...useComposerStore.getState(),
        stream: true,
      });
      mockSendRequest.mockResolvedValue({
        response: {
          id: '1',
          model: 'm1',
          content: '',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: {},
        rawResponse: {},
        durationMs: 0,
        statusCode: 200,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(mockDb.history.add).toHaveBeenCalledWith(
        expect.objectContaining({
          request: expect.objectContaining({ stream: false }),
        }),
      );
    });

    it('disables google gemini streaming when the selected model does not support it', async () => {
      useProviderStore.setState({
        providers: [
          makeProvider({
            id: 'gemini-provider',
            type: 'google-gemini',
            models: [
              makeModel({
                id: 'gemini-2.5-pro-preview',
                supportsStreaming: false,
              }),
            ],
          }),
        ],
        selectedProviderId: 'gemini-provider',
        selectedModelId: 'gemini-2.5-pro-preview',
      });
      useComposerStore.setState({
        ...useComposerStore.getState(),
        stream: true,
      });
      mockSendRequest.mockResolvedValue({
        response: {
          id: '1',
          model: 'gemini-2.5-pro-preview',
          content: '',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: {},
        rawResponse: {},
        durationMs: 0,
        statusCode: 200,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(mockSendRequest).toHaveBeenCalledWith(
        expect.objectContaining({
          request: expect.objectContaining({
            model: 'gemini-2.5-pro-preview',
            stream: false,
          }),
        }),
      );
    });

    it('disables stream when model does not support it', async () => {
      useProviderStore.setState({
        providers: [
          makeProvider({
            id: 'p1',
            models: [makeModel({ id: 'm1', supportsStreaming: false })],
          }),
        ],
        selectedProviderId: 'p1',
        selectedModelId: 'm1',
      });
      useComposerStore.setState({
        ...useComposerStore.getState(),
        stream: true,
      });
      mockSendRequest.mockResolvedValue({
        response: {
          id: '1',
          model: 'm1',
          content: '',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: {},
        rawResponse: {},
        durationMs: 0,
        statusCode: 200,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(mockSendRequest).toHaveBeenCalledWith(
        expect.objectContaining({
          request: expect.objectContaining({ stream: false }),
        }),
      );
    });

    it('disables stream for models marked non-streaming by capabilities', async () => {
      useProviderStore.setState({
        providers: [
          makeProvider({
            id: 'p1',
            models: [makeModel({ id: 'gpt-5.5-pro' })],
          }),
        ],
        selectedProviderId: 'p1',
        selectedModelId: 'gpt-5.5-pro',
      });
      useComposerStore.setState({
        ...useComposerStore.getState(),
        stream: true,
        paramEnabled: {
          ...useComposerStore.getState().paramEnabled,
          temperature: true,
        },
      });
      mockSendRequest.mockResolvedValue({
        response: {
          id: '1',
          model: 'gpt-5.5-pro',
          content: '',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: {},
        rawResponse: {},
        durationMs: 0,
        statusCode: 200,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(mockSendRequest).toHaveBeenCalledWith(
        expect.objectContaining({
          request: expect.objectContaining({
            model: 'gpt-5.5-pro',
            stream: false,
          }),
        }),
      );
      expect(useResponseStore.getState().compatibilityWarnings).toContain(
        'Temperature was omitted: Use reasoning effort and verbosity controls for GPT-5 models.',
      );
    });

    it('filters unsupported params before sending capability-specific models', async () => {
      useProviderStore.setState({
        providers: [
          makeProvider({
            id: 'p1',
            models: [makeModel({ id: 'gpt-5.5' })],
          }),
        ],
        selectedProviderId: 'p1',
        selectedModelId: 'gpt-5.5',
      });
      useComposerStore.setState({
        ...useComposerStore.getState(),
        temperature: 0.7,
        topP: 0.9,
        frequencyPenalty: 0.5,
        presencePenalty: 0.3,
        maxTokens: 2048,
        paramEnabled: {
          temperature: true,
          maxTokens: true,
          topP: true,
          topK: false,
          frequencyPenalty: true,
          presencePenalty: true,
        },
      });
      mockSendRequest.mockResolvedValue({
        response: {
          id: '1',
          model: 'gpt-5.5',
          content: '',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: {},
        rawResponse: {},
        durationMs: 0,
        statusCode: 200,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(mockSendRequest).toHaveBeenCalledWith(
        expect.objectContaining({
          request: expect.objectContaining({
            model: 'gpt-5.5',
            temperature: undefined,
            topP: undefined,
            frequencyPenalty: undefined,
            presencePenalty: undefined,
            maxTokens: 2048,
          }),
        }),
      );
    });

    it('sends effort and verbosity for models that support them', async () => {
      useProviderStore.setState({
        providers: [
          makeProvider({
            id: 'p1',
            protocol: 'openai-chat-completions',
            baseUrl: 'https://api.openai.com/v1',
            models: [makeModel({ id: 'gpt-5.5' })],
          }),
        ],
        selectedProviderId: 'p1',
        selectedModelId: 'gpt-5.5',
      });
      useComposerStore.setState({
        ...useComposerStore.getState(),
        effort: 'high',
        verbosity: 'low',
      });
      mockSendRequest.mockResolvedValue({
        response: {
          id: '1',
          model: 'gpt-5.5',
          content: '',
          role: 'assistant',
          finishReason: 'stop',
          usage: null,
        },
        rawRequest: {},
        rawResponse: {},
        durationMs: 0,
        statusCode: 200,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(mockSendRequest).toHaveBeenCalledWith(
        expect.objectContaining({
          request: expect.objectContaining({
            model: 'gpt-5.5',
            effort: 'high',
            verbosity: 'low',
          }),
        }),
      );
    });
  });

  describe('error handling', () => {
    it('handles StreamError with partial content and history details', async () => {
      mockSendRequest.mockRejectedValue(
        new MockStreamError(
          'connection reset',
          200,
          {
            interrupted: true,
            streamError: 'connection reset',
            chunks: [{ id: '1' }],
          },
          { model: 'm1' },
          { Authorization: 'Bearer token' },
          { 'content-type': 'text/event-stream' },
          'https://api.example.com/v1/chat',
          180,
          {
            id: '1',
            model: 'm1',
            content: 'Partial answer',
            role: 'assistant',
            finishReason: null,
            usage: null,
          },
        ),
      );
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      const state = useResponseStore.getState();
      expect(state.error).toBe('Response interrupted');
      expect(state.errorDetail).toBe('connection reset');
      expect(state.response?.content).toBe('Partial answer');
      expect(state.rawResponse).toMatchObject({ interrupted: true });
      expect(state.statusCode).toBe(200);
      expect(mockDb.history.add).toHaveBeenCalledWith(
        expect.objectContaining({
          response: expect.objectContaining({ content: 'Partial answer' }),
          error: 'Response interrupted: connection reset',
          rawResponse: expect.objectContaining({ interrupted: true }),
        }),
      );
    });

    it('localizes an interrupted stream summary', async () => {
      useLanguageStore.setState({ language: 'zh-TW' });
      mockSendRequest.mockRejectedValue(
        new MockStreamError(
          'connection reset',
          200,
          { interrupted: true },
          { model: 'm1' },
          {},
          {},
          'https://api.example.com/v1/chat',
          180,
          {
            id: '1',
            model: 'm1',
            content: 'Partial answer',
            role: 'assistant',
            finishReason: null,
            usage: null,
          },
        ),
      );
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(useResponseStore.getState().error).toBe('回應已中斷');
      expect(mockDb.history.add).toHaveBeenCalledWith(
        expect.objectContaining({ error: '回應已中斷: connection reset' }),
      );
    });

    it('handles RequestError', async () => {
      mockSendRequest.mockRejectedValue(
        new MockRequestError(
          'HTTP 401: Unauthorized',
          401,
          { error: 'bad' },
          { model: 'm1' },
          { Authorization: 'Bearer token' },
          { 'x-request-id': 'abc' },
          'https://api.example.com/v1/chat',
          100,
        ),
      );
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      const state = useResponseStore.getState();
      expect(state.error).toBe('Provider returned HTTP 401');
      expect(state.errorDetail).toBe('bad');
      expect(state.rawRequest).toEqual({ model: 'm1' });
      expect(state.rawResponse).toEqual({ error: 'bad' });
      expect(state.durationMs).toBe(100);
      expect(state.statusCode).toBe(401);
      expect(state.isLoading).toBe(false);
      // Also saves to history with error
      expect(mockDb.history.add).toHaveBeenCalled();
    });

    it('uses nested provider error messages when present', async () => {
      mockSendRequest.mockRejectedValue(
        new MockRequestError(
          'HTTP 429',
          429,
          { error: { message: 'rate limited' } },
          {},
          {},
          {},
          'https://api.example.com/v1/chat',
          50,
        ),
      );
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(useResponseStore.getState().errorDetail).toBe('rate limited');
      expect(mockDb.history.add).toHaveBeenCalledWith(
        expect.objectContaining({
          error: 'Provider returned HTTP 429: rate limited',
        }),
      );
    });

    it('uses top-level provider messages when error detail is blank', async () => {
      mockSendRequest.mockRejectedValue(
        new MockRequestError(
          'HTTP 400',
          400,
          { error: '', message: 'bad request' },
          {},
          {},
          {},
          'https://api.example.com/v1/chat',
          50,
        ),
      );
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(useResponseStore.getState().errorDetail).toBe('bad request');
    });

    it('handles RequestError without provider detail', async () => {
      mockSendRequest.mockRejectedValue(
        new MockRequestError(
          'HTTP 500',
          500,
          {},
          {},
          {},
          {},
          'https://api.example.com/v1/chat',
          50,
        ),
      );
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(useResponseStore.getState().errorDetail).toBeNull();
      expect(mockDb.history.add).toHaveBeenCalledWith(
        expect.objectContaining({ error: 'Provider returned HTTP 500' }),
      );
    });

    it('handles TimeoutError', async () => {
      mockSendRequest.mockRejectedValue(
        new DOMException('Timed out', 'TimeoutError'),
      );
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(useResponseStore.getState().error).toBe('Request timed out');
      expect(useResponseStore.getState().errorDetail).toBe('Timed out');
    });

    it('handles AbortError', async () => {
      mockSendRequest.mockRejectedValue(
        new DOMException('Aborted', 'AbortError'),
      );
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(useResponseStore.getState().error).toBe('Request cancelled');
      expect(useResponseStore.getState().errorDetail).toBeNull();
    });

    it('handles network-style Error with a clearer message', async () => {
      mockSendRequest.mockRejectedValue(new Error('Load failed'));
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      const state = useResponseStore.getState();
      expect(state.error).toBe(
        'Network request failed before the provider responded',
      );
      expect(state.errorDetail).toContain('Load failed');
      expect(state.rawResponse).toEqual(
        expect.objectContaining({
          type: 'network_error',
          message: 'Load failed',
        }),
      );
    });

    it.each([
      'Failed to fetch',
      'NetworkError when attempting to fetch resource',
      'network error',
      'fetch failed',
      'The network connection was lost',
    ])('handles network-style Error: %s', async (message) => {
      mockSendRequest.mockRejectedValue(new Error(message));
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(useResponseStore.getState().error).toBe(
        'Network request failed before the provider responded',
      );
    });

    it('handles generic Error', async () => {
      mockSendRequest.mockRejectedValue(new Error('Network failed'));
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(useResponseStore.getState().error).toBe(
        'Unexpected request error',
      );
      expect(useResponseStore.getState().errorDetail).toBe('Network failed');
    });

    it('handles non-Error thrown values', async () => {
      mockSendRequest.mockRejectedValue('string error');
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      expect(useResponseStore.getState().error).toBe('Unknown');
      expect(useResponseStore.getState().errorDetail).toBe('string error');
    });
  });

  describe('streaming', () => {
    it('calls onStreamChunk callback during streaming', async () => {
      mockSendRequest.mockImplementation(
        async (options: {
          onStreamChunk?: (chunk: { content: string }) => void;
        }) => {
          options.onStreamChunk?.({ content: 'Hello' });
          options.onStreamChunk?.({ content: ' World' });
          return {
            response: {
              id: '1',
              model: 'm1',
              content: 'Hello World',
              role: 'assistant',
              finishReason: 'stop',
              usage: null,
            },
            rawRequest: {},
            rawResponse: {},
            durationMs: 100,
            statusCode: 200,
          };
        },
      );
      useComposerStore.setState({
        ...useComposerStore.getState(),
        stream: true,
      });
      const { result } = renderHook(() => useSendRequest());

      await act(async () => {
        await result.current.send();
      });

      const state = useResponseStore.getState();
      expect(state.response?.content).toBe('Hello World');
      expect(state.streamingContent).toBe('');
      expect(state.isStreaming).toBe(false); // finally block sets it to false
    });

    it('ignores empty stream chunks', async () => {
      mockSendRequest.mockImplementation(async (options) => {
        options.onStreamChunk?.({ content: '' });
        return {
          response: {
            id: '1',
            model: 'm1',
            content: '',
            role: 'assistant',
            finishReason: 'stop',
            usage: null,
          },
          rawRequest: {},
          rawResponse: {},
          requestUrl: '',
          requestHeaders: {},
          responseHeaders: {},
          durationMs: 1,
          statusCode: 200,
        };
      });
      const { result } = renderHook(() => useSendRequest());
      await act(async () => result.current.send());
      expect(useResponseStore.getState().streamingContent).toBe('');
    });
  });

  describe('cancel', () => {
    it('aborts the request from a different hook instance', async () => {
      mockSendRequest.mockImplementation(
        (options: { signal: AbortSignal }) =>
          new Promise((_resolve, reject) => {
            options.signal.addEventListener('abort', () =>
              reject(new DOMException('Aborted', 'AbortError')),
            );
          }),
      );

      const { result: sender } = renderHook(() => useSendRequest());
      const { result: canceller } = renderHook(() => useSendRequest());

      let sendPromise: Promise<void>;
      act(() => {
        sendPromise = sender.current.send();
      });

      act(() => {
        canceller.current.cancel();
      });

      await act(async () => {
        await sendPromise!;
      });

      expect(useResponseStore.getState().error).toBe('Request cancelled');
    });

    it('aborts the request', async () => {
      mockSendRequest.mockImplementation(
        (options: { signal: AbortSignal }) =>
          new Promise((_resolve, reject) => {
            options.signal.addEventListener('abort', () =>
              reject(new DOMException('Aborted', 'AbortError')),
            );
          }),
      );

      const { result } = renderHook(() => useSendRequest());

      let sendPromise: Promise<void>;
      act(() => {
        sendPromise = result.current.send();
      });

      act(() => {
        result.current.cancel();
      });

      await act(async () => {
        await sendPromise!;
      });

      expect(useResponseStore.getState().error).toBe('Request cancelled');
    });
  });
});
