import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/repositories/session_gateway.dart';
import 'package:halia/presentation/bloc/session/session_cubit.dart';
import 'package:mocktail/mocktail.dart';

class _MockGateway extends Mock implements SessionGateway {}

void main() {
  late _MockGateway gateway;

  setUp(() {
    gateway = _MockGateway();
    when(() => gateway.close()).thenAnswer((_) async {});
  });

  test('starts opening, then ready once the database opens', () async {
    when(() => gateway.open()).thenAnswer((_) async {});
    final cubit = SessionCubit(gateway);
    expect(cubit.state, const SessionOpening());
    await cubit.start();
    expect(cubit.state, const SessionReady());
    verify(() => gateway.open()).called(1);
    await cubit.close();
    verify(() => gateway.close()).called(1);
  });

  test('a failed open reports the failure and can be retried', () async {
    when(() => gateway.open()).thenThrow(const StorageFailure('open'));
    final cubit = SessionCubit(gateway);
    await cubit.start();
    expect(cubit.state, isA<SessionFailed>());

    when(() => gateway.open()).thenAnswer((_) async {});
    await cubit.start();
    expect(cubit.state, const SessionReady());
    await cubit.close();
  });

  test('delete my data deletes the file and reopens an empty one', () async {
    when(() => gateway.open()).thenAnswer((_) async {});
    when(() => gateway.deleteLocalData()).thenAnswer((_) async {});
    final cubit = SessionCubit(gateway);
    await cubit.start();
    final states = <SessionState>[];
    final sub = cubit.stream.listen(states.add);
    await cubit.deleteLocalData();
    await Future<void>.delayed(Duration.zero);
    expect(states, [const SessionOpening(), const SessionReady()]);
    verifyInOrder([() => gateway.deleteLocalData(), () => gateway.open()]);
    await sub.cancel();
    await cubit.close();
  });
}
