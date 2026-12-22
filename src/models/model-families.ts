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
 * Models that reject legacy sampling parameters (temperature, top_p, top_k)
 * with a 400 error when non-default values are sent.
 */
export function anthropicRejectsSamplingParams(model: string): boolean {
  const opus4 = anthropicOpus4Minor(model);
  if (opus4 !== null) return opus4 >= 7;
  return ANTHROPIC_NEXT_GEN.test(model);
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
 * provider is configured for it or because first-party OpenAI serves the model
 * best (or only) there.
 */
export function usesOpenAIResponsesApi(
  provider: ProviderConfig,
  model: string,
): boolean {
  if (resolveProviderProtocol(provider) === 'openai-responses') return true;
  return (
    provider.name === 'OpenAI' &&
    provider.type === 'openai-compatible' &&
    prefersOpenAIResponses(model)
  );
}

/**
 * GPT-5.1+ and GPT-6 models accept `temperature`/`top_p` only with
 * `none` reasoning effort; models without `none` reject it upstream.
 */
export function supportsOpenAINonReasoningSampling(
  model: string,
  effort: string | undefined,
): boolean {
  return (
    effort === 'none' &&
    (isOpenAIGpt5Family(model) || isOpenAIGpt6Family(model))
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
 * Gemini 3+ replaced `thinkingBudget` with the discrete `thinkingLevel`.
 * Unversioned IDs (`gemini-helium`, `gemini-flash-latest`) are codenames or
 * aliases for current models.
 */
export function usesGeminiThinkingLevel(model: string): boolean {
  return /^gemini-(?:(?:[3-9]|\d{2,})(?:[.-]|$)|[a-z])/.test(model);
}

export type GeminiThinkingConfig =
  { thinkingLevel: string } | { thinkingBudget: number };

/**
 * Gemini 3+ always thinks, so the thinking level applies whenever one is
 * selected; Gemini 2.5 budgets only apply when thinking is explicitly enabled.
 */
export function getGeminiThinkingConfig(
  request: Pick<NormalizedRequest, 'model' | 'thinking' | 'effort'>,
): GeminiThinkingConfig | undefined {
  if (usesGeminiThinkingLevel(request.model)) {
    if (request.effort !== undefined) return { thinkingLevel: request.effort };
    return request.thinking?.enabled ? { thinkingLevel: 'high' } : undefined;
  }
  return request.thinking?.enabled
    ? { thinkingBudget: request.thinking.budgetTokens }
    : undefined;
}
