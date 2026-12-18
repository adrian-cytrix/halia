import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/assistant/ai_provider.dart';
import 'package:halia/domain/assistant/assistant_agent.dart';
import 'package:halia/domain/assistant/chat_entry.dart';
import 'package:halia/domain/assistant/finance_snapshot.dart';
import 'package:halia/domain/repositories/assistant_repository.dart';

import 'finance_fixture.dart';

class ScriptedClient implements AiChatClient {
  ScriptedClient(this.replies);

  final List<AssistantEntry> replies;
  final requests = <List<ChatEntry>>[];
  String? lastSystem;

  @override
  Future<AssistantEntry> complete({
    required AiProvider provider,
    required String apiKey,
    required String model,
    required String system,
    required List<ChatEntry> history,
    required List<ToolSpec> tools,
  }) async {
    requests.add(List.of(history));
    lastSystem = system;
    return replies.removeAt(0);
  }
}

class FixtureSource implements FinanceSnapshotSource {
  int loads = 0;

  @override
  Future<FinanceSnapshot> load() async {
    loads++;
    return sampleSnapshot();
  }
}

void main() {
  const question = UserEntry('How much did I spend?');

  Future<List<ChatEntry>> run(
    ScriptedClient client,
    FixtureSource source, {
    List<String>? tools,
  }) => AssistantAgent(client, source).run(
    provider: AiProvider.claude,
    apiKey: 'k',
    model: 'm',
    history: const [question],
    onTool: tools?.add,
  );

  test('a plain answer ends the turn after one request', () async {
    final client = ScriptedClient([const AssistantEntry(text: 'Hi')]);
    final added = await run(client, FixtureSource());
    expect(added, [const AssistantEntry(text: 'Hi')]);
    expect(client.lastSystem, contains('Today is 2026-12-18'));
  });

  test('runs the tools asked for and sends the results back', () async {
    final client = ScriptedClient([
      const AssistantEntry(
        toolCalls: [
          ToolCall(id: 'c1', name: 'summarize', args: {}),
          ToolCall(id: 'c2', name: 'nope', args: {}),
        ],
      ),
      const AssistantEntry(text: 'You spent 500.25.'),
    ]);
    final source = FixtureSource();
    final used = <String>[];
    final added = await run(client, source, tools: used);

    expect(used, ['summarize', 'nope']);
    expect(source.loads, 1);
    expect(added, hasLength(3));
    final results = (added[1] as ToolResultsEntry).results;
    expect(jsonDecode(results[0].content)['total'], '500.25');
    expect(results[0].isError, isFalse);
    expect(results[1].isError, isTrue);
    expect(client.requests[1].last, added[1]);
    expect((added[2] as AssistantEntry).text, 'You spent 500.25.');
  });

  test('stops after too many tool rounds', () async {
    final client = ScriptedClient([
      for (var i = 0; i < AssistantAgent.maxRounds; i++)
        AssistantEntry(
          toolCalls: [
            ToolCall(id: 'c$i', name: 'get_overview', args: const {}),
          ],
        ),
    ]);
    final added = await run(client, FixtureSource());
    expect((added.last as AssistantEntry).text, contains('too many lookups'));
  });
}
