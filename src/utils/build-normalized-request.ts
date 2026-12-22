import type { NormalizedMessage, NormalizedRequest } from '@/types/normalized';
import type { ProviderConfig, ProviderModel } from '@/types/provider';
import type { ParamEnabledState } from '@/types/optional-params';
import {
  filterRequestByCapabilities,
  type RequestCompatibilityResult,
} from '@/models/compatibility';
import { resolveModelCapabilities } from '@/models/resolver';

export interface ComposerRequestFields {
  messages: NormalizedMessage[];
  systemPrompt: string;
  temperature: number;
  maxTokens: number;
  topP: number;
  topK: number;
  frequencyPenalty: number;
  presencePenalty: number;
  paramEnabled: ParamEnabledState;
  stream: boolean;
  thinkingEnabled: boolean;
  thinkingBudgetTokens: number;
  effort: string;
  reasoningMode: string;
  verbosity: string;
}

export function isSendableMessage(message: NormalizedMessage): boolean {
  return (
    message.content.trim() !== '' || (message.attachments?.length ?? 0) > 0
  );
}

export function filterComposerMessages(
  messages: readonly NormalizedMessage[],
): NormalizedMessage[] {
  return messages.filter(isSendableMessage);
}

function normalizeOptionalParam(value: string): string | undefined {
  const trimmed = value.trim();
  return trimmed ? trimmed : undefined;
}

function resolveOptionalLevel(
  value: string,
  support: { levels: string[]; defaultLevel: string } | undefined,
): string | undefined {
  if (!support) return undefined;
  const normalized = normalizeOptionalParam(value);
  if (!normalized || normalized === support.defaultLevel) return undefined;
  return support.levels.includes(normalized) ? normalized : undefined;
}

export function buildNormalizedRequestFromComposer(
  composer: ComposerRequestFields,
  modelId: string,
  messages: NormalizedMessage[] = filterComposerMessages(composer.messages),
): NormalizedRequest {
  const enabled = composer.paramEnabled;
  return {
    messages,
    model: modelId,
    temperature: enabled.temperature ? composer.temperature : undefined,
    maxTokens: enabled.maxTokens ? composer.maxTokens : undefined,
    topP: enabled.topP ? composer.topP : undefined,
    topK: enabled.topK && composer.topK > 0 ? composer.topK : undefined,
    frequencyPenalty: enabled.frequencyPenalty
      ? composer.frequencyPenalty
      : undefined,
    presencePenalty: enabled.presencePenalty
      ? composer.presencePenalty
      : undefined,
    stream: composer.stream,
    systemPrompt: composer.systemPrompt || undefined,
    effort: normalizeOptionalParam(composer.effort),
    reasoningMode: normalizeOptionalParam(composer.reasoningMode),
    verbosity: normalizeOptionalParam(composer.verbosity),
    thinking: composer.thinkingEnabled
      ? { enabled: true, budgetTokens: composer.thinkingBudgetTokens }
      : undefined,
  };
}

export function buildCompatibleRequestFromComposer({
  composer,
  messages,
  model,
  provider,
  selectedModelId,
  streamOverride,
}: {
  composer: ComposerRequestFields;
  messages: NormalizedMessage[];
  model: ProviderModel | null;
  provider: ProviderConfig;
  selectedModelId: string | null;
  streamOverride?: boolean;
}): RequestCompatibilityResult {
  const modelId = model?.id ?? selectedModelId ?? '';
  const capabilities = resolveModelCapabilities(provider, modelId);
  const request = buildNormalizedRequestFromComposer(
    composer,
    modelId,
    messages,
  );

  request.stream =
    (streamOverride ?? composer.stream) && capabilities.streaming;
  request.effort = resolveOptionalLevel(
    composer.effort,
    capabilities.params.effort,
  );
  request.reasoningMode = resolveOptionalLevel(
    composer.reasoningMode,
    capabilities.params.reasoningMode,
  );
  request.verbosity = resolveOptionalLevel(
    composer.verbosity,
    capabilities.params.verbosity,
  );

  return filterRequestByCapabilities(request, capabilities);
}
