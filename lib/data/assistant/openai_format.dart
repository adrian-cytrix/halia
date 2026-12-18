import '../../domain/assistant/chat_entry.dart';
import '../../domain/failures.dart';
import 'http_ai_chat_client.dart';

/// OpenAI Responses API (`POST /v1/responses`), stateless (`store: false`)
/// with reasoning items passed back encrypted.
class OpenAiFormat extends ProviderFormat {
  const OpenAiFormat();

  static final url = Uri.parse('https://api.openai.com/v1/responses');

  @override
  ProviderRequest request({
    required String apiKey,
    required String model,
    required String system,
    required List<ChatEntry> history,
    required List<ToolSpec> tools,
  }) {
    final input = <Object?>[
      for (final e in history)
        ...switch (e) {
          UserEntry(:final text) => [
            {'role': 'user', 'content': text},
          ],
          AssistantEntry(:final raw) when raw is OpenAiRaw => raw.output,
          AssistantEntry(:final text, :final toolCalls) => [
            if (text.isNotEmpty) {'role': 'assistant', 'content': text},
            for (final c in toolCalls)
              {
                'type': 'function_call',
                'call_id': c.id,
                'name': c.name,
                'arguments': jsonText(c.args),
              },
          ],
          ToolResultsEntry(:final results) => [
            for (final r in results)
              {
                'type': 'function_call_output',
                'call_id': r.callId,
                'output': r.isError ? 'Error: ${r.content}' : r.content,
              },
          ],
        },
    ];
    return ProviderRequest(
      url,
      {'content-type': 'application/json', 'authorization': 'Bearer $apiKey'},
      {
        'model': model,
        'instructions': system,
        'input': input,
        'tools': [
          for (final t in tools)
            {
              'type': 'function',
              'name': t.name,
              'description': t.description,
              'parameters': t.schema,
              'strict': false,
            },
        ],
        'store': false,
        'include': ['reasoning.encrypted_content'],
      },
    );
  }

  @override
  AssistantEntry parse(Map<String, Object?> json) {
    final output = (json['output'] as List?) ?? const [];
    final texts = <String>[];
    final calls = <ToolCall>[];
    for (final item in output) {
      if (item is! Map) continue;
      switch (item['type']) {
        case 'message':
          for (final c in (item['content'] as List?) ?? const []) {
            if (c is Map && c['type'] == 'output_text') {
              texts.add(c['text'] as String);
            } else if (c is Map && c['type'] == 'refusal') {
              throw ServiceFailure('ChatGPT declined: ${c['refusal']}');
            }
          }
        case 'function_call':
          calls.add(
            ToolCall(
              id: item['call_id'] as String,
              name: item['name'] as String,
              args: decodeArgs(item['arguments']),
            ),
          );
      }
    }
    final text = texts.join('\n\n').trim();
    if (json['status'] == 'incomplete') {
      return AssistantEntry(
        text: text.isEmpty ? 'The answer was too long and got cut off.' : text,
      );
    }
    return AssistantEntry(
      text: text,
      toolCalls: calls,
      raw: OpenAiRaw(List<Object?>.of(output)),
    );
  }
}

/// The response's output items (reasoning included), sent back as input.
class OpenAiRaw {
  const OpenAiRaw(this.output);

  final List<Object?> output;
}
