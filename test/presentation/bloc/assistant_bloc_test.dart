import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/assistant/ai_provider.dart';
import 'package:halia/domain/assistant/chat_entry.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/repositories/assistant_repository.dart';
import 'package:halia/presentation/bloc/assistant/assistant_bloc.dart';
import 'package:mocktail/mocktail.dart';

import '../../domain/assistant/finance_fixture.dart';

class MockSettings extends Mock implements AssistantSettingsRepository {}

class MockClient extends Mock implements AiChatClient {}

class MockSource extends Mock implements FinanceSnapshotSource {}

void main() {
  late MockSettings settings;
  late MockClient client;
  late MockSource source;

  setUpAll(() {
    registerFallbackValue(AiProvider.claude);
    registerFallbackValue(<ChatEntry>[]);
    registerFallbackValue(<ToolSpec>[]);
  });

  setUp(() {
    settings = MockSettings();
    client = MockClient();
    source = MockSource();
    when(() => settings.getProvider())
        .thenAnswer((_) async => AiProvider.openai);
    when(() => settings.getModel(any())).thenAnswer((_) async => 'gpt-6.2-sol');
    when(() => settings.getApiKey(any())).thenAnswer((_) async => 'sk-1');
    when(() => settings.getConsent()).thenAnswer((_) async => true);
    when(() => source.load()).thenAnswer((_) async => sampleSnapshot());
  });

  AssistantBloc build() => AssistantBloc(settings, client, source);

  const ready = AssistantState(
    loaded: true,
    provider: AiProvider.openai,
    model: 'gpt-6.2-sol',
    hasKey: true,
    consent: true,
  );

  void reply(AssistantEntry e) => when(
    () => client.complete(
      provider: any(named: 'provider'),
      apiKey: any(named: 'apiKey'),
      model: any(named: 'model'),
      system: any(named: 'system'),
      history: any(named: 'history'),
      tools: any(named: 'tools'),
    ),
  ).thenAnswer((_) async => e);

  test('starts loading, with nothing to chat with', () {
    expect(build().state.loaded, isFalse);
    expect(build().state.canChat, isFalse);
  });

  blocTest<AssistantBloc, AssistantState>(
    'start loads the saved service, model, key and consent',
    build: build,
    act: (b) => b.add(const AssistantStarted()),
    expect: () => [ready],
  );

  blocTest<AssistantBloc, AssistantState>(
    'with no key saved, the chat stays closed',
    setUp: () =>
        when(() => settings.getApiKey(any())).thenAnswer((_) async => null),
    build: build,
    act: (b) => b.add(const AssistantStarted()),
    verify: (b) {
      expect(b.state.hasKey, isFalse);
      expect(b.state.canChat, isFalse);
    },
  );

  blocTest<AssistantBloc, AssistantState>(
    'a storage error on start is surfaced',
    setUp: () =>
        when(() => settings.getProvider())
            .thenThrow(const StorageFailure('keychain')),
    build: build,
    act: (b) => b.add(const AssistantStarted()),
    expect: () => [
      isA<AssistantState>()
          .having((s) => s.loaded, 'loaded', true)
          .having((s) => s.failure, 'failure', isA<StorageFailure>()),
    ],
  );

  blocTest<AssistantBloc, AssistantState>(
    'a message gets an answer',
    setUp: () => reply(const AssistantEntry(text: 'You spent ₱500.25.')),
    build: build,
    seed: () => ready,
    act: (b) => b.add(const AssistantMessageSent('  How much?  ')),
    expect: () => [
      ready.copyWith(
        entries: const [UserEntry('How much?')],
        busy: true,
        activity: 'Thinking…',
      ),
      ready.copyWith(
        entries: const [
          UserEntry('How much?'),
          AssistantEntry(text: 'You spent ₱500.25.'),
        ],
      ),
    ],
    verify: (b) =>
        expect(b.state.messages.map((m) => m.fromUser), [true, false]),
  );

  blocTest<AssistantBloc, AssistantState>(
    'a failed send drops the question and gives it back',
    setUp: () => when(
      () => client.complete(
        provider: any(named: 'provider'),
        apiKey: any(named: 'apiKey'),
        model: any(named: 'model'),
        system: any(named: 'system'),
        history: any(named: 'history'),
        tools: any(named: 'tools'),
      ),
    ).thenThrow(const ServiceFailure('ChatGPT did not accept your API key')),
    build: build,
    seed: () => ready,
    act: (b) => b.add(const AssistantMessageSent('How much?')),
    skip: 1,
    expect: () => [
      ready.copyWith(
        draft: 'How much?',
        failure: const ServiceFailure('ChatGPT did not accept your API key'),
      ),
    ],
  );

  blocTest<AssistantBloc, AssistantState>(
    'an empty message does nothing',
    build: build,
    seed: () => ready,
    act: (b) => b.add(const AssistantMessageSent('   ')),
    expect: () => <AssistantState>[],
  );

  blocTest<AssistantBloc, AssistantState>(
    'saving a key and consent opens the chat',
    setUp: () {
      when(() => settings.saveApiKey(any(), any())).thenAnswer((_) async {});
      when(() => settings.saveConsent(any())).thenAnswer((_) async {});
    },
    build: build,
    seed: () => ready.copyWith(hasKey: false, consent: false),
    act: (b) => b
      ..add(const AssistantKeySaved('sk-new'))
      ..add(const AssistantConsentGiven()),
    expect: () => [ready.copyWith(consent: false), ready],
    verify: (_) =>
        verify(() => settings.saveApiKey(AiProvider.openai, 'sk-new')),
  );

  blocTest<AssistantBloc, AssistantState>(
    'switching service loads that service’s model and key',
    setUp: () {
      when(() => settings.saveProvider(any())).thenAnswer((_) async {});
      when(() => settings.getModel(AiProvider.gemini))
          .thenAnswer((_) async => 'gemini-3.8-flash');
      when(() => settings.getApiKey(AiProvider.gemini))
          .thenAnswer((_) async => null);
    },
    build: build,
    seed: () => ready,
    act: (b) => b.add(const AssistantProviderSelected(AiProvider.gemini)),
    expect: () => [
      ready.copyWith(
        provider: AiProvider.gemini,
        model: 'gemini-3.8-flash',
        hasKey: false,
      ),
    ],
  );

  blocTest<AssistantBloc, AssistantState>(
    'removing the key closes the chat; clearing empties it',
    setUp: () =>
        when(() => settings.deleteApiKey(any())).thenAnswer((_) async {}),
    build: build,
    seed: () => ready.copyWith(entries: const [UserEntry('x')]),
    act: (b) => b
      ..add(const AssistantChatCleared())
      ..add(const AssistantKeyRemoved()),
    expect: () => [ready, ready.copyWith(hasKey: false)],
  );
}
