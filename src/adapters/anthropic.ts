import type { ProviderAdapter } from './types';
import type { ProviderConfig } from '@/types/provider';
import type {
  MessageAttachment,
  NormalizedRequest,
  NormalizedResponse,
  NormalizedStreamChunk,
} from '@/types/normalized';
import { translateNow } from '@/i18n';
import { isImageMimeType } from '@/utils/mime';
import {
  anthropicRejectsSamplingParams,
  getAnthropicDefaultMaxTokens,
  usesAnthropicAdaptiveThinking,
} from '@/models/model-families';
import {
  buildJsonRequestHeaders,
  extractDataUriBase64,
  extractErrorMessage,
  joinBaseUrlAndEndpoint,
  mapAnthropicUsage,
} from './shared';

const ANTHROPIC_VERSION = '2023-06-01';

function hasAnthropicTextContent(raw: Record<string, unknown>): boolean {
  const content = raw.content;
  if (!Array.isArray(content)) return false;
  return content.some(
    (block) =>
      typeof block === 'object' &&
      block !== null &&
      (block as { type?: unknown }).type === 'text' &&
      typeof (block as { text?: unknown }).text === 'string' &&
      (block as { text: string }).text.length > 0,
  );
}

/**
 * Claude Opus 4.7+ breaking changes:
 * - Sampling parameters (temperature, top_p, top_k) return 400 errors.
 * - Extended thinking budgets (`{type:"enabled", budget_tokens}`) removed;
 *   only adaptive thinking (`{type:"adaptive"}`) is supported.
 * - Effort is controlled via `output_config.effort` instead.
 *
 * @see https://platform.claude.com/docs/en/about-claude/models/whats-new-claude-4-7
 */
function buildAttachmentBlock(att: MessageAttachment): Record<string, unknown> {
  if (isImageMimeType(att.mimeType)) {
    const parsed = extractDataUriBase64(att.data);
    if (parsed) {
      return {
        type: 'image',
        source: {
          type: 'base64',
          media_type: parsed.mediaType,
          data: parsed.data,
        },
      };
    }
    return {
      type: 'image',
      source: { type: 'url', url: att.data },
    };
  }
  const parsed = extractDataUriBase64(att.data);
  if (parsed) {
    return {
      type: 'document',
      source: {
        type: 'base64',
        media_type: parsed.mediaType,
        data: parsed.data,
      },
    };
  }
  return {
    type: 'document',
    source: { type: 'url', url: att.data },
  };
}

export const anthropicAdapter: ProviderAdapter = {
  buildRequestBody(request: NormalizedRequest): Record<string, unknown> {
    const body: Record<string, unknown> = {
      model: request.model,
      max_tokens:
        request.maxTokens ?? getAnthropicDefaultMaxTokens(request.model),
      messages: request.messages.map((m) => {
        if (m.attachments && m.attachments.length > 0) {
          const content: Record<string, unknown>[] = [];
          if (m.content) {
            content.push({ type: 'text', text: m.content });
          }
          for (const att of m.attachments) {
            content.push(buildAttachmentBlock(att));
          }
          return { role: m.role, content };
        }
        return { role: m.role, content: m.content };
      }),
      stream: request.stream,
    };

    if (request.systemPrompt) {
      body.system = request.systemPrompt;
    }

    const adaptiveThinking = usesAnthropicAdaptiveThinking(request.model);
    const rejectsSampling = anthropicRejectsSamplingParams(request.model);

    // Opus 4.7+ removed support for sampling parameters (temperature,
    // top_p, top_k); sending non-default values returns a 400 error.
    if (!rejectsSampling && !request.thinking?.enabled) {
      if (request.temperature !== undefined && request.topP !== undefined) {
        // Anthropic does not allow both temperature and top_p;
        // when both are set, send only temperature.
        body.temperature = Math.min(request.temperature, 1);
      } else {
        if (request.temperature !== undefined)
          body.temperature = Math.min(request.temperature, 1);
        if (request.topP !== undefined) body.top_p = request.topP;
      }
      if (request.topK !== undefined && request.topK > 0)
        body.top_k = request.topK;
    }

    if (request.thinking?.enabled) {
      if (adaptiveThinking) {
        // Opus 4.7+ only supports adaptive thinking; extended thinking
        // budgets (`{type:"enabled", budget_tokens}`) were removed.
        // Effort is set via output_config (defaults to "high").
        body.thinking = { type: 'adaptive' };
      } else {
        body.thinking = {
          type: 'enabled',
          budget_tokens: request.thinking.budgetTokens,
        };
      }
    }
    if (request.effort !== undefined) {
      body.output_config = { effort: request.effort };
    }

    return body;
  },

  buildRequestHeaders(
    provider: ProviderConfig,
    customHeaders?: Record<string, string>,
  ): Record<string, string> {
    return buildJsonRequestHeaders(provider, customHeaders, 'x-api-key', {
      'anthropic-version': ANTHROPIC_VERSION,
    });
  },

  buildRequestUrl(provider: ProviderConfig): string {
    return joinBaseUrlAndEndpoint(provider.baseUrl, provider.endpoints.chat);
  },

  parseResponseError(raw: Record<string, unknown>): string | null {
    const stopReason = raw.stop_reason;
    if (stopReason === 'refusal') {
      return translateNow('response.generationStopped', {
        reason: stopReason,
      });
    }
    if (stopReason === 'max_tokens' && !hasAnthropicTextContent(raw)) {
      return translateNow('response.generationStopped', {
        reason: stopReason,
      });
    }
    return null;
  },

  parseResponse(raw: Record<string, unknown>): NormalizedResponse {
    const data = raw as {
      id?: string;
      model?: string;
      content?: { type: string; text?: string }[];
      stop_reason?: string;
      usage?: {
        input_tokens: number;
        output_tokens: number;
      };
    };

    const textBlocks = data.content?.filter((b) => b.type === 'text') ?? [];
    const content = textBlocks.map((b) => b.text ?? '').join('');

    return {
      id: data.id || '',
      model: data.model || '',
      content,
      role: 'assistant',
      finishReason: data.stop_reason || null,
      usage: mapAnthropicUsage(data.usage),
    };
  },

  parseStreamChunk(data: string): NormalizedStreamChunk | null {
    try {
      const parsed = JSON.parse(data) as {
        type: string;
        index?: number;
        message?: {
          id?: string;
          model?: string;
          usage?: { input_tokens: number; output_tokens: number };
        };
        delta?: {
          type?: string;
          text?: string;
          stop_reason?: string;
        };
        usage?: { input_tokens: number; output_tokens: number };
      };

      switch (parsed.type) {
        case 'message_start':
          return {
            content: '',
            finishReason: null,
            model: parsed.message?.model,
            id: parsed.message?.id,
            usage: parsed.message?.usage
              ? mapAnthropicUsage(parsed.message.usage)
              : undefined,
          };

        case 'content_block_delta':
          if (parsed.delta?.type === 'text_delta') {
            return {
              content: parsed.delta.text ?? '',
              finishReason: null,
            };
          }
          if (parsed.delta?.type === 'thinking_delta') {
            return {
              content: '',
              finishReason: null,
            };
          }
          return null;

        case 'message_delta':
          return {
            content: '',
            finishReason: parsed.delta?.stop_reason || null,
            usage: parsed.usage ? mapAnthropicUsage(parsed.usage) : undefined,
          };

        default:
          return null;
      }
    } catch {
      return null;
    }
  },

  parseStreamError(data: string): string | null {
    try {
      const parsed = JSON.parse(data) as { type?: string; error?: unknown };
      if (parsed?.type === 'error') {
        return extractErrorMessage(parsed.error, 'Anthropic stream error');
      }
    } catch {
      // Not JSON; nothing to surface.
    }
    return null;
  },
};
