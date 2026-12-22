import { resolveProviderProtocol, type ProviderConfig } from '@/types/provider';
import { defaultCapabilitiesForProviderType } from './capabilities';
import {
  normalizeModelIdForCapabilities,
  usesOpenAIResponsesApi,
} from './model-families';
import type { ModelCapabilities } from './capabilities';
import {
  MODEL_CAPABILITY_OVERRIDES,
  MODEL_CAPABILITY_PATTERNS,
} from './registry';

function mergeCapabilities(
  base: ModelCapabilities,
  overrides: ProviderConfig['models'][0]['capabilities'] | undefined,
): ModelCapabilities {
  if (!overrides) return base;

  return {
    ...base,
    ...overrides,
    params: {
      ...base.params,
      ...overrides.params,
    },
  };
}

function applyModelMetadata(
  capabilities: ModelCapabilities,
  model: ProviderConfig['models'][0] | undefined,
): ModelCapabilities {
  const overrides = model?.capabilities;
  const merged: ModelCapabilities = overrides
    ? {
        ...capabilities,
        ...(overrides.inputModalities
          ? { inputModalities: overrides.inputModalities }
          : {}),
        ...(overrides.outputModalities
          ? { outputModalities: overrides.outputModalities }
          : {}),
        ...(overrides.tokenLimits
          ? { tokenLimits: overrides.tokenLimits }
          : {}),
        ...(overrides.canonicalModelId
          ? { canonicalModelId: overrides.canonicalModelId }
          : {}),
        streaming: capabilities.streaming,
      }
    : capabilities;
  return model?.supportsStreaming === false
    ? { ...merged, streaming: false }
    : merged;
}

function defaultCapabilitiesForProvider(
  provider: ProviderConfig,
): ModelCapabilities {
  const capabilities = defaultCapabilitiesForProviderType(provider.type);
  if (resolveProviderProtocol(provider) !== 'openai-responses') {
    return capabilities;
  }

  return {
    ...capabilities,
    params: {
      ...capabilities.params,
      frequencyPenalty: {
        supported: false,
        reason: 'request.reasonResponsesNoFrequencyPenalty',
      },
      presencePenalty: {
        supported: false,
        reason: 'request.reasonResponsesNoPresencePenalty',
      },
      maxTokens: { supported: true, wireName: 'max_output_tokens' },
    },
  };
}

function withoutResponsesOnlyParams(
  capabilities: ModelCapabilities,
  provider: ProviderConfig,
  modelId: string,
): ModelCapabilities {
  if (
    (!capabilities.params.reasoningMode && !capabilities.params.verbosity) ||
    usesOpenAIResponsesApi(provider, modelId)
  ) {
    return capabilities;
  }
  const params = { ...capabilities.params };
  delete params.reasoningMode;
  delete params.verbosity;
  return { ...capabilities, params };
}

function findRegisteredCapabilities(id: string): ModelCapabilities | undefined {
  const exact = MODEL_CAPABILITY_OVERRIDES[id];
  if (exact) return exact;

  return MODEL_CAPABILITY_PATTERNS.find(({ pattern }) => pattern.test(id))
    ?.capabilities;
}

export function resolveModelCapabilities(
  provider: ProviderConfig,
  modelId: string,
): ModelCapabilities {
  return withoutResponsesOnlyParams(
    resolveRegisteredCapabilities(provider, modelId),
    provider,
    modelId,
  );
}

function resolveRegisteredCapabilities(
  provider: ProviderConfig,
  modelId: string,
): ModelCapabilities {
  const model = provider.models.find((m) => m.id === modelId);
  const normalizedId = normalizeModelIdForCapabilities(modelId);
  const matched =
    findRegisteredCapabilities(normalizedId) ??
    (model?.capabilities?.canonicalModelId
      ? findRegisteredCapabilities(
          normalizeModelIdForCapabilities(model.capabilities.canonicalModelId),
        )
      : undefined);

  if (matched) return applyModelMetadata(matched, model);

  if (model) {
    return {
      ...mergeCapabilities(
        defaultCapabilitiesForProvider(provider),
        model.capabilities,
      ),
      streaming: model.supportsStreaming,
    };
  }

  return defaultCapabilitiesForProvider(provider);
}
