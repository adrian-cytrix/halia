import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:injectable/injectable.dart';

import '../../domain/assistant/ai_provider.dart';
import '../../domain/repositories/receipt_text_reader.dart';
import '../assistant/anthropic_format.dart';
import '../assistant/gemini_format.dart';
import '../assistant/http_ai_chat_client.dart';
import '../assistant/openai_format.dart';

/// Sends one receipt image or PDF with a question to Claude, OpenAI or
/// Gemini, straight from the device with the user's key.
@LazySingleton(as: AiReceiptReader)
class HttpAiReceiptReader implements AiReceiptReader {
  HttpAiReceiptReader(this._http);

  final http.Client _http;

  @override
  Future<String> ask(
    Uint8List bytes, {
    required String mimeType,
    required String prompt,
    required AiProvider provider,
    required String apiKey,
    required String model,
    int maxTokens = 2000,
  }) async {
    final request = buildRequest(
      bytes,
      mimeType: mimeType,
      prompt: prompt,
      provider: provider,
      apiKey: apiKey,
      model: model,
      maxTokens: maxTokens,
    );
    final json = await sendProviderRequest(_http, provider, request);
    return providerFormat(provider).parse(json).text;
  }

  /// The request for [provider], with the file inline as base64.
  static ProviderRequest buildRequest(
    Uint8List bytes, {
    required String mimeType,
    required String prompt,
    required AiProvider provider,
    required String apiKey,
    required String model,
    int maxTokens = 2000,
  }) {
    final data = base64Encode(bytes);
    final isPdf = mimeType == 'application/pdf';
    switch (provider) {
      case AiProvider.claude:
        return ProviderRequest(
          AnthropicFormat.url,
          {
            'content-type': 'application/json',
            'x-api-key': apiKey,
            'anthropic-version': AnthropicFormat.apiVersion,
          },
          {
            'model': model,
            'max_tokens': maxTokens,
            'messages': [
              {
                'role': 'user',
                'content': [
                  {
                    'type': isPdf ? 'document' : 'image',
                    'source': {
                      'type': 'base64',
                      'media_type': mimeType,
                      'data': data,
                    },
                  },
                  {'type': 'text', 'text': prompt},
                ],
              },
            ],
          },
        );
      case AiProvider.openai:
        return ProviderRequest(
          OpenAiFormat.url,
          {
            'content-type': 'application/json',
            'authorization': 'Bearer $apiKey',
          },
          {
            'model': model,
            'store': false,
            'input': [
              {
                'role': 'user',
                'content': [
                  if (isPdf)
                    {
                      'type': 'input_file',
                      'filename': 'receipt.pdf',
                      'file_data': 'data:$mimeType;base64,$data',
                    }
                  else
                    {
                      'type': 'input_image',
                      'image_url': 'data:$mimeType;base64,$data',
                    },
                  {'type': 'input_text', 'text': prompt},
                ],
              },
            ],
          },
        );
      case AiProvider.gemini:
        return ProviderRequest(
          GeminiFormat.url(model),
          {'content-type': 'application/json', 'x-goog-api-key': apiKey},
          {
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {
                    'inline_data': {'mime_type': mimeType, 'data': data},
                  },
                  {'text': prompt},
                ],
              },
            ],
            'generationConfig': {'responseMimeType': 'application/json'},
          },
        );
    }
  }
}
