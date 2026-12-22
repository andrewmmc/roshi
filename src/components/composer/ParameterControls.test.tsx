import { fireEvent, render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { ParameterControls } from './ParameterControls';
import { useComposerStore } from '@/stores/composer-store';
import { useProviderStore } from '@/stores/provider-store';
import { makeModel, makeProvider } from '@/__tests__/fixtures';
import { createDefaultParamEnabled } from '@/types/optional-params';

vi.mock('@/components/ui/slider', () => ({
  Slider: ({
    disabled,
    'aria-label': ariaLabel,
  }: {
    disabled?: boolean;
    'aria-label'?: string;
  }) => (
    <div data-testid="slider" aria-label={ariaLabel} aria-disabled={disabled} />
  ),
}));

vi.mock('@/components/ui/select', async () => {
  const mocks = await import('@/__tests__/mock-select');
  return mocks;
});

describe('ParameterControls', () => {
  beforeEach(() => {
    useComposerStore.getState().resetComposer();
    useProviderStore.setState({
      providers: [],
      selectedProviderId: null,
      selectedModelId: null,
      loaded: true,
      seeding: false,
    });
  });

  it('disables unsupported controls for anthropic providers', () => {
    useProviderStore.setState({
      providers: [makeProvider({ id: 'a1', type: 'anthropic' })],
      selectedProviderId: 'a1',
    });

    render(<ParameterControls />);

    expect(screen.getByLabelText('Include Top K')).toBeEnabled();
    expect(screen.getByLabelText('Include Frequency Penalty')).toBeDisabled();
    expect(screen.getByLabelText('Include Presence Penalty')).toBeDisabled();
    expect(screen.getByLabelText('Thinking')).toBeEnabled();
  });

  it('uses model capabilities to disable unsupported GPT-5 controls', () => {
    useProviderStore.setState({
      providers: [
        makeProvider({
          id: 'o1',
          protocol: 'openai-chat-completions',
          baseUrl: 'https://api.openai.com/v1',
          models: [makeModel({ id: 'gpt-5.5' })],
        }),
      ],
      selectedProviderId: 'o1',
      selectedModelId: 'gpt-5.5',
    });

    render(<ParameterControls />);

    expect(screen.getByLabelText('Include Temperature')).toBeDisabled();
    expect(screen.getByLabelText('Include Temperature')).toHaveAttribute(
      'title',
      'Set Effort to None to use sampling parameters on this model.',
    );
    expect(screen.getByLabelText('Include Top P')).toBeDisabled();
    expect(screen.getByLabelText('Include Frequency Penalty')).toBeDisabled();
    expect(screen.getByLabelText('Include Presence Penalty')).toBeDisabled();
    expect(screen.getByLabelText('Include Max Tokens')).toBeEnabled();
    expect(screen.getByLabelText('Stream')).toBeEnabled();
    expect(screen.getByLabelText('Thinking')).toBeDisabled();
    expect(screen.getByLabelText('Thinking')).toHaveAttribute(
      'title',
      'Thinking controls are not supported by the selected model.',
    );
    expect(screen.getByLabelText('Effort')).toBeEnabled();
    expect(screen.getByLabelText('Verbosity')).toBeEnabled();
  });

  it('enables GPT-6 Luna sampling only when effort is None', async () => {
    const user = userEvent.setup();
    useProviderStore.setState({
      providers: [
        makeProvider({ id: 'p1', models: [makeModel({ id: 'gpt-6-luna' })] }),
      ],
      selectedProviderId: 'p1',
      selectedModelId: 'gpt-6-luna',
    });
    render(<ParameterControls />);
    expect(screen.getByLabelText('Include Temperature')).toBeDisabled();
    await user.selectOptions(screen.getByLabelText('Effort'), 'none');
    expect(screen.getByLabelText('Include Temperature')).toBeEnabled();
    expect(screen.getByLabelText('Include Top P')).toBeEnabled();
    await user.selectOptions(screen.getByLabelText('Effort'), 'high');
    expect(screen.getByLabelText('Include Temperature')).toBeDisabled();
    expect(screen.getByLabelText('Include Top P')).toBeDisabled();
  });

  it('starts Haiku thinking with a valid budget and disables conflicting sampling', async () => {
    const user = userEvent.setup();
    useProviderStore.setState({
      providers: [
        makeProvider({
          id: 'a1',
          type: 'anthropic',
          models: [makeModel({ id: 'claude-haiku-4-5' })],
        }),
      ],
      selectedProviderId: 'a1',
      selectedModelId: 'claude-haiku-4-5',
    });
    render(<ParameterControls />);
    await user.click(screen.getByLabelText('Thinking'));
    expect(screen.getByLabelText('Budget Tokens')).toHaveValue(1024);
    expect(screen.getByLabelText('Budget Tokens')).toHaveAttribute(
      'max',
      '4095',
    );
    expect(screen.getByLabelText('Include Temperature')).toBeDisabled();
    expect(screen.getByLabelText('Include Top P')).toBeDisabled();
    await user.click(screen.getByLabelText('Thinking'));
    expect(screen.getByLabelText('Include Temperature')).toBeEnabled();
  });

  it.each([
    'claude-opus-5-5',
    'claude-sonnet-5-5',
    'claude-haiku-5-5',
    'claude-fable-5-1',
  ])(
    'shows default adaptive thinking instead of a misleading off toggle for %s',
    (model) => {
      useProviderStore.setState({
        providers: [
          makeProvider({
            id: 'a1',
            type: 'anthropic',
            models: [makeModel({ id: model })],
          }),
        ],
        selectedProviderId: 'a1',
        selectedModelId: model,
      });
      render(<ParameterControls />);
      expect(
        screen.getByText(
          'Adaptive thinking is enabled by default. Adjust Effort to control reasoning depth.',
        ),
      ).toBeInTheDocument();
      expect(screen.queryByLabelText('Thinking')).not.toBeInTheDocument();
      expect(screen.queryByLabelText('Budget Tokens')).not.toBeInTheDocument();
      expect(screen.getByLabelText('Effort')).toBeEnabled();
      expect(screen.getByLabelText('Include Temperature')).toBeDisabled();
    },
  );

  it('offers GPT-6.1 effort and reasoning mode without unsupported levels', () => {
    useProviderStore.setState({
      providers: [
        makeProvider({
          id: 'o1',
          name: 'OpenAI',
          protocol: 'openai-chat-completions',
          baseUrl: 'https://api.openai.com/v1',
          models: [makeModel({ id: 'gpt-6.1-sol' })],
        }),
      ],
      selectedProviderId: 'o1',
      selectedModelId: 'gpt-6.1-sol',
    });
    render(<ParameterControls />);
    expect(screen.getByLabelText('Include Temperature')).toBeDisabled();
    expect(screen.getByLabelText('Effort')).toHaveTextContent('Max');
    expect(screen.getByLabelText('Effort')).not.toHaveTextContent('None');
    expect(screen.getByLabelText('Effort')).not.toHaveTextContent('Minimal');
    expect(screen.getByLabelText('Reasoning Mode')).toBeEnabled();
    expect(screen.getByLabelText('Reasoning Mode')).toHaveTextContent(
      'Standard',
    );
    expect(screen.getByLabelText('Reasoning Mode')).toHaveTextContent('Pro');
  });

  it('keeps optional param inputs disabled until the include toggle is checked', async () => {
    const user = userEvent.setup();
    render(<ParameterControls />);

    expect(screen.getByLabelText('Temperature')).toBeDisabled();
    expect(screen.getByLabelText('Max Tokens')).toBeDisabled();
    expect(screen.getByLabelText('Include Temperature')).not.toBeChecked();

    await user.click(screen.getByLabelText('Include Temperature'));
    expect(screen.getByLabelText('Temperature')).toBeEnabled();
    expect(useComposerStore.getState().paramEnabled.temperature).toBe(true);

    await user.click(screen.getByLabelText('Include Max Tokens'));
    expect(screen.getByLabelText('Max Tokens')).toBeEnabled();
    expect(useComposerStore.getState().paramEnabled.maxTokens).toBe(true);
  });

  it('updates GPT-5 effort and verbosity controls', async () => {
    const user = userEvent.setup();
    useProviderStore.setState({
      providers: [
        makeProvider({
          id: 'o1',
          protocol: 'openai-chat-completions',
          baseUrl: 'https://api.openai.com/v1',
          models: [makeModel({ id: 'gpt-5.5' })],
        }),
      ],
      selectedProviderId: 'o1',
      selectedModelId: 'gpt-5.5',
    });

    render(<ParameterControls />);

    await user.selectOptions(screen.getByLabelText('Effort'), 'high');
    await user.selectOptions(screen.getByLabelText('Verbosity'), 'low');

    expect(useComposerStore.getState().effort).toBe('high');
    expect(useComposerStore.getState().verbosity).toBe('low');
  });

  it('disables streaming when selected model capabilities do not support it', () => {
    useComposerStore.setState({ stream: true });
    useProviderStore.setState({
      providers: [
        makeProvider({
          id: 'o1',
          models: [makeModel({ id: 'gpt-5.5-pro' })],
        }),
      ],
      selectedProviderId: 'o1',
      selectedModelId: 'gpt-5.5-pro',
    });

    render(<ParameterControls />);

    expect(screen.getByLabelText('Stream')).toBeDisabled();
    expect(screen.getByLabelText('Stream')).not.toBeChecked();
    expect(screen.getByLabelText('Stream')).toHaveAttribute(
      'title',
      'Streaming is not supported by the selected model.',
    );
  });

  it('shows and clamps thinking budget when supported', async () => {
    const user = userEvent.setup();
    useProviderStore.setState({
      providers: [makeProvider({ id: 'g1', type: 'google-gemini' })],
      selectedProviderId: 'g1',
    });

    render(<ParameterControls />);

    await user.click(screen.getByLabelText('Thinking'));
    const budgetInput = screen.getByLabelText('Budget Tokens');
    fireEvent.change(budgetInput, { target: { value: '500' } });

    expect(useComposerStore.getState().thinkingEnabled).toBe(true);
    expect(useComposerStore.getState().thinkingBudgetTokens).toBe(1024);
  });

  it('hides budget tokens for adaptive-only thinking models', async () => {
    const user = userEvent.setup();
    useProviderStore.setState({
      providers: [
        makeProvider({
          id: 'a1',
          type: 'anthropic',
          models: [makeModel({ id: 'claude-opus-4-8' })],
        }),
      ],
      selectedProviderId: 'a1',
      selectedModelId: 'claude-opus-4-8',
    });

    render(<ParameterControls />);

    await user.click(screen.getByLabelText('Thinking'));

    expect(screen.queryByLabelText('Budget Tokens')).not.toBeInTheDocument();
  });

  it('shows thinking levels with default-thinking note and hides checkbox for Gemini thinkingLevel models', () => {
    useProviderStore.setState({
      providers: [
        makeProvider({
          id: 'g3',
          type: 'google-gemini',
          models: [makeModel({ id: 'gemini-helium' })],
        }),
      ],
      selectedProviderId: 'g3',
      selectedModelId: 'gemini-helium',
    });

    render(<ParameterControls />);

    expect(
      screen.getByText(
        'Thinking is enabled by default. Adjust Thinking Level to control reasoning depth.',
      ),
    ).toBeInTheDocument();
    expect(screen.queryByLabelText('Thinking')).not.toBeInTheDocument();
    expect(screen.getByLabelText('Thinking Level')).toBeInTheDocument();
    expect(screen.getByLabelText('Thinking Level')).toHaveTextContent(
      'Minimal',
    );
    expect(screen.queryByLabelText('Budget Tokens')).not.toBeInTheDocument();
  });

  it('shows reasoning mode for GPT-5.6 models on OpenAI', () => {
    useProviderStore.setState({
      providers: [
        makeProvider({
          id: 'openai',
          name: 'OpenAI',
          protocol: 'openai-chat-completions',
          baseUrl: 'https://api.openai.com/v1',
          models: [makeModel({ id: 'gpt-5.6' })],
        }),
      ],
      selectedProviderId: 'openai',
      selectedModelId: 'gpt-5.6',
    });

    render(<ParameterControls />);

    expect(screen.getByLabelText('Reasoning Mode')).toBeInTheDocument();
  });

  it('resets edited values and enable flags back to defaults', async () => {
    const user = userEvent.setup();
    render(<ParameterControls />);

    await user.click(screen.getByLabelText('Include Temperature'));
    await user.click(screen.getByLabelText('Include Max Tokens'));
    await user.clear(screen.getByLabelText('Temperature'));
    await user.type(screen.getByLabelText('Temperature'), '1.55');
    await user.clear(screen.getByLabelText('Max Tokens'));
    await user.type(screen.getByLabelText('Max Tokens'), '123');
    useComposerStore.getState().setEffort('high');
    useComposerStore.getState().setVerbosity('low');
    await user.click(screen.getByLabelText('Stream'));

    await user.click(
      screen.getByRole('button', { name: /reset to defaults/i }),
    );

    const state = useComposerStore.getState();
    expect(state.temperature).toBe(1);
    expect(state.maxTokens).toBe(4096);
    expect(state.paramEnabled).toEqual(createDefaultParamEnabled());
    expect(state.stream).toBe(true);
    expect(state.effort).toBe('medium');
    expect(state.verbosity).toBe('medium');
  });
});
