import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:http/http.dart' as http;
import 'package:injectable/injectable.dart';

import '../../domain/assistant/ai_provider.dart';
import '../../domain/assistant/chat_entry.dart';
import '../../domain/failures.dart';
import '../../domain/repositories/assistant_repository.dart';
import 'anthropic_format.dart';
import 'gemini_format.dart';
import 'openai_format.dart';

/// Calls the chosen AI service directly from the device with the user's
/// own key. There is no Halia server in between.
@LazySingleton(as: AiChatClient)
class HttpAiChatClient implements AiChatClient {
  HttpAiChatClient(this._http);

  final http.Client _http;

  static const timeout = Duration(minutes: 3);

  @override
  Future<AssistantEntry> complete({
    required AiProvider provider,
    required String apiKey,
    required String model,
    required String system,
    required List<ChatEntry> history,
    required List<ToolSpec> tools,
  }) async {
    final format = providerFormat(provider);
    final request = format.request(
      apiKey: apiKey,
      model: model,
      system: system,
      history: history,
      tools: tools,
    );
    final json = await sendProviderRequest(_http, provider, request);
    return format.parse(json);
  }
}

/// The service's wire format for [provider].
ProviderFormat providerFormat(AiProvider provider) => switch (provider) {
  AiProvider.claude => const AnthropicFormat(),
  AiProvider.openai => const OpenAiFormat(),
  AiProvider.gemini => const GeminiFormat(),
};

/// Posts [request] and returns the 200 response's JSON. Throws a
/// [Failure] worded for the user on timeouts, network and HTTP errors.
Future<Map<String, Object?>> sendProviderRequest(
  http.Client client,
  AiProvider provider,
  ProviderRequest request,
) async {
  final http.Response response;
  try {
    response = await client
        .post(
          request.url,
          headers: request.headers,
          body: jsonEncode(request.body),
        )
        .timeout(HttpAiChatClient.timeout);
  } on TimeoutException {
    throw ServiceFailure(
      '${provider.label} took too long to answer. Try again.',
    );
  } on SocketException {
    throw const NetworkFailure();
  } on http.ClientException {
    throw const NetworkFailure();
  }
  final Object? json;
  try {
    json = jsonDecode(utf8.decode(response.bodyBytes));
  } on FormatException {
    throw ServiceFailure(
      '${provider.label} sent an unreadable answer (HTTP ${response.statusCode}).',
    );
  }
  if (response.statusCode != 200) {
    throw ServiceFailure(_errorText(provider, response.statusCode, json));
  }
  if (json is! Map<String, Object?>) {
    throw ServiceFailure('${provider.label} sent an unreadable answer.');
  }
  return json;
}

String _errorText(AiProvider p, int status, Object? json) {
  final detail = _detail(json);
  final why = switch (status) {
    400 => 'rejected the request',
    401 || 403 => 'did not accept your API key',
    404 => 'does not know that model',
    429 => 'says you hit a rate or spending limit',
    >= 500 => 'had a problem on its side',
    _ => 'returned an error',
  };
  return '${p.label} $why (HTTP $status)'
      '${detail == null ? '' : ': $detail'}';
}

String? _detail(Object? json) {
  if (json is Map) {
    final e = json['error'];
    if (e is Map && e['message'] is String) return e['message'] as String;
    if (e is String) return e;
  }
  if (json is List && json.isNotEmpty) return _detail(json.first);
  return null;
}

/// A request ready to send.
class ProviderRequest {
  const ProviderRequest(this.url, this.headers, this.body);

  final Uri url;
  final Map<String, String> headers;
  final Map<String, Object?> body;
}

/// Turns the conversation into one service's wire format and back.
abstract class ProviderFormat {
  const ProviderFormat();

  ProviderRequest request({
    required String apiKey,
    required String model,
    required String system,
    required List<ChatEntry> history,
    required List<ToolSpec> tools,
  });

  /// Reads a 200 response. Throws [ServiceFailure] when the service
  /// declined or stopped early.
  AssistantEntry parse(Map<String, Object?> json);
}

/// Parses a tool call's JSON-text arguments; bad JSON becomes empty args.
Map<String, Object?> decodeArgs(Object? v) {
  if (v is Map) return v.cast<String, Object?>();
  if (v is String && v.trim().isNotEmpty) {
    try {
      final d = jsonDecode(v);
      if (d is Map) return d.cast<String, Object?>();
    } on FormatException {
      return const {};
    }
  }
  return const {};
}

/// [args] as JSON text.
String jsonText(Map<String, Object?> args) => jsonEncode(args);
