import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/assistant/finance_tools.dart';
import 'package:halia/domain/assistant/mcp_protocol.dart';

import 'finance_fixture.dart';

void main() {
  final mcp = McpProtocol(() async => sampleSnapshot());

  Future<McpReply> send(
    Map<String, Object?> message, [
    Map<String, String> headers = const {},
  ]) => mcp.handle(headers, jsonEncode({'jsonrpc': '2.0', ...message}));

  Map result(McpReply r) => r.body!['result'] as Map;

  group('initialize era (2025-11-25 and earlier)', () {
    test('initialize agrees a version and names the server', () async {
      final r = await send({
        'id': 1,
        'method': 'initialize',
        'params': {'protocolVersion': '2025-06-18', 'capabilities': {}},
      });
      expect(r.status, 200);
      expect(result(r)['protocolVersion'], '2025-06-18');
      expect((result(r)['serverInfo'] as Map)['name'], 'halia');
      expect(result(r)['capabilities'], contains('tools'));
    });

    test('an unknown version gets the newest legacy one', () async {
      final r = await send({
        'id': 1,
        'method': 'initialize',
        'params': {'protocolVersion': '2024-11-05'},
      });
      expect(result(r)['protocolVersion'], '2025-11-25');
    });

    test('notifications are accepted with no body', () async {
      final r = await send({'method': 'notifications/initialized'});
      expect(r.status, 202);
      expect(r.body, isNull);
    });

    test('tools/list offers every tool, read-only', () async {
      final r = await send({'id': 2, 'method': 'tools/list'});
      final tools = (result(r)['tools'] as List).cast<Map>();
      expect(tools.map((t) => t['name']), [
        for (final s in FinanceTools.specs) s.name,
      ]);
      expect(
        tools.every((t) => (t['annotations'] as Map)['readOnlyHint'] == true),
        isTrue,
      );
    });

    test('tools/call runs a tool on the data', () async {
      final r = await send({
        'id': 3,
        'method': 'tools/call',
        'params': {
          'name': 'summarize',
          'arguments': {'group_by': 'category'},
        },
      });
      final text = ((result(r)['content'] as List).single as Map)['text'];
      expect(jsonDecode(text as String)['total'], '500.25');
      expect(result(r).containsKey('isError'), isFalse);
    });

    test('a bad tool call is a tool error the model can read', () async {
      final r = await send({
        'id': 4,
        'method': 'tools/call',
        'params': {'name': 'query_sql', 'arguments': {}},
      });
      expect(r.status, 200);
      expect(result(r)['isError'], true);
    });

    test('unknown methods and junk are JSON-RPC errors', () async {
      final r = await send({'id': 5, 'method': 'resources/list'});
      expect((r.body!['error'] as Map)['code'], -32601);
      final junk = await mcp.handle(const {}, 'not json');
      expect(junk.status, 400);
      expect((junk.body!['error'] as Map)['code'], -32700);
    });
  });

  group('stateless era (2026-07-28)', () {
    Map<String, Object?> meta(String v) => {
      '_meta': {
        'io.modelcontextprotocol/protocolVersion': v,
        'io.modelcontextprotocol/clientCapabilities': {},
      },
    };

    test('server/discover lists versions and capabilities', () async {
      final r = await send(
        {'id': 'd', 'method': 'server/discover', 'params': meta('2026-07-28')},
        {'mcp-protocol-version': '2026-07-28', 'mcp-method': 'server/discover'},
      );
      expect(r.status, 200);
      expect(result(r)['resultType'], 'complete');
      expect(result(r)['supportedVersions'], contains('2026-07-28'));
      expect(result(r)['supportedVersions'], contains('2025-11-25'));
    });

    test('tools/call carries resultType and serverInfo', () async {
      final r = await send(
        {
          'id': 7,
          'method': 'tools/call',
          'params': {'name': 'get_loans', ...meta('2026-07-28')},
        },
        {'mcp-protocol-version': '2026-07-28', 'mcp-method': 'tools/call'},
      );
      expect(result(r)['resultType'], 'complete');
      expect(
        result(r)['_meta'],
        contains('io.modelcontextprotocol/serverInfo'),
      );
    });

    test('tools/list is cacheable', () async {
      final r = await send({
        'id': 8,
        'method': 'tools/list',
        'params': meta('2026-07-28'),
      });
      expect(result(r)['ttlMs'], isPositive);
      expect(result(r)['cacheScope'], 'private');
    });

    test('an unsupported version is refused with the supported list', () async {
      final r = await send({
        'id': 9,
        'method': 'tools/list',
        'params': meta('2099-01-01'),
      });
      expect(r.status, 400);
      final error = r.body!['error'] as Map;
      expect(error['code'], -32022);
      expect((error['data'] as Map)['supported'], contains('2026-07-28'));
    });

    test('headers that disagree with the body are refused', () async {
      final r = await send(
        {'id': 10, 'method': 'tools/list', 'params': meta('2026-07-28')},
        {'mcp-protocol-version': '2026-07-28', 'mcp-method': 'tools/call'},
      );
      expect(r.status, 400);
      expect((r.body!['error'] as Map)['code'], -32020);
    });

    test('unknown methods are 404', () async {
      final r = await send({
        'id': 11,
        'method': 'prompts/list',
        'params': meta('2026-07-28'),
      });
      expect(r.status, 404);
    });
  });
}
