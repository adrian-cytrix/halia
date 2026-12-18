import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:injectable/injectable.dart';

import '../../domain/assistant/mcp_protocol.dart';
import '../../domain/failures.dart';
import '../../domain/repositories/assistant_repository.dart';

/// Serves [McpProtocol] over HTTP on 127.0.0.1 while Halia is open.
///
/// Only this computer can connect. Requests need the bearer token, and a
/// browser Origin other than localhost is refused (DNS rebinding). The
/// server only reads: every tool works on a fresh read-only snapshot.
@Scope('session')
@LazySingleton(as: LocalMcpHost, dispose: disposeLocalMcpServer)
class LocalMcpServer implements LocalMcpHost {
  LocalMcpServer(FinanceSnapshotSource source)
    : _protocol = McpProtocol(source.load);

  final McpProtocol _protocol;
  HttpServer? _server;
  String _token = '';

  static const path = '/mcp';
  static const maxBody = 1 << 20;

  @override
  Future<Uri> start({required int port, required String token}) async {
    await stop();
    _token = token;
    try {
      _server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    } on SocketException {
      throw ServiceFailure(
        'Port $port is in use by another program. Close it, or Halia if '
        'it is open twice, and try again.',
      );
    }
    _server!.listen(_serve, onError: (_) {});
    return Uri(
      scheme: 'http',
      host: '127.0.0.1',
      port: _server!.port,
      path: path,
    );
  }

  @override
  Future<void> stop() async {
    final s = _server;
    _server = null;
    await s?.close(force: true);
  }

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    try {
      if (request.uri.path != path) {
        return await _send(response, 404);
      }
      final origin = request.headers.value('origin');
      if (origin != null && !_isLocalOrigin(origin)) {
        return await _send(response, 403);
      }
      final auth = request.headers.value(HttpHeaders.authorizationHeader);
      if (auth != 'Bearer $_token') {
        response.headers.set('WWW-Authenticate', 'Bearer realm="halia"');
        return await _send(response, 401, {
          'jsonrpc': '2.0',
          'error': {
            'code': -32001,
            'message':
                'Missing or wrong token. Copy it from Halia > Settings > '
                'Connect AI apps.',
          },
        });
      }
      if (request.method != 'POST') {
        response.headers.set(HttpHeaders.allowHeader, 'POST');
        return await _send(response, 405);
      }
      final bytes = <int>[];
      await for (final chunk in request) {
        bytes.addAll(chunk);
        if (bytes.length > maxBody) return await _send(response, 413);
      }
      final headers = <String, String>{};
      request.headers.forEach((name, values) {
        headers[name.toLowerCase()] = values.join(',');
      });
      final reply = await _protocol.handle(headers, utf8.decode(bytes));
      return await _send(response, reply.status, reply.body);
    } catch (_) {
      return await _send(response, 500);
    }
  }

  static bool _isLocalOrigin(String origin) {
    final host = Uri.tryParse(origin)?.host;
    return host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '[::1]' ||
        host == '::1';
  }

  static Future<void> _send(
    HttpResponse response,
    int status, [
    Map<String, Object?>? body,
  ]) async {
    response.statusCode = status;
    if (body != null) {
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode(body));
    }
    await response.close();
  }
}

/// get_it disposer: closes the port when the session scope pops.
FutureOr<void> disposeLocalMcpServer(LocalMcpHost host) => host.stop();
