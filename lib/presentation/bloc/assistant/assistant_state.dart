part of 'assistant_bloc.dart';

class AssistantState extends Equatable {
  const AssistantState({
    this.loaded = false,
    this.provider = AiProvider.claude,
    this.model = '',
    this.hasKey = false,
    this.consent = false,
    this.entries = const [],
    this.busy = false,
    this.activity,
    this.draft,
    this.failure,
  });

  final bool loaded;
  final AiProvider provider;
  final String model;

  /// Whether a key for [provider] is saved on this device.
  final bool hasKey;
  final bool consent;

  /// The conversation, tool calls included.
  final List<ChatEntry> entries;

  /// Waiting for the AI service.
  final bool busy;

  /// What the assistant is doing while [busy].
  final String? activity;

  /// A message given back after a failed send, for the input box.
  final String? draft;
  final Failure? failure;

  bool get canChat => loaded && hasKey && consent && !busy;

  /// The messages to show: the user's and the assistant's text replies.
  List<({bool fromUser, String text})> get messages => [
    for (final e in entries)
      if (e is UserEntry)
        (fromUser: true, text: e.text)
      else if (e is AssistantEntry && e.text.isNotEmpty)
        (fromUser: false, text: e.text),
  ];

  AssistantState copyWith({
    bool? loaded,
    AiProvider? provider,
    String? model,
    bool? hasKey,
    bool? consent,
    List<ChatEntry>? entries,
    bool? busy,
    String? activity,
    String? draft,
    Failure? failure,
  }) => AssistantState(
    loaded: loaded ?? this.loaded,
    provider: provider ?? this.provider,
    model: model ?? this.model,
    hasKey: hasKey ?? this.hasKey,
    consent: consent ?? this.consent,
    entries: entries ?? this.entries,
    busy: busy ?? this.busy,
    activity: (busy ?? this.busy) ? activity ?? this.activity : null,
    draft: draft,
    failure: failure,
  );

  @override
  List<Object?> get props => [
    loaded,
    provider,
    model,
    hasKey,
    consent,
    entries,
    busy,
    activity,
    draft,
    failure,
  ];
}
