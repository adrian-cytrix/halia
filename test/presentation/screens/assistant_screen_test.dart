import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/assistant/ai_provider.dart';
import 'package:halia/domain/assistant/chat_entry.dart';
import 'package:halia/presentation/bloc/assistant/assistant_bloc.dart';
import 'package:halia/presentation/router/routes.dart';
import 'package:mocktail/mocktail.dart';

import 'harness.dart';

void main() {
  setUpAll(Harness.registerFallbacks);

  const ready = AssistantState(
    loaded: true,
    provider: AiProvider.claude,
    model: 'claude-opus-5-5',
    hasKey: true,
    consent: true,
  );

  testWidgets('without a key it shows the setup, which needs consent', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.assistant.name);

    expect(find.text('Ask AI'), findsWidgets);
    expect(find.text('API key'), findsWidgets);
    expect(find.text('Start chatting'), findsOneWidget);
    expect(find.textContaining('sent to Claude (Anthropic)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty chat offers questions to start with', (tester) async {
    final h = Harness();
    when(() => h.assistant.state).thenReturn(ready);
    await h.pump(tester);
    await h.push(tester, Routes.assistant.name);

    expect(find.text('Ask about your money'), findsWidgets);
    await tester.tap(find.text('Where could I cut back?'));
    verify(
      () => h.assistant.add(
        const AssistantMessageSent('Where could I cut back?'),
      ),
    ).called(1);
  });

  testWidgets('shows the conversation with Markdown tables', (tester) async {
    final h = Harness();
    when(() => h.assistant.state).thenReturn(
      ready.copyWith(
        entries: const [
          UserEntry('Spending by category?'),
          AssistantEntry(
            toolCalls: [ToolCall(id: 'c', name: 'summarize', args: {})],
          ),
          ToolResultsEntry([
            ToolResult(callId: 'c', name: 'summarize', content: '{}'),
          ]),
          AssistantEntry(
            text:
                'You spent **₱500.25** this month.\n\n'
                '| Category | Total |\n|---|---|\n| Food | 450.00 |\n| Transport | 50.25 |',
          ),
        ],
        busy: true,
        activity: 'Checking your budgets…',
      ),
    );
    // The spinner never settles, so pump frames by hand.
    await h.pump(
      tester,
      location: Routes.assistant.path,
      settle: false,
      size: const Size(1280, 800),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Spending by category?'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('450.00'), findsOneWidget);
    expect(find.text('Checking your budgets…'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard opens the chat', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await tester.tap(find.bySemanticsLabel('Ask AI').first);
    await tester.pumpAndSettle();
    expect(h.router.state.name, Routes.assistant.name);
  });
}
