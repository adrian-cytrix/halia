import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/presentation/bloc/mcp/mcp_server_cubit.dart';
import 'package:halia/presentation/router/routes.dart';
import 'package:halia/presentation/screens/connect_ai_apps_screen.dart';
import 'package:mocktail/mocktail.dart';

import 'harness.dart';

void main() {
  setUpAll(Harness.registerFallbacks);

  testWidgets('off: a switch and no setup', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.connectAiApps.name);
    expect(find.text('Let AI apps read my data'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);
    expect(find.text('Claude Desktop'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('on: shows the address and setup with the token', (tester) async {
    final h = Harness();
    when(() => h.mcp.state).thenReturn(
      McpServerState(
        loaded: true,
        enabled: true,
        token: 'halia_secret',
        url: Uri.parse('http://127.0.0.1:47811/mcp'),
      ),
    );
    await h.pump(tester, size: const Size(1280, 2400));
    await h.push(tester, Routes.connectAiApps.name);
    expect(find.textContaining('http://127.0.0.1:47811/mcp'), findsWidgets);
    expect(find.text('Claude Desktop'), findsOneWidget);
    expect(find.text('Gemini CLI'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('every setup carries the address and the token', () {
    for (final g in setupGuides('http://127.0.0.1:47811/mcp', 'tok')) {
      expect(g.code, contains('http://127.0.0.1:47811/mcp'));
      expect(g.code, contains('Bearer tok'));
    }
  });
}
