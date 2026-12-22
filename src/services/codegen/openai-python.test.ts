import { openaiPythonGenerator } from './openai-python';
import {
  makeCodeGenParams,
  makeProvider,
  makeMessage,
  makeRequest,
} from '@/__tests__/fixtures';

describe('openaiPythonGenerator', () => {
  it('has correct label and language', () => {
    expect(openaiPythonGenerator.label).toBe('Python');
    expect(openaiPythonGenerator.language).toBe('python');
  });

  describe('generate', () => {
    it('omits Responses-only verbosity on Chat Completions', () => {
      const code = openaiPythonGenerator.generate(
        makeCodeGenParams({
          model: 'gpt-5.5',
          effort: 'low',
          verbosity: 'high',
        }),
      );
      expect(code).toContain('client.chat.completions.create(');
      expect(code).toContain('reasoning_effort="low"');
      expect(code).not.toContain('verbosity');
    });

    it('emits unified reasoning effort via extra_body for OpenRouter requests', () => {
      const code = openaiPythonGenerator.generate(
        makeCodeGenParams({
          provider: makeProvider({
            name: 'OpenRouter',
            baseUrl: 'https://openrouter.ai/api/v1',
          }),
          model: 'openai/gpt-5.6',
          effort: 'high',
        }),
      );
      expect(code).toContain('client.chat.completions.create(');
      expect(code).toContain('extra_body={"reasoning": {"effort": "high"}},');
      expect(code).not.toContain('reasoning_effort');
    });

    it('generates basic non-streaming code for default OpenAI', () => {
      const params = makeCodeGenParams({
        provider: makeProvider({ baseUrl: 'https://api.openai.com/v1' }),
      });
      const code = openaiPythonGenerator.generate(params);

      expect(code).toContain('from openai import OpenAI');
      expect(code).toContain('client = OpenAI()');
      expect(code).toContain('response = client.chat.completions.create(');
      expect(code).toContain('model="gpt-4"');
      expect(code).not.toContain('base_url=');
      expect(code).not.toContain('stream=True');
      expect(code).not.toContain('import os');
    });

    it('includes base_url for non-default provider', () => {
      const code = openaiPythonGenerator.generate(makeCodeGenParams());
      expect(code).toContain('base_url="https://api.test.com/v1"');
    });

    it('strips trailing slash from base_url', () => {
      const params = makeCodeGenParams({
        provider: makeProvider({ baseUrl: 'https://api.test.com/v1/' }),
      });
      const code = openaiPythonGenerator.generate(params);
      expect(code).toContain('base_url="https://api.test.com/v1"');
    });

    it('includes default_headers for api-key-header auth', () => {
      const params = makeCodeGenParams({
        provider: makeProvider({ auth: { type: 'api-key-header' } }),
      });
      const code = openaiPythonGenerator.generate(params);

      expect(code).toContain('import os');
      expect(code).toContain(
        'default_headers={"x-api-key": os.environ.get("API_KEY")}',
      );
    });

    it('uses custom header name for api-key-header', () => {
      const params = makeCodeGenParams({
        provider: makeProvider({
          auth: { type: 'api-key-header', headerName: 'X-Custom' },
        }),
      });
      const code = openaiPythonGenerator.generate(params);
      expect(code).toContain('"X-Custom"');
    });

    it('includes system prompt as system message', () => {
      const params = makeCodeGenParams({ systemPrompt: 'Be helpful' });
      const code = openaiPythonGenerator.generate(params);
      expect(code).toContain('"role": "system", "content": "Be helpful"');
    });

    it('omits system prompt when empty', () => {
      const params = makeCodeGenParams({ systemPrompt: '' });
      const code = openaiPythonGenerator.generate(params);
      expect(code).not.toContain('"role": "system"');
    });

    it('skips empty messages', () => {
      const params = makeCodeGenParams({
        messages: [
          makeMessage({ content: '' }),
          makeMessage({ content: 'Hi' }),
        ],
      });
      const code = openaiPythonGenerator.generate(params);
      const userMatches = code.match(/"role": "user"/g);
      expect(userMatches).toHaveLength(1);
    });

    it('generates streaming code', () => {
      const params = makeCodeGenParams({ stream: true });
      const code = openaiPythonGenerator.generate(params);

      expect(code).toContain('stream=True');
      expect(code).toContain('for chunk in stream:');
      expect(code).toContain('chunk.choices[0].delta.content');
    });

    it('generates responses code for responses protocol', () => {
      const params = makeCodeGenParams({
        provider: makeProvider({ protocol: 'openai-responses' }),
        request: makeRequest({
          systemPrompt: 'Be concise',
          temperature: undefined,
          maxTokens: 2048,
          topP: undefined,
          effort: 'high',
          reasoningMode: 'pro',
          verbosity: 'low',
        }),
      });
      const code = openaiPythonGenerator.generate(params);

      expect(code).toContain('response = client.responses.create(');
      expect(code).toContain('instructions="Be concise"');
      expect(code).toContain('max_output_tokens=2048');
      expect(code).toContain('input=[');
      expect(code).toContain('reasoning={"effort": "high", "mode": "pro"}');
      expect(code).toContain('text={"verbosity": "low"}');
      expect(code).not.toMatch(/^ {4}verbosity=/m);
      expect(code).toContain('content = response.output_text');
      expect(code).not.toContain('client.chat.completions.create');
      expect(code).not.toContain('temperature=');
    });

    it('includes enabled sampling parameters in responses code', () => {
      const code = openaiPythonGenerator.generate(
        makeCodeGenParams({
          provider: makeProvider({ protocol: 'openai-responses' }),
          temperature: 0.7,
          topP: 0.9,
        }),
      );

      expect(code).toContain('temperature=0.7');
      expect(code).toContain('top_p=0.9');
    });

    it('includes only effort in responses code when verbosity is unset', () => {
      const params = makeCodeGenParams({
        provider: makeProvider({ protocol: 'openai-responses' }),
        effort: 'medium',
        verbosity: undefined,
      });
      const code = openaiPythonGenerator.generate(params);

      expect(code).toContain('reasoning={"effort": "medium"}');
      expect(code).not.toContain('text={"verbosity":');
    });

    it('includes only verbosity in responses code when effort is unset', () => {
      const params = makeCodeGenParams({
        provider: makeProvider({ protocol: 'openai-responses' }),
        effort: undefined,
        verbosity: 'high',
      });
      const code = openaiPythonGenerator.generate(params);

      expect(code).toContain('text={"verbosity": "high"}');
      expect(code).not.toContain('reasoning={"effort":');
    });

    it('generates responses streaming code for OpenAI GPT-5 models', () => {
      const params = makeCodeGenParams({
        provider: makeProvider({
          name: 'OpenAI',
          baseUrl: 'https://api.openai.com/v1',
        }),
        model: 'gpt-5.5',
        stream: true,
      });
      const code = openaiPythonGenerator.generate(params);

      expect(code).toContain('stream = client.responses.create(');
      expect(code).toContain('for event in stream:');
      expect(code).toContain('event.type == "response.output_text.delta"');
      expect(code).not.toContain('client.chat.completions.create');
    });

    it('includes temperature and max_tokens', () => {
      const params = makeCodeGenParams({ temperature: 0.7, maxTokens: 2048 });
      const code = openaiPythonGenerator.generate(params);
      expect(code).toContain('temperature=0.7');
      expect(code).toContain('max_tokens=2048');
    });

    it('uses max_completion_tokens for o-series chat models', () => {
      const params = makeCodeGenParams({
        request: makeRequest({ model: 'o3-mini', maxTokens: 2048 }),
      });
      const code = openaiPythonGenerator.generate(params);

      expect(code).toContain('max_completion_tokens=2048');
      expect(code).not.toContain('max_tokens=2048');
    });

    it('omits legacy sampling parameters for o-series chat models', () => {
      const params = makeCodeGenParams({
        request: makeRequest({
          model: 'o3-mini',
          maxTokens: 2048,
          temperature: 0.7,
          topP: 0.9,
          frequencyPenalty: 0.5,
          presencePenalty: 0.5,
        }),
      });
      const code = openaiPythonGenerator.generate(params);

      expect(code).not.toContain('temperature=');
      expect(code).not.toContain('top_p=');
      expect(code).not.toContain('frequency_penalty=');
      expect(code).not.toContain('presence_penalty=');
      expect(code).toContain('messages=[');
    });

    it('omits disabled optional parameters', () => {
      const params = makeCodeGenParams({
        request: makeRequest({
          temperature: undefined,
          maxTokens: undefined,
          topP: undefined,
          frequencyPenalty: undefined,
          presencePenalty: undefined,
        }),
      });
      const code = openaiPythonGenerator.generate(params);

      expect(code).not.toContain('temperature=');
      expect(code).not.toContain('max_tokens=');
      expect(code).not.toContain('top_p=');
      expect(code).not.toContain('frequency_penalty=');
      expect(code).not.toContain('presence_penalty=');
    });

    it('escapes single-line strings with special chars', () => {
      const params = makeCodeGenParams({
        messages: [makeMessage({ content: 'He said "hello"' })],
      });
      const code = openaiPythonGenerator.generate(params);
      expect(code).toContain('\\"hello\\"');
    });

    it('escapes multiline content', () => {
      const params = makeCodeGenParams({
        messages: [makeMessage({ content: 'line1\nline2' })],
      });
      const code = openaiPythonGenerator.generate(params);
      expect(code).toContain('"line1\\nline2"');
    });
  });
});
