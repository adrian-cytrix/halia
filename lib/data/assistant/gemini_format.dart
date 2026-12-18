import '../../domain/assistant/chat_entry.dart';
import '../../domain/failures.dart';
import 'http_ai_chat_client.dart';

/// Gemini API (`models/{model}:generateContent`) with function calling.
class GeminiFormat extends ProviderFormat {
  const GeminiFormat();

  static Uri url(String model) => Uri.https(
    'generativelanguage.googleapis.com',
    '/v1beta/models/${Uri.encodeComponent(model)}:generateContent',
  );

  @override
  ProviderRequest request({
    required String apiKey,
    required String model,
    required String system,
    required List<ChatEntry> history,
    required List<ToolSpec> tools,
  }) {
    final contents = <Map<String, Object?>>[];
    void add(String role, List<Object?> parts) {
      if (contents.isNotEmpty && contents.last['role'] == role) {
        (contents.last['parts'] as List<Object?>).addAll(parts);
      } else {
        contents.add({
          'role': role,
          'parts': [...parts],
        });
      }
    }

    for (final e in history) {
      switch (e) {
        case UserEntry(:final text):
          add('user', [
            {'text': text},
          ]);
        case AssistantEntry(:final raw) when raw is GeminiRaw:
          add('model', raw.parts);
        case AssistantEntry(:final text, :final toolCalls):
          add('model', [
            if (text.isNotEmpty) {'text': text},
            for (final c in toolCalls)
              {
                'functionCall': {'name': c.name, 'args': c.args},
              },
          ]);
        case ToolResultsEntry(:final results):
          add('user', [
            for (final r in results)
              {
                'functionResponse': {
                  'name': r.name,
                  if (!r.callId.startsWith(_localId)) 'id': r.callId,
                  'response': r.isError
                      ? {'error': r.content}
                      : {'result': r.content},
                },
              },
          ]);
      }
    }
    return ProviderRequest(
      url(model),
      {'content-type': 'application/json', 'x-goog-api-key': apiKey},
      {
        'systemInstruction': {
          'parts': [
            {'text': system},
          ],
        },
        'contents': contents,
        'tools': [
          {
            'functionDeclarations': [
              for (final t in tools)
                {
                  'name': t.name,
                  'description': t.description,
                  if (t.properties.isNotEmpty) 'parameters': t.schema,
                },
            ],
          },
        ],
      },
    );
  }

  static const _localId = 'gemini-call-';

  @override
  AssistantEntry parse(Map<String, Object?> json) {
    final candidates = (json['candidates'] as List?) ?? const [];
    if (candidates.isEmpty) {
      final reason = (json['promptFeedback'] as Map?)?['blockReason'];
      throw ServiceFailure(
        'Gemini gave no answer${reason == null ? '' : ' ($reason)'}.',
      );
    }
    final first = candidates.first as Map;
    final finish = first['finishReason'];
    final parts = ((first['content'] as Map?)?['parts'] as List?) ?? const [];
    final texts = <String>[];
    final calls = <ToolCall>[];
    for (final (i, p) in parts.indexed) {
      if (p is! Map || p['thought'] == true) continue;
      if (p['text'] is String) texts.add(p['text'] as String);
      final fc = p['functionCall'];
      if (fc is Map) {
        calls.add(
          ToolCall(
            id: (fc['id'] as String?) ?? '$_localId$i',
            name: fc['name'] as String,
            args: decodeArgs(fc['args']),
          ),
        );
      }
    }
    final text = texts.join().trim();
    if (finish == 'SAFETY' || finish == 'PROHIBITED_CONTENT') {
      throw const ServiceFailure(
        'Gemini declined to answer that. Try rephrasing the question.',
      );
    }
    if (finish == 'MAX_TOKENS') {
      return AssistantEntry(
        text: text.isEmpty ? 'The answer was too long and got cut off.' : text,
      );
    }
    return AssistantEntry(
      text: text,
      toolCalls: calls,
      raw: GeminiRaw(List<Object?>.of(parts)),
    );
  }
}

/// Gemini's parts (thought signatures included), sent back as they came.
class GeminiRaw {
  const GeminiRaw(this.parts);

  final List<Object?> parts;
}
