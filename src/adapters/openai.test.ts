import { openaiAdapter } from './openai';
import {
  makeProvider,
  makeRequest,
  makeMessage,
  makeOpenAIResponse,
} from '@/__tests__/fixtures';

describe('openaiAdapter', () => {
  describe('buildRequestBody', () => {
    const provider = makeProvider();

    it('builds basic request body', () => {
      const request = makeRequest({ model: 'gpt-4', stream: false });
      const body = openaiAdapter.buildRequestBody(request, provider);

      expect(body.model).toBe('gpt-4');
      expect(body.stream).toBe(false);
      expect(body.messages).toEqual([{ role: 'user', content: 'Hello' }]);
      expect(body.stream_options).toBeUndefined();
    });

    it('omits Responses-only verbosity on Chat Completions', () => {
      const request = makeRequest({
        model: 'gpt-5.5',
        effort: 'low',
        verbosity: 'high',
      });
      const body = openaiAdapter.buildRequestBody(request, provider);

      expect(body.reasoning_effort).toBe('low');
      expect(body).not.toHaveProperty('verbosity');
    });

    it('sends unified reasoning effort for OpenRouter requests', () => {
      const openRouter = makeProvider({
        name: 'OpenRouter',
        baseUrl: 'https://openrouter.ai/api/v1',
      });
      const body = openaiAdapter.buildRequestBody(
        makeRequest({
          model: 'openai/gpt-5.6',
          effort: 'high',
          maxTokens: 2048,
          temperature: 0.7,
        }),
        openRouter,
      );

      expect(body.reasoning).toEqual({ effort: 'high' });
      expect(body).not.toHaveProperty('reasoning_effort');
      expect(body.max_tokens).toBe(2048);
      expect(body.temperature).toBe(0.7);
    });

    it('prepends system prompt as first message', () => {
      const request = makeRequest({ systemPrompt: 'You are helpful.' });
      const body = openaiAdapter.buildRequestBody(request, provider);
      const messages = body.messages as Array<{
        role: string;
        content: string;
      }>;

      expect(messages[0]).toEqual({
        role: 'system',
        content: 'You are helpful.',
      });
      expect(messages[1]).toEqual({ role: 'user', content: 'Hello' });
    });

    it('omits system prompt when empty', () => {
      const request = makeRequest({ systemPrompt: '' });
      const body = openaiAdapter.buildRequestBody(request, provider);
      const messages = body.messages as Array<{
        role: string;
        content: string;
      }>;

      expect(messages).toHaveLength(1);
      expect(messages[0].role).toBe('user');
    });

    it('omits system prompt when undefined', () => {
      const request = makeRequest({ systemPrompt: undefined });
      const body = openaiAdapter.buildRequestBody(request, provider);
      const messages = body.messages as Array<{
        role: string;
        content: string;
      }>;

      expect(messages).toHaveLength(1);
    });

    it('includes temperature when defined', () => {
      const body = openaiAdapter.buildRequestBody(
        makeRequest({ temperature: 0.5 }),
        provider,
      );
      expect(body.temperature).toBe(0.5);
    });

    it('omits temperature when undefined', () => {
      const body = openaiAdapter.buildRequestBody(
        makeRequest({ temperature: undefined }),
        provider,
      );
      expect(body.temperature).toBeUndefined();
    });

    it('includes max_tokens when defined', () => {
      const body = openaiAdapter.buildRequestBody(
        makeRequest({ maxTokens: 1024 }),
        provider,
      );
      expect(body.max_tokens).toBe(1024);
    });

    it('omits max_tokens when undefined', () => {
      const body = openaiAdapter.buildRequestBody(
        makeRequest({ maxTokens: undefined }),
        provider,
      );
      expect(body.max_tokens).toBeUndefined();
    });

    it('uses max_completion_tokens for GPT-5 family chat requests', () => {
      const body = openaiAdapter.buildRequestBody(
        makeRequest({ model: 'gpt-5.5', maxTokens: 2048 }),
        provider,
      );

      expect(body.max_completion_tokens).toBe(2048);
      expect(body.max_tokens).toBeUndefined();
    });

    it('uses max_completion_tokens for o-series chat requests', () => {
      const body = openaiAdapter.buildRequestBody(
        makeRequest({ model: 'o3-mini', maxTokens: 2048 }),
        provider,
      );

      expect(body.max_completion_tokens).toBe(2048);
      expect(body.max_tokens).toBeUndefined();
      expect(body.temperature).toBeUndefined();
    });

    it.each(['gpt-6.1-terra', 'gpt-5.6-sol'])(
      'sends sampling for %s only with none reasoning effort',
      (model) => {
        const withNone = openaiAdapter.buildRequestBody(
          makeRequest({ model, effort: 'none', temperature: 0.4, topP: 0.8 }),
          provider,
        );
        expect(withNone.reasoning_effort).toBe('none');
        expect(withNone.temperature).toBe(0.4);
        expect(withNone.top_p).toBe(0.8);

        const withReasoning = openaiAdapter.buildRequestBody(
          makeRequest({ model, effort: 'low', temperature: 0.4, topP: 0.8 }),
          provider,
        );
        expect(withReasoning.temperature).toBeUndefined();
        expect(withReasoning.top_p).toBeUndefined();
      },
    );

    it('omits legacy sampling controls for GPT-5 family chat requests', () => {
      const body = openaiAdapter.buildRequestBody(
        makeRequest({
          model: 'gpt-5.5',
          temperature: 0.7,
          topP: 0.9,
          frequencyPenalty: 0.5,
          presencePenalty: 0.3,
        }),
        provider,
      );

      expect(body.temperature).toBeUndefined();
      expect(body.top_p).toBeUndefined();
      expect(body.frequency_penalty).toBeUndefined();
      expect(body.presence_penalty).toBeUndefined();
    });

    it('preserves legacy controls for non-GPT-5 chat requests', () => {
      const body = openaiAdapter.buildRequestBody(
        makeRequest({
          model: 'gpt-4.1',
          temperature: 0.7,
          topP: 0.9,
          frequencyPenalty: 0.5,
          presencePenalty: 0.3,
          maxTokens: 2048,
        }),
        provider,
      );

      expect(body.temperature).toBe(0.7);
      expect(body.top_p).toBe(0.9);
      expect(body.frequency_penalty).toBe(0.5);
      expect(body.presence_penalty).toBe(0.3);
      expect(body.max_tokens).toBe(2048);
    });

    it('includes stream_options when streaming', () => {
      const body = openaiAdapter.buildRequestBody(
        makeRequest({ stream: true }),
        provider,
      );
      expect(body.stream).toBe(true);
      expect(body.stream_options).toEqual({ include_usage: true });
    });

    it('handles messages with attachments', () => {
      const request = makeRequest({
        messages: [
          makeMessage({
            content: 'Look at this',
            attachments: [
              {
                id: 'a1',
                filename: 'doc.pdf',
                mimeType: 'application/pdf',
                data: 'data:application/pdf;base64,abc',
              },
            ],
          }),
        ],
      });
      const body = openaiAdapter.buildRequestBody(request, provider);
      const messages = body.messages as Array<{
        role: string;
        content: unknown;
      }>;

      expect(messages[0].content).toEqual([
        { type: 'text', text: 'Look at this' },
        {
          type: 'file',
          file: {
            filename: 'doc.pdf',
            file_data: 'data:application/pdf;base64,abc',
          },
        },
      ]);
    });

    it('uses image_url block for image attachments', () => {
      const request = makeRequest({
        messages: [
          makeMessage({
            content: 'Describe this',
            attachments: [
              {
                id: 'a1',
                filename: 'photo.png',
                mimeType: 'image/png',
                data: 'data:image/png;base64,abc',
              },
            ],
          }),
        ],
      });
      const body = openaiAdapter.buildRequestBody(request, provider);
      const messages = body.messages as Array<{
        role: string;
        content: unknown;
      }>;

      expect(messages[0].content).toEqual([
        { type: 'text', text: 'Describe this' },
        {
          type: 'image_url',
          image_url: { url: 'data:image/png;base64,abc' },
        },
      ]);
    });

    it('uses image_url for URL-based image attachments', () => {
      const request = makeRequest({
        messages: [
          makeMessage({
            content: 'What is this?',
            attachments: [
              {
                id: 'a1',
                filename: 'photo.jpg',
                mimeType: 'image/jpeg',
                data: 'https://example.com/photo.jpg',
              },
            ],
          }),
        ],
      });
      const body = openaiAdapter.buildRequestBody(request, provider);
      const messages = body.messages as Array<{
        role: string;
        content: unknown;
      }>;

      expect(messages[0].content).toEqual([
        { type: 'text', text: 'What is this?' },
        {
          type: 'image_url',
          image_url: { url: 'https://example.com/photo.jpg' },
        },
      ]);
    });

    it('mixes image and file attachments correctly', () => {
      const request = makeRequest({
        messages: [
          makeMessage({
            content: 'Review both',
            attachments: [
              {
                id: 'a1',
                filename: 'photo.png',
                mimeType: 'image/png',
                data: 'data:image/png;base64,img',
              },
              {
                id: 'a2',
                filename: 'doc.pdf',
                mimeType: 'application/pdf',
                data: 'data:application/pdf;base64,pdf',
              },
            ],
          }),
        ],
      });
      const body = openaiAdapter.buildRequestBody(request, provider);
      const messages = body.messages as Array<{
        role: string;
        content: unknown[];
      }>;

      expect(messages[0].content).toEqual([
        { type: 'text', text: 'Review both' },
        { type: 'image_url', image_url: { url: 'data:image/png;base64,img' } },
        {
          type: 'file',
          file: {
            filename: 'doc.pdf',
            file_data: 'data:application/pdf;base64,pdf',
          },
        },
      ]);
    });

    it('handles attachment with empty content', () => {
      const request = makeRequest({
        messages: [
          makeMessage({
            content: '',
            attachments: [
              {
                id: 'a1',
                filename: 'doc.pdf',
                mimeType: 'application/pdf',
                data: 'data:...',
              },
            ],
          }),
        ],
      });
      const body = openaiAdapter.buildRequestBody(request, provider);
      const messages = body.messages as Array<{
        role: string;
        content: unknown[];
      }>;

      // Only the file entry, no text entry
      expect(messages[0].content).toEqual([
        { type: 'file', file: { filename: 'doc.pdf', file_data: 'data:...' } },
      ]);
    });
  });

  describe('buildRequestHeaders', () => {
    it('sets bearer auth header', () => {
      const provider = makeProvider({
        auth: { type: 'bearer' },
        apiKey: 'sk-123',
      });
      const headers = openaiAdapter.buildRequestHeaders(provider);

      expect(headers['Authorization']).toBe('Bearer sk-123');
      expect(headers['Content-Type']).toBe('application/json');
    });

    it('sets api-key-header with default header name', () => {
      const provider = makeProvider({
        auth: { type: 'api-key-header' },
        apiKey: 'key-456',
      });
      const headers = openaiAdapter.buildRequestHeaders(provider);

      expect(headers['x-api-key']).toBe('key-456');
      expect(headers['Authorization']).toBeUndefined();
    });

    it('sets api-key-header with custom header name', () => {
      const provider = makeProvider({
        auth: { type: 'api-key-header', headerName: 'X-Custom-Key' },
        apiKey: 'key-789',
      });
      const headers = openaiAdapter.buildRequestHeaders(provider);

      expect(headers['X-Custom-Key']).toBe('key-789');
      expect(headers['x-api-key']).toBeUndefined();
    });

    it('sets no auth header for type none', () => {
      const provider = makeProvider({ auth: { type: 'none' } });
      const headers = openaiAdapter.buildRequestHeaders(provider);

      expect(headers['Authorization']).toBeUndefined();
      expect(headers['x-api-key']).toBeUndefined();
      expect(headers['Content-Type']).toBe('application/json');
    });

    it('merges custom headers', () => {
      const provider = makeProvider({
        auth: { type: 'bearer' },
        apiKey: 'sk-123',
      });
      const headers = openaiAdapter.buildRequestHeaders(provider, {
        'X-Custom': 'value',
      });

      expect(headers['X-Custom']).toBe('value');
      expect(headers['Authorization']).toBe('Bearer sk-123');
    });

    it('custom headers can override defaults', () => {
      const provider = makeProvider({
        auth: { type: 'bearer' },
        apiKey: 'sk-123',
      });
      const headers = openaiAdapter.buildRequestHeaders(provider, {
        'Content-Type': 'text/plain',
      });

      expect(headers['Content-Type']).toBe('text/plain');
    });
  });

  describe('buildRequestUrl', () => {
    it('constructs URL from baseUrl and endpoint', () => {
      const provider = makeProvider({
        baseUrl: 'https://api.test.com/v1',
        endpoints: { chat: '/chat/completions' },
      });
      expect(openaiAdapter.buildRequestUrl(provider)).toBe(
        'https://api.test.com/v1/chat/completions',
      );
    });

    it('strips trailing slash from baseUrl', () => {
      const provider = makeProvider({ baseUrl: 'https://api.test.com/v1/' });
      expect(openaiAdapter.buildRequestUrl(provider)).toBe(
        'https://api.test.com/v1/chat/completions',
      );
    });

    it('adds query-param auth', () => {
      const provider = makeProvider({
        auth: { type: 'query-param' },
        apiKey: 'my-key',
      });
      const url = openaiAdapter.buildRequestUrl(provider);
      expect(url).toBe('https://api.test.com/v1/chat/completions?key=my-key');
    });

    it('uses & separator when URL already has query params', () => {
      const provider = makeProvider({
        auth: { type: 'query-param' },
        apiKey: 'my-key',
        endpoints: { chat: '/chat/completions?version=2' },
      });
      const url = openaiAdapter.buildRequestUrl(provider);
      expect(url).toContain('&key=my-key');
    });

    it('encodes special characters in query-param key', () => {
      const provider = makeProvider({
        auth: { type: 'query-param' },
        apiKey: 'key with spaces&stuff',
      });
      const url = openaiAdapter.buildRequestUrl(provider);
      expect(url).toContain('key=key%20with%20spaces%26stuff');
    });

    it('skips query-param when apiKey is empty', () => {
      const provider = makeProvider({
        auth: { type: 'query-param' },
        apiKey: '',
      });
      const url = openaiAdapter.buildRequestUrl(provider);
      expect(url).toBe('https://api.test.com/v1/chat/completions');
    });
  });

  describe('parseResponse', () => {
    it('parses standard OpenAI response', () => {
      const raw = makeOpenAIResponse();
      const result = openaiAdapter.parseResponse(raw);

      expect(result).toEqual({
        id: 'chatcmpl-123',
        model: 'gpt-4',
        content: 'Hello there!',
        role: 'assistant',
        finishReason: 'stop',
        usage: { promptTokens: 10, completionTokens: 5, totalTokens: 15 },
      });
    });

    it('returns null usage when missing', () => {
      const raw = makeOpenAIResponse({ usage: undefined });
      const result = openaiAdapter.parseResponse(raw);
      expect(result.usage).toBeNull();
    });

    it('handles missing choices', () => {
      const raw = makeOpenAIResponse({ choices: undefined });
      const result = openaiAdapter.parseResponse(raw);
      expect(result.content).toBe('');
      expect(result.finishReason).toBeNull();
    });

    it('handles empty choices array', () => {
      const raw = makeOpenAIResponse({ choices: [] });
      const result = openaiAdapter.parseResponse(raw);
      expect(result.content).toBe('');
      expect(result.finishReason).toBeNull();
    });

    it('surfaces refusal text when content is null', () => {
      const raw = makeOpenAIResponse({
        choices: [
          {
            message: {
              role: 'assistant',
              content: null,
              refusal: 'I cannot help with that.',
            },
            finish_reason: 'stop',
          },
        ],
      });
      expect(openaiAdapter.parseResponse(raw).content).toBe(
        'I cannot help with that.',
      );
    });

    it('defaults id and model to empty string when missing', () => {
      const result = openaiAdapter.parseResponse({});
      expect(result.id).toBe('');
      expect(result.model).toBe('');
    });
  });

  describe('parseStreamChunk', () => {
    it('returns null for [DONE]', () => {
      expect(openaiAdapter.parseStreamChunk('[DONE]')).toBeNull();
    });

    it('parses valid chunk with content', () => {
      const data = JSON.stringify({
        id: 'chatcmpl-123',
        model: 'gpt-4',
        choices: [{ delta: { content: 'Hello' }, finish_reason: null }],
      });
      const result = openaiAdapter.parseStreamChunk(data);

      expect(result).toEqual({
        content: 'Hello',
        finishReason: null,
        model: 'gpt-4',
        id: 'chatcmpl-123',
        usage: undefined,
      });
    });

    it('parses chunk with finish_reason', () => {
      const data = JSON.stringify({
        id: 'chatcmpl-123',
        model: 'gpt-4',
        choices: [{ delta: {}, finish_reason: 'stop' }],
      });
      const result = openaiAdapter.parseStreamChunk(data);
      expect(result?.finishReason).toBe('stop');
    });

    it('parses chunk with usage data', () => {
      const data = JSON.stringify({
        id: 'chatcmpl-123',
        choices: [],
        usage: { prompt_tokens: 10, completion_tokens: 5, total_tokens: 15 },
      });
      const result = openaiAdapter.parseStreamChunk(data);
      expect(result?.usage).toEqual({
        promptTokens: 10,
        completionTokens: 5,
        totalTokens: 15,
      });
    });

    it('returns null for chunk with no choices and no usage', () => {
      const data = JSON.stringify({ id: 'chatcmpl-123' });
      expect(openaiAdapter.parseStreamChunk(data)).toBeNull();
    });

    it('returns null for invalid JSON', () => {
      expect(openaiAdapter.parseStreamChunk('not-json')).toBeNull();
    });

    it('streams refusal deltas as content', () => {
      const data = JSON.stringify({
        choices: [
          { delta: { content: null, refusal: 'Sorry' }, finish_reason: null },
        ],
      });
      expect(openaiAdapter.parseStreamChunk(data)?.content).toBe('Sorry');
    });

    it('returns empty content when delta.content is undefined', () => {
      const data = JSON.stringify({
        choices: [{ delta: {}, finish_reason: null }],
      });
      const result = openaiAdapter.parseStreamChunk(data);
      expect(result?.content).toBe('');
    });
  });

  describe('parseStreamError', () => {
    it('surfaces a top-level error object message', () => {
      const data = JSON.stringify({
        error: { message: 'context length exceeded', type: 'invalid_request' },
      });
      expect(openaiAdapter.parseStreamError?.(data)).toBe(
        'context length exceeded',
      );
    });

    it('returns null for [DONE] and normal chunks', () => {
      expect(openaiAdapter.parseStreamError?.('[DONE]')).toBeNull();
      expect(
        openaiAdapter.parseStreamError?.(
          JSON.stringify({ choices: [{ delta: { content: 'hi' } }] }),
        ),
      ).toBeNull();
    });

    it('returns null for invalid JSON', () => {
      expect(openaiAdapter.parseStreamError?.('not-json')).toBeNull();
    });
  });
});
