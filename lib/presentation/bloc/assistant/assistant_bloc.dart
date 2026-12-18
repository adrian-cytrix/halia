import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/assistant/ai_provider.dart';
import '../../../domain/assistant/assistant_agent.dart';
import '../../../domain/assistant/chat_entry.dart';
import '../../../domain/failures.dart';
import '../../../domain/repositories/assistant_repository.dart';

part 'assistant_event.dart';
part 'assistant_state.dart';

/// The AI chat: settings (service, model, key, consent) and the
/// conversation, which lives in memory only and is gone when the screen
/// closes.
@Scope('session')
@injectable
class AssistantBloc extends Bloc<AssistantEvent, AssistantState> {
  AssistantBloc(
    this._settings,
    AiChatClient client,
    FinanceSnapshotSource source,
  ) : _agent = AssistantAgent(client, source),
      super(const AssistantState()) {
    on<AssistantStarted>(_onStarted, transformer: restartable());
    on<AssistantProviderSelected>(_onProvider, transformer: sequential());
    on<AssistantModelChanged>(_onModel, transformer: sequential());
    on<AssistantKeySaved>(_onKeySaved, transformer: sequential());
    on<AssistantKeyRemoved>(_onKeyRemoved, transformer: sequential());
    on<AssistantConsentGiven>(_onConsent, transformer: sequential());
    on<AssistantMessageSent>(_onMessage, transformer: droppable());
    on<AssistantChatCleared>(_onCleared, transformer: sequential());
  }

  final AssistantSettingsRepository _settings;
  final AssistantAgent _agent;

  Future<void> _onStarted(
    AssistantStarted event,
    Emitter<AssistantState> emit,
  ) async {
    try {
      final provider = await _settings.getProvider();
      emit(await _withProvider(provider, loaded: true));
    } catch (e) {
      emit(state.copyWith(loaded: true, failure: toFailure(e)));
    }
  }

  Future<AssistantState> _withProvider(
    AiProvider provider, {
    bool? loaded,
  }) async {
    final model = await _settings.getModel(provider);
    final key = await _settings.getApiKey(provider);
    final consent = await _settings.getConsent();
    return state.copyWith(
      provider: provider,
      model: model,
      hasKey: key != null && key.isNotEmpty,
      consent: consent,
      loaded: loaded,
    );
  }

  Future<void> _onProvider(
    AssistantProviderSelected event,
    Emitter<AssistantState> emit,
  ) async {
    try {
      await _settings.saveProvider(event.provider);
      emit(await _withProvider(event.provider));
    } catch (e) {
      emit(state.copyWith(failure: toFailure(e)));
    }
  }

  Future<void> _onModel(
    AssistantModelChanged event,
    Emitter<AssistantState> emit,
  ) async {
    try {
      await _settings.saveModel(state.provider, event.model);
      emit(state.copyWith(model: event.model.trim()));
    } catch (e) {
      emit(state.copyWith(failure: toFailure(e)));
    }
  }

  Future<void> _onKeySaved(
    AssistantKeySaved event,
    Emitter<AssistantState> emit,
  ) async {
    try {
      await _settings.saveApiKey(state.provider, event.key);
      emit(state.copyWith(hasKey: true));
    } catch (e) {
      emit(state.copyWith(failure: toFailure(e)));
    }
  }

  Future<void> _onKeyRemoved(
    AssistantKeyRemoved event,
    Emitter<AssistantState> emit,
  ) async {
    try {
      await _settings.deleteApiKey(state.provider);
      emit(state.copyWith(hasKey: false));
    } catch (e) {
      emit(state.copyWith(failure: toFailure(e)));
    }
  }

  Future<void> _onConsent(
    AssistantConsentGiven event,
    Emitter<AssistantState> emit,
  ) async {
    try {
      await _settings.saveConsent(true);
      emit(state.copyWith(consent: true));
    } catch (e) {
      emit(state.copyWith(failure: toFailure(e)));
    }
  }

  Future<void> _onMessage(
    AssistantMessageSent event,
    Emitter<AssistantState> emit,
  ) async {
    final text = event.text.trim();
    if (text.isEmpty || !state.canChat) return;
    final history = [...state.entries, UserEntry(text)];
    emit(state.copyWith(entries: history, busy: true, activity: 'Thinking…'));
    try {
      final key = await _settings.getApiKey(state.provider);
      if (key == null || key.isEmpty) {
        throw const ValidationFailure('Add your API key first.');
      }
      final added = await _agent.run(
        provider: state.provider,
        apiKey: key,
        model: state.model,
        history: history,
        onTool: (name) => emit(state.copyWith(activity: activityFor(name))),
      );
      emit(state.copyWith(entries: [...history, ...added], busy: false));
    } catch (e) {
      // Drop the unanswered question and give it back to edit or resend.
      emit(
        state.copyWith(
          entries: state.entries.sublist(0, history.length - 1),
          busy: false,
          draft: text,
          failure: toFailure(e),
        ),
      );
    }
  }

  void _onCleared(AssistantChatCleared event, Emitter<AssistantState> emit) {
    emit(state.copyWith(entries: const []));
  }

  /// What the user sees while a tool runs.
  static String activityFor(String tool) => switch (tool) {
    'get_overview' => 'Reading your accounts…',
    'search_transactions' => 'Searching your transactions…',
    'summarize' => 'Adding up your records…',
    'cash_flow' => 'Checking your monthly cash flow…',
    'get_budgets' => 'Checking your budgets…',
    'get_loans' => 'Checking your loans…',
    'get_portfolio' => 'Checking your stocks…',
    'get_assets' => 'Checking your assets…',
    _ => 'Looking things up…',
  };
}
