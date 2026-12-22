import type {
  EffortSupport,
  ModelCapabilities,
  ModelCapabilityPattern,
} from './capabilities';

const unsupportedSamplingReason = 'request.reasonUnsupportedSampling' as const;

// OpenAI models that accept `none` effort also accept sampling, but only then.
const openAINoReasoningSamplingParams: Pick<
  ModelCapabilities['params'],
  'temperature' | 'topP'
> = {
  temperature: {
    supported: true,
    min: 0,
    max: 2,
    default: 1,
    requiresEffort: 'none',
  },
  topP: { supported: true, min: 0, max: 1, requiresEffort: 'none' },
};

export const anthropicOpus47PlusCapabilities: ModelCapabilities = {
  streaming: true,
  inputModalities: ['text', 'image', 'pdf'],
  outputModalities: ['text'],
  tokenLimits: {
    context: 1_000_000,
    output: 128_000,
  },
  params: {
    temperature: { supported: false, reason: unsupportedSamplingReason },
    topP: { supported: false, reason: unsupportedSamplingReason },
    topK: { supported: false, reason: unsupportedSamplingReason },
    maxTokens: { supported: true, wireName: 'max_tokens' },
    thinking: { modes: ['adaptive'], defaultMode: 'off' },
    effort: {
      levels: ['low', 'medium', 'high', 'xhigh', 'max'],
      defaultLevel: 'high',
      wireName: 'output_config.effort',
    },
  },
  quirks: [
    'request.quirkSamplingMustOmit',
    'request.quirkAdaptiveThinkingOnly',
  ],
};

export const anthropicAdaptiveCapabilities: ModelCapabilities = {
  ...anthropicOpus47PlusCapabilities,
  params: {
    ...anthropicOpus47PlusCapabilities.params,
    temperature: { supported: false, reason: unsupportedSamplingReason },
    topP: { supported: false, reason: unsupportedSamplingReason },
    topK: { supported: false, reason: unsupportedSamplingReason },
  },
};

export const gpt5FamilyCapabilities: ModelCapabilities = {
  streaming: true,
  inputModalities: ['text', 'image', 'pdf'],
  outputModalities: ['text'],
  tokenLimits: {
    context: 1_050_000,
    output: 128_000,
  },
  params: {
    temperature: {
      supported: false,
      reason: 'request.reasonGpt5UseEffortVerbosity',
    },
    topP: {
      supported: false,
      reason: 'request.reasonGpt5UseEffortVerbosity',
    },
    frequencyPenalty: {
      supported: false,
      reason: 'request.reasonGpt5NoLegacyPenalties',
    },
    presencePenalty: {
      supported: false,
      reason: 'request.reasonGpt5NoLegacyPenalties',
    },
    maxTokens: { supported: true, wireName: 'max_completion_tokens' },
    effort: {
      levels: ['none', 'low', 'medium', 'high', 'xhigh'],
      defaultLevel: 'medium',
      wireName: 'reasoning.effort',
    },
    verbosity: {
      levels: ['low', 'medium', 'high'],
      defaultLevel: 'medium',
      wireName: 'text.verbosity',
    },
  },
  quirks: ['request.quirkResponsesApiRecommended'],
};

// GPT-5.1 and later accept `none` effort, which re-enables sampling.
export const gpt5NoneEffortCapabilities: ModelCapabilities = {
  ...gpt5FamilyCapabilities,
  params: {
    ...gpt5FamilyCapabilities.params,
    ...openAINoReasoningSamplingParams,
  },
};

// https://developers.openai.com/api/docs/guides/latest-model/gpt-5.6
export const gpt56FamilyCapabilities: ModelCapabilities = {
  ...gpt5NoneEffortCapabilities,
  params: {
    ...gpt5NoneEffortCapabilities.params,
    effort: {
      levels: ['none', 'low', 'medium', 'high', 'xhigh', 'max'],
      defaultLevel: 'medium',
      wireName: 'reasoning.effort',
    },
    reasoningMode: {
      levels: ['standard', 'pro'],
      defaultLevel: 'standard',
      wireName: 'reasoning.mode',
    },
  },
};

// https://developers.openai.com/api/docs/guides/latest-model
// Astra and Sol 6.1+ require reasoning; Terra, 6 Sol and Luna accept "none".
export const gpt6FamilyCapabilities: ModelCapabilities = {
  ...gpt56FamilyCapabilities,
  params: {
    ...gpt56FamilyCapabilities.params,
    temperature: { supported: false, reason: unsupportedSamplingReason },
    topP: { supported: false, reason: unsupportedSamplingReason },
    frequencyPenalty: { supported: false },
    presencePenalty: { supported: false },
    effort: {
      levels: ['low', 'medium', 'high', 'xhigh', 'max'],
      defaultLevel: 'medium',
      wireName: 'reasoning.effort',
    },
  },
};

const anthropicDefaultThinkingCapabilities: ModelCapabilities = {
  ...anthropicAdaptiveCapabilities,
  params: {
    ...anthropicAdaptiveCapabilities.params,
    thinking: { modes: ['adaptive'], defaultMode: 'adaptive' },
  },
};

// o-series reasoning models predate `none`/`xhigh` effort and `verbosity`.
export const openAIReasoningChatCapabilities: ModelCapabilities = {
  streaming: true,
  inputModalities: ['text', 'image', 'pdf'],
  outputModalities: ['text'],
  tokenLimits: {
    context: 200_000,
    output: 100_000,
  },
  params: {
    temperature: { supported: false, reason: unsupportedSamplingReason },
    topP: { supported: false, reason: unsupportedSamplingReason },
    frequencyPenalty: { supported: false, reason: unsupportedSamplingReason },
    presencePenalty: { supported: false, reason: unsupportedSamplingReason },
    maxTokens: { supported: true, wireName: 'max_completion_tokens' },
    effort: {
      levels: ['low', 'medium', 'high'],
      defaultLevel: 'medium',
      wireName: 'reasoning.effort',
    },
  },
  quirks: ['request.quirkResponsesApiRecommended'],
};

// The original GPT-5 release accepts `minimal` but not `none`/`xhigh`.
export const gpt5OriginalCapabilities: ModelCapabilities = {
  ...gpt5FamilyCapabilities,
  params: {
    ...gpt5FamilyCapabilities.params,
    effort: {
      levels: ['minimal', 'low', 'medium', 'high'],
      defaultLevel: 'medium',
      wireName: 'reasoning.effort',
    },
  },
};

export const gpt5ProCapabilities: ModelCapabilities = {
  ...gpt5FamilyCapabilities,
  params: {
    ...gpt5FamilyCapabilities.params,
    effort: {
      levels: ['high'],
      defaultLevel: 'high',
      wireName: 'reasoning.effort',
    },
  },
};

export const gpt51Capabilities: ModelCapabilities = {
  ...gpt5NoneEffortCapabilities,
  params: {
    ...gpt5NoneEffortCapabilities.params,
    effort: {
      levels: ['none', 'low', 'medium', 'high'],
      defaultLevel: 'medium',
      wireName: 'reasoning.effort',
    },
  },
};

// GPT-5.2 Pro and later Pro snapshots: medium, high (default) and xhigh.
export const gpt5xProCapabilities: ModelCapabilities = {
  ...gpt5FamilyCapabilities,
  params: {
    ...gpt5FamilyCapabilities.params,
    effort: {
      levels: ['medium', 'high', 'xhigh'],
      defaultLevel: 'high',
      wireName: 'reasoning.effort',
    },
  },
};

export const gpt55ProCapabilities: ModelCapabilities = {
  ...gpt5xProCapabilities,
  streaming: false,
  quirks: [
    ...(gpt5xProCapabilities.quirks ?? []),
    'request.quirkGpt55ProNoStreaming',
  ],
};

export const geminiDefaultCapabilities: ModelCapabilities = {
  streaming: true,
  inputModalities: ['text', 'image', 'pdf', 'audio', 'video'],
  outputModalities: ['text'],
  params: {
    temperature: { supported: true, min: 0, max: 2, default: 1 },
    topP: { supported: true, min: 0, max: 1 },
    topK: { supported: true, min: 0 },
    frequencyPenalty: { supported: true, min: 0, max: 2 },
    presencePenalty: { supported: true, min: 0, max: 2 },
    maxTokens: { supported: true, wireName: 'maxOutputTokens' },
    thinking: { modes: ['enabled'], defaultMode: 'off' },
  },
};

export const gemini3Capabilities: ModelCapabilities = {
  ...geminiDefaultCapabilities,
  params: {
    ...geminiDefaultCapabilities.params,
    thinking: { modes: ['adaptive'], defaultMode: 'adaptive' },
    // `high` matches the API default when no thinking level is sent.
    effort: {
      levels: ['minimal', 'low', 'medium', 'high'],
      defaultLevel: 'high',
      wireName: 'generationConfig.thinkingConfig.thinkingLevel',
    },
  },
};

function withEffort(
  base: ModelCapabilities,
  effort: EffortSupport,
): ModelCapabilities {
  return { ...base, params: { ...base.params, effort } };
}

function withoutReasoningMode(base: ModelCapabilities): ModelCapabilities {
  const params = { ...base.params };
  delete params.reasoningMode;
  return { ...base, params };
}

const ANTHROPIC_5_EFFORT_LEVELS = ['low', 'medium', 'high', 'xhigh', 'max'];

// https://ai.google.dev/gemini-api/docs/thinking#thinking-levels
const geminiThinkingLevels = (levels: string[], defaultLevel: string) =>
  withEffort(gemini3Capabilities, {
    levels,
    defaultLevel,
    wireName: 'generationConfig.thinkingConfig.thinkingLevel',
  });

export const MODEL_CAPABILITY_OVERRIDES: Record<string, ModelCapabilities> = {
  'gpt-5.5-pro': gpt55ProCapabilities,
  'gpt-5.5-pro-2026-04-23': gpt55ProCapabilities,
};

export const MODEL_CAPABILITY_PATTERNS: ModelCapabilityPattern[] = [
  {
    // Default effort is `medium` for these; other Claude 5 models use `high`.
    pattern:
      /^claude-(?:opus-5-(?:[5-9]|\d{2})|sonnet-5-(?:[6-9]|\d{2})|haiku-(?:[5-9]|\d{2}))(?:-|$)/,
    capabilities: withEffort(anthropicDefaultThinkingCapabilities, {
      levels: ANTHROPIC_5_EFFORT_LEVELS,
      defaultLevel: 'medium',
      wireName: 'output_config.effort',
    }),
  },
  {
    pattern: /^claude-opus-4-(?:[7-9]|\d{2})(?:-|$)/,
    capabilities: anthropicOpus47PlusCapabilities,
  },
  {
    pattern:
      /^claude-(?:opus|sonnet|haiku|fable|mythos)-(?:[5-9]|\d{2})(?:-|$)/,
    capabilities: anthropicDefaultThinkingCapabilities,
  },
  {
    pattern: /^claude-(?:opus|sonnet)-4-6(?:-|$)/,
    capabilities: {
      ...anthropicAdaptiveCapabilities,
      params: {
        ...anthropicAdaptiveCapabilities.params,
        temperature: {
          supported: true,
          min: 0,
          max: 1,
          default: 1,
          disabledWhileThinking: true,
        },
        topP: { supported: true, min: 0, max: 1, disabledWhileThinking: true },
        topK: { supported: true, min: 0, disabledWhileThinking: true },
        effort: {
          levels: ['low', 'medium', 'high', 'max'],
          defaultLevel: 'high',
          wireName: 'output_config.effort',
        },
      },
    },
  },
  {
    // GPT-6.3 Astra does not support `reasoning.mode: "pro"`.
    pattern: /^gpt-6\.3-astra(?:-|$)/,
    capabilities: withoutReasoningMode(gpt6FamilyCapabilities),
  },
  {
    pattern: /^gpt-6(?:-sol|(?:\.\d+)?-(?:luna|terra))(?:-|$)/,
    capabilities: withEffort(
      {
        ...gpt6FamilyCapabilities,
        params: {
          ...gpt6FamilyCapabilities.params,
          ...openAINoReasoningSamplingParams,
        },
      },
      {
        levels: ['none', 'low', 'medium', 'high', 'xhigh', 'max'],
        defaultLevel: 'medium',
        wireName: 'reasoning.effort',
      },
    ),
  },
  {
    pattern: /^gpt-6(?:\.|-|$)/,
    capabilities: gpt6FamilyCapabilities,
  },
  {
    pattern: /^gpt-5\.5-pro(?:-|$)/,
    capabilities: gpt55ProCapabilities,
  },
  {
    pattern: /^gpt-5\.\d+-pro(?:-|$)/,
    capabilities: gpt5xProCapabilities,
  },
  {
    pattern: /^gpt-5\.6(?:-|$)/,
    capabilities: gpt56FamilyCapabilities,
  },
  {
    pattern: /^gpt-5-pro(?:-|$)/,
    capabilities: gpt5ProCapabilities,
  },
  {
    pattern: /^gpt-5(?:-(?:mini|nano))?(?:-\d{4}-\d{2}-\d{2})?$/,
    capabilities: gpt5OriginalCapabilities,
  },
  {
    pattern: /^gpt-5\.1(?!-codex-max)(?:-|$)/,
    capabilities: gpt51Capabilities,
  },
  {
    pattern: /^gpt-5(?:\.|-|$)/,
    capabilities: gpt5NoneEffortCapabilities,
  },
  {
    pattern: /^o\d(?:-|$)/,
    capabilities: openAIReasoningChatCapabilities,
  },
  {
    pattern: /^gemini-helium(?:-|$)/,
    capabilities: geminiThinkingLevels(
      ['minimal', 'low', 'medium', 'high', 'xhigh'],
      'high',
    ),
  },
  {
    pattern: /^gemini-4-carbon(?:-|$)/,
    capabilities: geminiThinkingLevels(['low', 'medium', 'high'], 'medium'),
  },
  {
    pattern: /^gemini-(?:[4-9]|\d{2,})(?:[.-]|$)/,
    capabilities: geminiThinkingLevels(
      ['low', 'medium', 'high', 'xhigh'],
      'high',
    ),
  },
  {
    pattern: /^gemini-(?:3\.1-pro|pro-latest)(?:-|$)/,
    capabilities: geminiThinkingLevels(['low', 'medium', 'high'], 'high'),
  },
  {
    pattern: /^gemini-3-pro(?:-|$)/,
    capabilities: geminiThinkingLevels(['low', 'high'], 'high'),
  },
  {
    pattern: /^gemini-3\.\d+-flash-lite-image(?:-|$)/,
    capabilities: geminiThinkingLevels(['minimal', 'high'], 'minimal'),
  },
  {
    pattern: /^gemini-(?:3\.\d+-flash-lite|flash-lite-latest)(?:-|$)/,
    capabilities: geminiThinkingLevels(
      ['minimal', 'low', 'medium', 'high'],
      'minimal',
    ),
  },
  {
    pattern: /^gemini-(?:3\.8-flash|flash-latest)(?:-|$)/,
    capabilities: geminiThinkingLevels(['low', 'medium', 'high'], 'medium'),
  },
  {
    pattern: /^gemini-3\.6-flash(?:-|$)/,
    capabilities: geminiThinkingLevels(
      ['minimal', 'low', 'medium', 'high'],
      'medium',
    ),
  },
  {
    pattern: /^gemini-nano-banana(?:-|$)/,
    capabilities: geminiThinkingLevels(['minimal', 'medium', 'high'], 'medium'),
  },
  {
    // Gemini 3+ and unversioned codenames/aliases use thinking levels.
    pattern: /^gemini-(?:(?:3|\d{2,})(?:[.-]|$)|[a-z])/,
    capabilities: gemini3Capabilities,
  },
  {
    pattern: /^gemini-/,
    capabilities: geminiDefaultCapabilities,
  },
];
