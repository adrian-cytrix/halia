import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/assistant/anthropic_format.dart';
import 'package:halia/data/assistant/gemini_format.dart';
import 'package:halia/data/assistant/http_ai_chat_client.dart';
import 'package:halia/data/assistant/openai_format.dart';
import 'package:halia/domain/assistant/ai_provider.dart';
import 'package:halia/domain/assistant/chat_entry.dart';
import 'package:halia/domain/assistant/finance_tools.dart';
import 'package:halia/domain/failures.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A finished tool round: question, call, result.
const history = <ChatEntry>[
  UserEntry('Spending?'),
  AssistantEntry(
    toolCalls: [
      ToolCall(id: 'call_1', name: 'summarize', args: {'kind': 'expense'}),
    ],
  ),
  ToolResultsEntry([
    ToolResult(callId: 'call_1', name: 'summarize', content: '{"total":"5"}'),
  ]),
];

ProviderRequest build(ProviderFormat f, [List<ChatEntry> h = history]) =>
    f.request(
      apiKey: 'secret',
      model: 'model-x',
      system: 'sys',
      history: h,
      tools: FinanceTools.specs,
    );

void main() {
  group('Claude', () {
    const f = AnthropicFormat();

    test('request: key header, tools and alternating roles', () {
      final r = build(f, [...history, const UserEntry('And?')]);
      expect(r.url.toString(), 'https://api.anthropic.com/v1/messages');
      expect(r.headers['x-api-key'], 'secret');
      expect(r.headers['anthropic-version'], isNotEmpty);
      expect(r.body['system'], 'sys');
      expect(
        (r.body['tools'] as List).first,
        containsPair('name', 'get_overview'),
      );
      final messages = (r.body['messages'] as List).cast<Map>();
      expect(messages.map((m) => m['role']), ['user', 'assistant', 'user']);
      // The tool result and the next question share one user message.
      final last = (messages.last['content'] as List).cast<Map>();
      expect(last.map((b) => b['type']), ['tool_result', 'text']);
      expect(last.first['tool_use_id'], 'call_1');
      jsonEncode(r.body); // encodable
    });

    test('parse: text, tool calls and raw blocks kept for next time', () {
      final e = f.parse({
        'stop_reason': 'tool_use',
        'content': [
          {'type': 'thinking', 'thinking': '', 'signature': 'sig'},
          {'type': 'text', 'text': 'Let me check.'},
          {
            'type': 'tool_use',
            'id': 'toolu_1',
            'name': 'get_overview',
            'input': {},
          },
        ],
      });
      expect(e.text, 'Let me check.');
      expect(e.toolCalls.single.id, 'toolu_1');
      final again = build(f, [const UserEntry('q'), e]);
      final blocks =
          ((again.body['messages'] as List)[1] as Map)['content'] as List;
      expect((blocks.first as Map)['signature'], 'sig');
    });

    test('parse: a refusal is a failure', () {
      expect(
        () => f.parse({'stop_reason': 'refusal', 'content': []}),
        throwsA(isA<ServiceFailure>()),
      );
    });
  });

  group('OpenAI', () {
    const f = OpenAiFormat();

    test('request: bearer key, stateless, function items', () {
      final r = build(f);
      expect(r.headers['authorization'], 'Bearer secret');
      expect(r.body['store'], false);
      expect(r.body['instructions'], 'sys');
      final input = (r.body['input'] as List).cast<Map>();
      expect(input[0], {'role': 'user', 'content': 'Spending?'});
      expect(input[1]['type'], 'function_call');
      expect(jsonDecode(input[1]['arguments'] as String), {'kind': 'expense'});
      expect(input[2], {
        'type': 'function_call_output',
        'call_id': 'call_1',
        'output': '{"total":"5"}',
      });
      expect((r.body['tools'] as List).first, containsPair('type', 'function'));
    });

    test('parse: message text and function calls', () {
      final e = f.parse({
        'status': 'completed',
        'output': [
          {'type': 'reasoning', 'encrypted_content': 'x'},
          {
            'type': 'function_call',
            'call_id': 'call_9',
            'name': 'get_loans',
            'arguments': '{}',
          },
          {
            'type': 'message',
            'content': [
              {'type': 'output_text', 'text': 'Checking.'},
            ],
          },
        ],
      });
      expect(e.text, 'Checking.');
      expect(e.toolCalls.single.name, 'get_loans');
      final again = build(f, [const UserEntry('q'), e]);
      expect(((again.body['input'] as List)[1] as Map)['type'], 'reasoning');
    });
  });

  group('Gemini', () {
    const f = GeminiFormat();

    test('request: key header, model in the URL, function parts', () {
      final r = build(f);
      expect(r.url.path, '/v1beta/models/model-x:generateContent');
      expect(r.headers['x-goog-api-key'], 'secret');
      final contents = (r.body['contents'] as List).cast<Map>();
      expect(contents.map((c) => c['role']), ['user', 'model', 'user']);
      final response =
          ((contents[2]['parts'] as List).single as Map)['functionResponse']
              as Map;
      expect(response['name'], 'summarize');
      expect(response['response'], {'result': '{"total":"5"}'});
      final decls =
          ((r.body['tools'] as List).single as Map)['functionDeclarations']
              as List;
      // Tools without arguments send no parameters.
      expect((decls.first as Map).containsKey('parameters'), isFalse);
    });

    test('parse: function calls without ids get local ones', () {
      final e = f.parse({
        'candidates': [
          {
            'finishReason': 'STOP',
            'content': {
              'role': 'model',
              'parts': [
                {
                  'functionCall': {'name': 'get_budgets', 'args': {}},
                  'thoughtSignature': 'abc',
                },
              ],
            },
          },
        ],
      });
      expect(e.toolCalls.single.name, 'get_budgets');
      final again = build(f, [
        const UserEntry('q'),
        e,
        ToolResultsEntry([
          ToolResult(
            callId: e.toolCalls.single.id,
            name: 'get_budgets',
            content: '{}',
          ),
        ]),
      ]);
      final contents = (again.body['contents'] as List).cast<Map>();
      expect(
        ((contents[1]['parts'] as List).single as Map)['thoughtSignature'],
        'abc',
      );
      final fr =
          ((contents[2]['parts'] as List).single as Map)['functionResponse']
              as Map;
      expect(fr.containsKey('id'), isFalse);
    });

    test('parse: no candidates is a failure', () {
      expect(
        () => f.parse({
          'promptFeedback': {'blockReason': 'SAFETY'},
        }),
        throwsA(isA<ServiceFailure>()),
      );
    });
  });

  group('HttpAiChatClient', () {
    Future<Object> call(http.Client client) async {
      try {
        return await HttpAiChatClient(client).complete(
          provider: AiProvider.claude,
          apiKey: 'k',
          model: 'm',
          system: 's',
          history: const [UserEntry('hi')],
          tools: FinanceTools.specs,
        );
      } on Failure catch (f) {
        return f;
      }
    }

    test('returns the parsed reply on 200', () async {
      final reply = await call(
        MockClient(
          (_) async => http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'stop_reason': 'end_turn',
                'content': [
                  {'type': 'text', 'text': 'Hello ₱'},
                ],
              }),
            ),
            200,
          ),
        ),
      );
      expect((reply as AssistantEntry).text, 'Hello ₱');
    });

    test('a rejected key says so', () async {
      final f = await call(
        MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': {'message': 'invalid x-api-key'},
            }),
            401,
          ),
        ),
      );
      expect(f, isA<ServiceFailure>());
      expect(
        (f as Failure).userMessage,
        contains('did not accept your API key'),
      );
      expect(f.userMessage, contains('invalid x-api-key'));
    });

    test('no connection is a network failure', () async {
      final f = await call(
        MockClient((_) async => throw http.ClientException('offline')),
      );
      expect(f, isA<NetworkFailure>());
    });
  });
}
