import 'dart:convert';

import 'finance_snapshot.dart';
import 'finance_tools.dart';

/// One HTTP answer from the MCP endpoint.
class McpReply {
  const McpReply(this.status, [this.body]);

  final int status;

  /// JSON-RPC message, or null for an empty body (202, 405).
  final Map<String, Object?>? body;
}

/// The Model Context Protocol over Streamable HTTP, for Halia's own local
/// server: the read-only [FinanceTools] offered to AI apps on this computer
/// (Claude Desktop, Claude Code, ChatGPT desktop, Codex, Gemini CLI).
///
/// Speaks both eras: the stateless 2026-07-28 revision (per-request `_meta`,
/// `server/discover`) and the earlier `initialize` handshake (2025-03-26 to
/// 2025-11-25), so older and newer clients both connect. No sessions, no
/// server-initiated messages, JSON responses only.
class McpProtocol {
  McpProtocol(this._load, {this.serverVersion = '1.0.0'});

  final Future<FinanceSnapshot> Function() _load;
  final String serverVersion;

  static const modern = '2026-07-28';
  static const legacy = ['2025-11-25', '2025-06-18', '2025-03-26'];
  static const supported = [modern, ...legacy];

  static const _metaVersion = 'io.modelcontextprotocol/protocolVersion';
  static const _metaServerInfo = 'io.modelcontextprotocol/serverInfo';

  static const instructions =
      "Read-only access to the user's Halia personal finance data (accounts, "
      'expenses, incomes, transfers, loans, budgets, PSE stocks, personal '
      'assets). Start with get_overview. Amounts are decimal strings in the '
      "currency shown; dates are the user's local YYYY-MM-DD. Transfers and "
      'loan borrowing/repayments are not income or spending. This server '
      'cannot change data: the user makes changes in the Halia app.';

  Map<String, Object?> get _serverInfo => {
    'name': 'halia',
    'title': 'Halia',
    'version': serverVersion,
  };

  /// Handles one POST [body]. [headers] are lower-case names.
  Future<McpReply> handle(Map<String, String> headers, String body) async {
    final Object? message;
    try {
      message = jsonDecode(body);
    } on FormatException {
      return McpReply(400, _error(null, -32700, 'Parse error'));
    }
    if (message is! Map<String, Object?> || message['jsonrpc'] != '2.0') {
      return McpReply(400, _error(null, -32600, 'Invalid Request'));
    }
    final id = message['id'];
    final method = message['method'];
    if (method is! String) {
      // A response or junk: clients must not send responses.
      return McpReply(400, _error(id, -32600, 'Invalid Request'));
    }
    final params = message['params'] is Map
        ? (message['params'] as Map).cast<String, Object?>()
        : const <String, Object?>{};
    if (!message.containsKey('id')) {
      // Notifications (notifications/initialized, cancelled): accepted.
      return const McpReply(202);
    }

    final meta = params['_meta'] is Map ? params['_meta'] as Map : const {};
    final bodyVersion = meta[_metaVersion];
    final headerVersion = headers['mcp-protocol-version'];
    final isModern = bodyVersion is String || headerVersion == modern;

    if (isModern) {
      if (bodyVersion is String &&
          headerVersion != null &&
          headerVersion != bodyVersion) {
        return McpReply(
          400,
          _error(id, -32020, 'Header mismatch: MCP-Protocol-Version'),
        );
      }
      final v = bodyVersion is String ? bodyVersion : headerVersion;
      if (v != modern) {
        return McpReply(
          400,
          _error(id, -32022, 'Unsupported protocol version $v', {
            'supported': supported,
            'requested': v,
          }),
        );
      }
      final headerMethod = headers['mcp-method'];
      if (headerMethod != null && headerMethod != method) {
        return McpReply(400, _error(id, -32020, 'Header mismatch: Mcp-Method'));
      }
      return _modern(id, method, params);
    }
    return _legacy(id, method, params);
  }

  Future<McpReply> _modern(
    Object? id,
    String method,
    Map<String, Object?> params,
  ) async {
    Map<String, Object?> done(Map<String, Object?> result) => _result(id, {
      'resultType': 'complete',
      ...result,
      '_meta': {_metaServerInfo: _serverInfo},
    });
    switch (method) {
      case 'server/discover':
        return McpReply(
          200,
          done({
            'supportedVersions': supported,
            'capabilities': _capabilities,
            'instructions': instructions,
            'ttlMs': 3600000,
            'cacheScope': 'private',
          }),
        );
      case 'tools/list':
        return McpReply(
          200,
          done({'tools': _tools, 'ttlMs': 3600000, 'cacheScope': 'private'}),
        );
      case 'tools/call':
        return McpReply(200, done(await _call(params)));
      default:
        return McpReply(404, _error(id, -32601, 'Method not found: $method'));
    }
  }

  Future<McpReply> _legacy(
    Object? id,
    String method,
    Map<String, Object?> params,
  ) async {
    switch (method) {
      case 'initialize':
        final asked = params['protocolVersion'];
        return McpReply(
          200,
          _result(id, {
            'protocolVersion': legacy.contains(asked) ? asked : legacy.first,
            'capabilities': _capabilities,
            'serverInfo': _serverInfo,
            'instructions': instructions,
          }),
        );
      case 'ping':
        return McpReply(200, _result(id, const {}));
      case 'tools/list':
        return McpReply(200, _result(id, {'tools': _tools}));
      case 'tools/call':
        return McpReply(200, _result(id, await _call(params)));
      default:
        return McpReply(200, _error(id, -32601, 'Method not found: $method'));
    }
  }

  static const _capabilities = {
    'tools': {'listChanged': false},
  };

  static final _tools = [
    for (final t in FinanceTools.specs)
      {
        'name': t.name,
        'title': _titles[t.name],
        'description': t.description,
        'inputSchema': t.schema,
        'annotations': const {
          'readOnlyHint': true,
          'destructiveHint': false,
          'idempotentHint': true,
          'openWorldHint': false,
        },
      },
  ];

  static const _titles = {
    'get_overview': 'Overview',
    'search_transactions': 'Search transactions',
    'summarize': 'Summarize spending or income',
    'cash_flow': 'Monthly cash flow',
    'get_budgets': 'Budgets',
    'get_loans': 'Loans',
    'get_portfolio': 'Stock portfolio',
    'get_assets': 'Personal assets',
  };

  /// A tool result; a failing tool is an `isError` result, not a JSON-RPC
  /// error, so the model can read what went wrong.
  Future<Map<String, Object?>> _call(Map<String, Object?> params) async {
    final name = params['name'];
    final args = params['arguments'] is Map
        ? (params['arguments'] as Map).cast<String, Object?>()
        : const <String, Object?>{};
    Map<String, Object?> text(String s, {bool error = false}) => {
      'content': [
        {'type': 'text', 'text': s},
      ],
      if (error) 'isError': true,
    };
    if (name is! String) return text('Missing tool name.', error: true);
    try {
      final tools = FinanceTools(await _load());
      return text(
        const JsonEncoder.withIndent(' ').convert(tools.run(name, args)),
      );
    } on ArgumentError catch (e) {
      return text('${e.message}', error: true);
    } catch (e) {
      return text('The tool failed: $e', error: true);
    }
  }

  static Map<String, Object?> _result(Object? id, Map<String, Object?> r) => {
    'jsonrpc': '2.0',
    'id': id,
    'result': r,
  };

  static Map<String, Object?> _error(
    Object? id,
    int code,
    String message, [
    Object? data,
  ]) => {
    'jsonrpc': '2.0',
    'id': ?id,
    'error': {'code': code, 'message': message, 'data': ?data},
  };
}
