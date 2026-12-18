import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/assistant/local_mcp_server.dart';
import 'package:halia/domain/assistant/finance_snapshot.dart';
import 'package:halia/domain/repositories/assistant_repository.dart';
import 'package:http/http.dart' as http;

import '../../domain/assistant/finance_fixture.dart';

class FixtureSource implements FinanceSnapshotSource {
  @override
  Future<FinanceSnapshot> load() async => sampleSnapshot();
}

void main() {
  late LocalMcpServer server;
  late Uri url;
  const token = 'halia_test';

  setUp(() async {
    server = LocalMcpServer(FixtureSource());
    url = await server.start(port: 0, token: token);
  });

  tearDown(() => server.stop());

  Future<http.Response> post(
    Object body, {
    Map<String, String> headers = const {'authorization': 'Bearer $token'},
  }) => http.post(
    url,
    headers: {'content-type': 'application/json', ...headers},
    body: jsonEncode(body),
  );

  const list = {'jsonrpc': '2.0', 'id': 1, 'method': 'tools/list'};

  test('listens on 127.0.0.1 only', () {
    expect(url.host, '127.0.0.1');
    expect(url.path, '/mcp');
  });

  test('answers an authorised request', () async {
    final r = await post(list);
    expect(r.statusCode, 200);
    expect(r.headers['content-type'], contains('application/json'));
    expect((jsonDecode(r.body)['result']['tools'] as List), isNotEmpty);
  });

  test('refuses a missing or wrong token', () async {
    expect((await post(list, headers: const {})).statusCode, 401);
    final wrong = await post(
      list,
      headers: const {'authorization': 'Bearer nope'},
    );
    expect(wrong.statusCode, 401);
  });

  test('refuses web pages from other sites', () async {
    final r = await post(
      list,
      headers: const {
        'authorization': 'Bearer $token',
        'origin': 'https://evil.example',
      },
    );
    expect(r.statusCode, 403);
    final local = await post(
      list,
      headers: const {
        'authorization': 'Bearer $token',
        'origin': 'http://localhost:3000',
      },
    );
    expect(local.statusCode, 200);
  });

  test('GET is not allowed and other paths are not found', () async {
    final get = await http.get(
      url,
      headers: const {'authorization': 'Bearer $token'},
    );
    expect(get.statusCode, 405);
    final other = await http.post(
      url.replace(path: '/other'),
      headers: const {'authorization': 'Bearer $token'},
    );
    expect(other.statusCode, 404);
  });

  test('stop closes the port', () async {
    await server.stop();
    expect(() => post(list), throwsA(isA<http.ClientException>()));
  });
}
