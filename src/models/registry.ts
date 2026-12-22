import type { ModelCapabilities, ModelCapabilityPattern } from './capabilities';

const unsupportedSamplingReason = 'request.reasonUnsupportedSampling' as const;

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

const nonReasoningSamplingParams = {
  temperature: {
    supported: true as const,
    min: 0,
    max: 2,
    default: 1,
    requiresEffort: 'none',
  },
  topP: {
    supported: true as const,
    min: 0,
    max: 1,
    requiresEffort: 'none',
  },
};

export const gpt5NonReasoningSamplingCapabilities: ModelCapabilities = {
  ...gpt5FamilyCapabilities,
  params: {
    ...gpt5FamilyCapabilities.params,
    ...nonReasoningSamplingParams,
  },
};

export const gpt56FamilyCapabilities: ModelCapabilities = {
  ...gpt5NonReasoningSamplingCapabilities,
  params: {
    ...gpt5NonReasoningSamplingCapabilities.params,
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
// Astra and 6.1 Sol require reasoning; 6 Sol, Luna, and 6.1 Terra also accept "none".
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

export const gpt63FamilyCapabilities: ModelCapabilities = {
  ...gpt6FamilyCapabilities,
  params: {
    ...gpt6FamilyCapabilities.params,
    reasoningMode: undefined,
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
  ...gpt5FamilyCapabilities,
  params: {
    ...gpt5FamilyCapabilities.params,
    effort: {
      levels: ['none', 'low', 'medium', 'high'],
      defaultLevel: 'medium',
      wireName: 'reasoning.effort',
    },
  },
};

export const gpt5XProCapabilities: ModelCapabilities = {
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
  ...gpt5XProCapabilities,
  streaming: false,
  quirks: [
    ...(gpt5XProCapabilities.quirks ?? []),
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

function geminiThinkingLevelCapabilities(
  levels: string[],
  defaultLevel: string,
): ModelCapabilities {
  return {
    ...geminiDefaultCapabilities,
    params: {
      ...geminiDefaultCapabilities.params,
      thinking: { modes: ['adaptive'], defaultMode: 'adaptive' },
      effort: {
        levels,
        defaultLevel,
        wireName: 'generationConfig.thinkingConfig.thinkingLevel',
      },
    },
  };
}

export const gemini3Capabilities: ModelCapabilities =
  geminiThinkingLevelCapabilities(['minimal', 'low', 'medium', 'high'], 'high');

export const MODEL_CAPABILITY_OVERRIDES: Record<string, ModelCapabilities> = {
  'gpt-5.5-pro': gpt55ProCapabilities,
  'gpt-5.5-pro-2026-04-23': gpt55ProCapabilities,
};

export const MODEL_CAPABILITY_PATTERNS: ModelCapabilityPattern[] = [
  {
    pattern: /^claude-(?:opus|sonnet|haiku)-5-[56](?:-|$)/,
    capabilities: {
      ...anthropicDefaultThinkingCapabilities,
      params: {
        ...anthropicDefaultThinkingCapabilities.params,
        effort: {
          levels: ['low', 'medium', 'high', 'xhigh', 'max'],
          defaultLevel: 'medium',
          wireName: 'output_config.effort',
        },
      },
    },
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
      quirks: ['request.quirkAdaptiveThinkingOnly'],
    },
  },
  {
    pattern: /^gpt-6\.3(?:\.|-|$)/,
    capabilities: gpt63FamilyCapabilities,
  },
  {
    pattern: /^gpt-6(?:\.1-terra|-(?:sol|luna))(?:-|$)/,
    capabilities: {
      ...gpt6FamilyCapabilities,
      params: {
        ...gpt6FamilyCapabilities.params,
        ...nonReasoningSamplingParams,
        effort: {
          levels: ['none', 'low', 'medium', 'high', 'xhigh', 'max'],
          defaultLevel: 'medium',
          wireName: 'reasoning.effort',
        },
      },
    },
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
    capabilities: gpt5XProCapabilities,
  },
  {
    pattern: /^gpt-5\.6(?!-pro(?:-|$))(?:-|$)/,
    capabilities: gpt56FamilyCapabilities,
  },
  {
    pattern: /^gpt-5\.[245](?!-pro(?:-|$))(?:-|$)/,
    capabilities: gpt5NonReasoningSamplingCapabilities,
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
    capabilities: gpt5FamilyCapabilities,
  },
  {
    pattern: /^o\d(?:-|$)/,
    capabilities: openAIReasoningChatCapabilities,
  },
  {
    pattern: /^gemini-helium(?:-|$)/,
    capabilities: geminiThinkingLevelCapabilities(
      ['minimal', 'low', 'medium', 'high', 'xhigh'],
      'high',
    ),
  },
  {
    pattern: /^gemini-(?:4-carbon|3\.8-flash|flash-latest)(?:-|$)/,
    capabilities: geminiThinkingLevelCapabilities(
      ['low', 'medium', 'high'],
      'medium',
    ),
  },
  {
    pattern: /^gemini-(?:[4-9]|\d{2,})(?:[.-]|$)/,
    capabilities: geminiThinkingLevelCapabilities(
      ['low', 'medium', 'high', 'xhigh'],
      'high',
    ),
  },
  {
    pattern: /^gemini-(?:3\.[15]-flash-lite|flash-lite-latest)(?:-|$)/,
    capabilities: geminiThinkingLevelCapabilities(
      ['minimal', 'low', 'medium', 'high'],
      'minimal',
    ),
  },
  {
    pattern: /^gemini-3\.6-flash(?:-|$)/,
    capabilities: geminiThinkingLevelCapabilities(
      ['minimal', 'low', 'medium', 'high'],
      'medium',
    ),
  },
  {
    pattern: /^gemini-3-flash-preview(?:-|$)/,
    capabilities: gemini3Capabilities,
  },
  {
    pattern: /^gemini-(?:3\.1-pro|pro-latest)(?:-|$)/,
    capabilities: geminiThinkingLevelCapabilities(
      ['low', 'medium', 'high'],
      'high',
    ),
  },
  {
    pattern: /^gemini-3-pro(?:-|$)/,
    capabilities: geminiThinkingLevelCapabilities(['low', 'high'], 'high'),
  },
  {
    pattern: /^gemini-(?:[3-9]|\d{2,})(?:[.-]|$)/,
    capabilities: gemini3Capabilities,
  },
  {
    pattern: /^gemini-/,
    capabilities: geminiDefaultCapabilities,
  },
];
