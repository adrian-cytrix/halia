import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/receipts/http_ai_receipt_reader.dart';
import 'package:halia/domain/assistant/ai_provider.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final bytes = Uint8List.fromList([1, 2, 3]);
  final b64 = base64Encode(bytes);

  Map<String, Object?> body(AiProvider p, String mime) =>
      HttpAiReceiptReader.buildRequest(
        bytes,
        mimeType: mime,
        prompt: 'read it',
        provider: p,
        apiKey: 'k',
        model: 'm',
      ).body;

  test('Claude gets an image block, or a document block for a PDF', () {
    final img = jsonEncode(body(AiProvider.claude, 'image/png'));
    expect(img, contains('"type":"image"'));
    expect(img, contains(b64));
    final pdf = jsonEncode(body(AiProvider.claude, 'application/pdf'));
    expect(pdf, contains('"type":"document"'));
  });

  test('OpenAI gets a data URL image, or an input file for a PDF', () {
    expect(
      jsonEncode(body(AiProvider.openai, 'image/jpeg')),
      contains('data:image/jpeg;base64,$b64'),
    );
    expect(
      jsonEncode(body(AiProvider.openai, 'application/pdf')),
      contains('"type":"input_file"'),
    );
  });

  test('Gemini gets inline data and is asked for JSON', () {
    final g = jsonEncode(body(AiProvider.gemini, 'image/webp'));
    expect(g, contains('"inline_data"'));
    expect(g, contains('application/json'));
  });

  test('the answer text comes back from Claude', () async {
    final client = MockClient((req) async {
      expect(req.headers['x-api-key'], 'k');
      return http.Response(
        jsonEncode({
          'content': [
            {'type': 'text', 'text': '{"total": "99.50"}'},
          ],
          'stop_reason': 'end_turn',
        }),
        200,
      );
    });
    final answer = await HttpAiReceiptReader(client).ask(
      bytes,
      mimeType: 'image/png',
      prompt: 'read it',
      provider: AiProvider.claude,
      apiKey: 'k',
      model: 'm',
    );
    expect(answer, '{"total": "99.50"}');
  });
}
