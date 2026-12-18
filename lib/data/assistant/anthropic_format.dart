import '../../domain/assistant/chat_entry.dart';
import '../../domain/failures.dart';
import 'http_ai_chat_client.dart';

/// Claude Messages API (`POST /v1/messages`) with client-side tools.
class AnthropicFormat extends ProviderFormat {
  const AnthropicFormat();

  static final url = Uri.parse('https://api.anthropic.com/v1/messages');
  static const apiVersion = '2026-10-21';

  @override
  ProviderRequest request({
    required String apiKey,
    required String model,
    required String system,
    required List<ChatEntry> history,
    required List<ToolSpec> tools,
  }) {
    final messages = <Map<String, Object?>>[];
    void add(String role, List<Object?> content) {
      // Roles must alternate; merge neighbours with the same role.
      if (messages.isNotEmpty && messages.last['role'] == role) {
        (messages.last['content'] as List<Object?>).addAll(content);
      } else {
        messages.add({
          'role': role,
          'content': [...content],
        });
      }
    }

    for (final e in history) {
      switch (e) {
        case UserEntry(:final text):
          add('user', [
            {'type': 'text', 'text': text},
          ]);
        case AssistantEntry(:final raw) when raw is AnthropicRaw:
          add('assistant', raw.content);
        case AssistantEntry(:final text, :final toolCalls):
          add('assistant', [
            if (text.isNotEmpty) {'type': 'text', 'text': text},
            for (final c in toolCalls)
              {'type': 'tool_use', 'id': c.id, 'name': c.name, 'input': c.args},
          ]);
        case ToolResultsEntry(:final results):
          add('user', [
            for (final r in results)
              {
                'type': 'tool_result',
                'tool_use_id': r.callId,
                'content': r.content,
                if (r.isError) 'is_error': true,
              },
          ]);
      }
    }
    return ProviderRequest(
      url,
      {
        'content-type': 'application/json',
        'x-api-key': apiKey,
        'anthropic-version': apiVersion,
      },
      {
        'model': model,
        'max_tokens': 16000,
        'system': system,
        'tools': [
          for (final t in tools)
            {
              'name': t.name,
              'description': t.description,
              'input_schema': t.schema,
            },
        ],
        'messages': messages,
      },
    );
  }

  @override
  AssistantEntry parse(Map<String, Object?> json) {
    final content = (json['content'] as List?) ?? const [];
    final stop = json['stop_reason'];
    final text = [
      for (final b in content)
        if (b is Map && b['type'] == 'text') b['text'] as String,
    ].join('\n\n').trim();
    if (stop == 'refusal') {
      throw const ServiceFailure(
        'Claude declined to answer that. Try rephrasing the question.',
      );
    }
    final calls = [
      for (final b in content)
        if (b is Map && b['type'] == 'tool_use')
          ToolCall(
            id: b['id'] as String,
            name: b['name'] as String,
            args: decodeArgs(b['input']),
          ),
    ];
    if (stop == 'max_tokens') {
      // A cut-off tool call can't run; keep only the text.
      return AssistantEntry(
        text: text.isEmpty ? 'The answer was too long and got cut off.' : text,
      );
    }
    return AssistantEntry(
      text: text,
      toolCalls: calls,
      raw: AnthropicRaw(List<Object?>.of(content)),
    );
  }
}

/// Claude's content blocks (thinking included), sent back as they came.
class AnthropicRaw {
  const AnthropicRaw(this.content);

  final List<Object?> content;
}
