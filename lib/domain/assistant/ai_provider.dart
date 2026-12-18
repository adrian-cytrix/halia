/// AI services the assistant can use. The user brings their own API key.
enum AiProvider {
  claude(
    label: 'Claude (Anthropic)',
    defaultModel: 'claude-opus-5-5',
    suggestedModels: [
      'claude-opus-5-5',
      'claude-sonnet-5-5',
      'claude-haiku-5-5',
    ],
    keyUrl: 'https://platform.claude.com/settings/keys',
    keyHint: 'sk-ant-…',
  ),
  openai(
    label: 'ChatGPT (OpenAI)',
    defaultModel: 'gpt-6.2-sol',
    suggestedModels: ['gpt-6.3-astra', 'gpt-6.2-sol', 'gpt-6-luna'],
    keyUrl: 'https://platform.openai.com/api-keys',
    keyHint: 'sk-…',
  ),
  gemini(
    label: 'Gemini (Google)',
    defaultModel: 'gemini-3.8-flash',
    suggestedModels: [
      'gemini-3.8-flash',
      'gemini-3.1-pro-preview',
      'gemini-3.5-flash-lite',
    ],
    keyUrl: 'https://aistudio.google.com/apikey',
    keyHint: 'AIza…',
  );

  const AiProvider({
    required this.label,
    required this.defaultModel,
    required this.suggestedModels,
    required this.keyUrl,
    required this.keyHint,
  });

  final String label;
  final String defaultModel;
  final List<String> suggestedModels;

  /// Where the user creates an API key.
  final String keyUrl;
  final String keyHint;

  static AiProvider byName(String? name) =>
      values.firstWhere((p) => p.name == name, orElse: () => claude);
}
