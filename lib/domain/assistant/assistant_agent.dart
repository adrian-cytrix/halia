import 'dart:convert';

import '../repositories/assistant_repository.dart';
import 'ai_provider.dart';
import 'chat_entry.dart';
import 'finance_snapshot.dart';
import 'finance_tools.dart';

/// Runs one user turn: asks the model, runs the tools it calls on a fresh
/// snapshot, and repeats until it answers in text.
class AssistantAgent {
  AssistantAgent(this._client, this._source);

  final AiChatClient _client;
  final FinanceSnapshotSource _source;

  /// Tool rounds per user message before giving up.
  static const maxRounds = 12;

  /// Tool output beyond this many characters is cut, to bound cost.
  static const maxToolChars = 60000;

  /// Returns the entries this turn added after [history] (which ends with
  /// the user's message). [onTool] is told each tool the model runs.
  Future<List<ChatEntry>> run({
    required AiProvider provider,
    required String apiKey,
    required String model,
    required List<ChatEntry> history,
    void Function(String toolName)? onTool,
  }) async {
    final added = <ChatEntry>[];
    FinanceTools? tools;
    String? system;
    for (var round = 0; round < maxRounds; round++) {
      // One snapshot per turn: the data can't change while the model works.
      if (tools == null) {
        final snapshot = await _source.load();
        tools = FinanceTools(snapshot);
        system = systemPrompt(snapshot);
      }
      final reply = await _client.complete(
        provider: provider,
        apiKey: apiKey,
        model: model,
        system: system!,
        history: [...history, ...added],
        tools: FinanceTools.specs,
      );
      added.add(reply);
      if (reply.toolCalls.isEmpty) return added;
      final results = <ToolResult>[];
      for (final call in reply.toolCalls) {
        onTool?.call(call.name);
        results.add(_runTool(tools, call));
      }
      added.add(ToolResultsEntry(results));
    }
    added.add(
      const AssistantEntry(
        text:
            'I stopped after too many lookups for one question. Try asking '
            'something narrower.',
      ),
    );
    return added;
  }

  ToolResult _runTool(FinanceTools tools, ToolCall call) {
    try {
      var text = jsonEncode(tools.run(call.name, call.args));
      if (text.length > maxToolChars) {
        text =
            '${text.substring(0, maxToolChars)}… (cut: narrow the dates or '
            'use limit/offset)';
      }
      return ToolResult(callId: call.id, name: call.name, content: text);
    } on ArgumentError catch (e) {
      return ToolResult(
        callId: call.id,
        name: call.name,
        content: '${e.message}',
        isError: true,
      );
    } catch (e) {
      return ToolResult(
        callId: call.id,
        name: call.name,
        content: 'The tool failed: $e',
        isError: true,
      );
    }
  }

  static String systemPrompt(FinanceSnapshot s) =>
      'You are the assistant inside Halia, a personal finance app. You help '
      "the user understand their own money using read-only tools over the "
      "data on their device: accounts, expenses, incomes, transfers, loans, "
      'budgets, PSE stock trades and personal assets.\n\n'
      'Today is ${isoDay(s.now)}. The default currency is '
      '${s.defaultCurrency.code}; amounts are decimal strings in the '
      'currency named beside them.\n\n'
      '- Look the numbers up with the tools before answering; never guess '
      'figures. Start with get_overview when unsure.\n'
      '- Transfers and loan borrowing/repayments move money between '
      'accounts and loans; they are not income or spending.\n'
      '- You cannot add, change or delete anything. When the user wants a '
      'change, tell them where to do it in the Halia app.\n'
      '- Answer in the language the user writes in. Be concise: lead with '
      'the answer, then the figures behind it. Use short Markdown lists or '
      'small tables when they help.\n'
      '- You are not a licensed financial adviser; give practical, '
      'general guidance based on their data.';
}
