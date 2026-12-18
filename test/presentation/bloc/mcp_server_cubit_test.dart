import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/repositories/assistant_repository.dart';
import 'package:halia/presentation/bloc/mcp/mcp_server_cubit.dart';
import 'package:mocktail/mocktail.dart';

class MockSettings extends Mock implements AssistantSettingsRepository {}

class MockHost extends Mock implements LocalMcpHost {}

void main() {
  late MockSettings settings;
  late MockHost host;
  final url = Uri.parse('http://127.0.0.1:47811/mcp');

  setUp(() {
    settings = MockSettings();
    host = MockHost();
    when(() => settings.getMcpEnabled()).thenAnswer((_) async => false);
    when(() => settings.getMcpToken()).thenAnswer((_) async => 'tok');
    when(() => settings.saveMcpEnabled(any())).thenAnswer((_) async {});
    when(
      () => host.start(
        port: any(named: 'port'),
        token: any(named: 'token'),
      ),
    ).thenAnswer((_) async => url);
    when(() => host.stop()).thenAnswer((_) async {});
  });

  McpServerCubit build() => McpServerCubit(settings, host);

  test('starts not loaded and off', () {
    final c = build();
    expect(c.state.loaded, isFalse);
    expect(c.state.running, isFalse);
  });

  blocTest<McpServerCubit, McpServerState>(
    'off by default: loads without starting',
    build: build,
    act: (c) => c.load(),
    expect: () => [const McpServerState(loaded: true, token: 'tok')],
    verify: (_) => verifyNever(
      () => host.start(
        port: any(named: 'port'),
        token: any(named: 'token'),
      ),
    ),
  );

  blocTest<McpServerCubit, McpServerState>(
    'when on, it starts at launch with the saved token',
    setUp: () =>
        when(() => settings.getMcpEnabled()).thenAnswer((_) async => true),
    build: build,
    act: (c) => c.load(),
    expect: () => [
      const McpServerState(loaded: true, enabled: true, token: 'tok'),
      McpServerState(loaded: true, enabled: true, token: 'tok', url: url),
    ],
    verify: (_) =>
        verify(() => host.start(port: McpServerCubit.port, token: 'tok')),
  );

  blocTest<McpServerCubit, McpServerState>(
    'a busy port is surfaced and the server shows as not running',
    setUp: () => when(
      () => host.start(
        port: any(named: 'port'),
        token: any(named: 'token'),
      ),
    ).thenThrow(const ServiceFailure('Port 47811 is in use')),
    build: build,
    seed: () => const McpServerState(loaded: true, token: 'tok'),
    act: (c) => c.setEnabled(true),
    expect: () => [
      const McpServerState(loaded: true, enabled: true, token: 'tok'),
      const McpServerState(
        loaded: true,
        enabled: true,
        token: 'tok',
        failure: ServiceFailure('Port 47811 is in use'),
      ),
    ],
  );

  blocTest<McpServerCubit, McpServerState>(
    'turning it off stops the server',
    build: build,
    seed: () =>
        McpServerState(loaded: true, enabled: true, token: 'tok', url: url),
    act: (c) => c.setEnabled(false),
    expect: () => [const McpServerState(loaded: true, token: 'tok')],
    verify: (_) {
      verify(() => settings.saveMcpEnabled(false));
      verify(() => host.stop());
    },
  );

  blocTest<McpServerCubit, McpServerState>(
    'a new token restarts the running server with it',
    setUp: () =>
        when(() => settings.renewMcpToken()).thenAnswer((_) async => 'tok2'),
    build: build,
    seed: () =>
        McpServerState(loaded: true, enabled: true, token: 'tok', url: url),
    act: (c) => c.renewToken(),
    expect: () => [
      McpServerState(loaded: true, enabled: true, token: 'tok2', url: url),
    ],
    verify: (_) => verify(
      () => host.start(
        port: any(named: 'port'),
        token: 'tok2',
      ),
    ),
  );

  blocTest<McpServerCubit, McpServerState>(
    'a keychain error on load is surfaced',
    setUp: () =>
        when(() => settings.getMcpEnabled())
            .thenThrow(const StorageFailure('keychain')),
    build: build,
    act: (c) => c.load(),
    expect: () => [
      isA<McpServerState>()
          .having((s) => s.loaded, 'loaded', true)
          .having((s) => s.failure, 'failure', isA<StorageFailure>()),
    ],
  );

  test('closing stops the server', () async {
    await build().close();
    verify(() => host.stop()).called(1);
  });
}
