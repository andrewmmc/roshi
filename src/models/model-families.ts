/**
 * Model-family predicates shared by provider adapters and code generators.
 *
 * Keeping these in one place prevents the generated snippets in
 * `src/services/codegen/` from drifting away from the request bodies actually
 * sent by `src/adapters/`.
 */

import type { NormalizedRequest } from '@/types/normalized';
import { resolveProviderProtocol, type ProviderConfig } from '@/types/provider';

const ANTHROPIC_NEXT_GEN =
  /^claude-(?:opus|sonnet|haiku|fable|mythos)-(?:[5-9]|\d{2})(?:-|$)/;

export const ANTHROPIC_DEFAULT_MAX_TOKENS = 4096;
export const ANTHROPIC_ADAPTIVE_DEFAULT_MAX_TOKENS = 16384;

function anthropicOpus4Minor(model: string): number | null {
  const match = model.match(/^claude-opus-4-(\d{1,2})(?:-|$)/);
  return match ? parseInt(match[1], 10) : null;
}

/**
 * Models that only support adaptive thinking (`{ type: "adaptive" }`);
 * manual extended-thinking budgets were removed for these families.
 */
export function usesAnthropicAdaptiveThinking(model: string): boolean {
  const opus4 = anthropicOpus4Minor(model);
  if (opus4 !== null) return opus4 >= 6;
  if (/^claude-sonnet-4-6(?:-|$)/.test(model)) return true;
  return ANTHROPIC_NEXT_GEN.test(model);
}

/**
 * Default `max_tokens` fallback when the user leaves Max Tokens unset.
 * Adaptive/always-on thinking models share `max_tokens` between thinking and
 * visible text, so a larger fallback prevents thinking from starving output.
 */
export function getAnthropicDefaultMaxTokens(model: string): number {
  return usesAnthropicAdaptiveThinking(model)
    ? ANTHROPIC_ADAPTIVE_DEFAULT_MAX_TOKENS
    : ANTHROPIC_DEFAULT_MAX_TOKENS;
}

/**
 * Models that reject legacy sampling parameters (temperature, top_p, top_k)
 * with a 400 error when non-default values are sent.
 */
export function anthropicRejectsSamplingParams(model: string): boolean {
  const opus4 = anthropicOpus4Minor(model);
  if (opus4 !== null) return opus4 >= 7;
  return ANTHROPIC_NEXT_GEN.test(model);
}

/**
 * Normalize OpenRouter/gateway vendor prefixes (`openai/`, `anthropic/`,
 * `google/`, leading `~`), routing suffixes (`:free`, `:tee`), and dotted
 * Claude version aliases (`claude-opus-5.5` -> `claude-opus-5-5`) so
 * capability lookup matches canonical model patterns.
 */
export function normalizeModelIdForCapabilities(modelId: string): string {
  let normalized = modelId.trim();
  normalized = normalized.replace(/:(?:free|tee)$/i, '');
  normalized = normalized.replace(/^~/, '');
  normalized = normalized.replace(/^(?:openai|anthropic|google)\//i, '');
  normalized = normalized.replace(/^~/, '');
  normalized = normalized.replace(
    /^(claude-(?:opus|sonnet|haiku|fable|mythos)-\d+)\.(\d+)(?=-|$)/,
    '$1-$2',
  );
  return normalized;
}

export function isOpenAIBaseUrl(baseUrl: string): boolean {
  try {
    return new URL(baseUrl).hostname.toLowerCase() === 'api.openai.com';
  } catch {
    return false;
  }
}

export function isOpenRouterBaseUrl(baseUrl: string): boolean {
  try {
    const host = new URL(baseUrl).hostname.toLowerCase();
    return host === 'openrouter.ai' || host.endsWith('.openrouter.ai');
  } catch {
    return false;
  }
}

export function isOpenRouterProvider(provider: ProviderConfig): boolean {
  if (provider.type !== 'openai-compatible') return false;
  return (
    isOpenRouterBaseUrl(provider.baseUrl) ||
    provider.name.trim().toLowerCase() === 'openrouter'
  );
}

export function isOpenAIGpt5Family(model: string): boolean {
  return /^gpt-5(?:\.|-|$)/.test(model);
}

export function isOpenAIGpt6Family(model: string): boolean {
  return /^gpt-6(?:\.|-|$)/.test(model);
}

/** OpenAI models that are only served by the Responses API. */
function isOpenAIResponsesOnlyModel(model: string): boolean {
  return (
    /^o\d+-pro(?:-|$)/.test(model) ||
    /^o\d+(?:-mini)?-deep-research(?:-|$)/.test(model) ||
    /^codex-/.test(model) ||
    /^computer-use-preview(?:-|$)/.test(model)
  );
}

export function prefersOpenAIResponses(model: string): boolean {
  return (
    isOpenAIGpt5Family(model) ||
    isOpenAIGpt6Family(model) ||
    isOpenAIResponsesOnlyModel(model)
  );
}

/**
 * Whether a request is sent over the OpenAI Responses API, either because the
 * provider is configured for it or because an OpenAI provider (identified by
 * `api.openai.com` base URL or `openai-chat-completions` protocol) serves the
 * model best (or only) there.
 */
export function usesOpenAIResponsesApi(
  provider: ProviderConfig,
  model: string,
): boolean {
  const protocol = resolveProviderProtocol(provider);
  if (protocol === 'openai-responses') return true;
  if (provider.type !== 'openai-compatible') return false;
  if (!prefersOpenAIResponses(model)) return false;
  return (
    protocol === 'openai-chat-completions' || isOpenAIBaseUrl(provider.baseUrl)
  );
}

export function supportsOpenAINonReasoningSampling(
  model: string,
  effort: string | undefined,
): boolean {
  if (effort !== 'none') return false;
  return (
    /^gpt-6(?:\.1-terra|-(?:sol|luna))(?:-|$)/.test(model) ||
    /^gpt-5\.[2456](?!-pro(?:-|$))(?:-|$)/.test(model)
  );
}

/**
 * Reasoning models on the Chat Completions API: they require
 * `max_completion_tokens`; sampling support depends on the model and effort.
 */
export function isOpenAIReasoningModel(model: string): boolean {
  return prefersOpenAIResponses(model) || /^o\d(?:-|$)/.test(model);
}

/**
 * Gemini 3+, 4+, Helium, and `-latest` aliases replaced `thinkingBudget` with
 * the discrete `thinkingLevel`.
 */
export function usesGeminiThinkingLevel(model: string): boolean {
  return (
    /^gemini-(?:[3-9]|\d{2,})(?:[.-]|$)/.test(model) ||
    /^gemini-helium(?:-|$)/.test(model) ||
    /^gemini-(?:flash|flash-lite|pro)-latest$/.test(model)
  );
}

export type GeminiThinkingConfig =
  { thinkingLevel: string } | { thinkingBudget: number };

/**
 * Gemini `thinkingLevel` models always think, so the thinking level applies
 * whenever one is selected; Gemini 2.5 budgets only apply when thinking is
 * explicitly enabled.
 */
export function getGeminiThinkingConfig(
  request: Pick<NormalizedRequest, 'model' | 'thinking' | 'effort'>,
): GeminiThinkingConfig | undefined {
  if (usesGeminiThinkingLevel(request.model)) {
    if (request.effort) return { thinkingLevel: request.effort };
    return request.thinking?.enabled ? { thinkingLevel: 'high' } : undefined;
  }
  return request.thinking?.enabled
    ? { thinkingBudget: request.thinking.budgetTokens }
    : undefined;
}
