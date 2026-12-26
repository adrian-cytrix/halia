import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/savings_challenge.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/repositories/savings_repository.dart';
import 'package:halia/presentation/bloc/savings/savings_bloc.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepository extends Mock implements SavingsRepository {}

void main() {
  late _MockRepository repo;
  final c = SavingsChallenge(
    id: 'c1',
    name: 'Ipon',
    method: SavingsMethod.up,
    currency: Currency.php,
    startOn: DateTime(2027),
    endOn: DateTime(2027, 12, 31),
  );
  const failure = ValidationFailure('Insufficient funds.');

  setUp(() => repo = _MockRepository());

  blocTest<SavingsBloc, SavingsState>(
    'loads challenges',
    setUp: () =>
        when(repo.watchChallenges).thenAnswer((_) => Stream.value([c])),
    build: () => SavingsBloc(repo),
    act: (b) => b.add(const LoadSavings()),
    expect: () => [
      const SavingsLoading(),
      SavingsLoaded([c]),
    ],
  );

  blocTest<SavingsBloc, SavingsState>(
    'loads none',
    setUp: () =>
        when(repo.watchChallenges).thenAnswer((_) => Stream.value(const [])),
    build: () => SavingsBloc(repo),
    act: (b) => b.add(const LoadSavings()),
    expect: () => [const SavingsLoading(), const SavingsLoaded([])],
  );

  blocTest<SavingsBloc, SavingsState>(
    'shows a failed load',
    setUp: () =>
        when(repo.watchChallenges).thenAnswer((_) => Stream.error(failure)),
    build: () => SavingsBloc(repo),
    act: (b) => b.add(const LoadSavings()),
    expect: () => [const SavingsLoading(), const SavingsError(failure)],
  );

  blocTest<SavingsBloc, SavingsState>(
    'ticks and clears',
    setUp: () {
      when(() => repo.tick('c1', 3)).thenAnswer((_) async {});
      when(() => repo.untick('c1', 3)).thenAnswer((_) async {});
    },
    build: () => SavingsBloc(repo),
    act: (b) => b
      ..add(const TickSavings('c1', 3, ticked: true))
      ..add(const TickSavings('c1', 3, ticked: false)),
    verify: (_) =>
        verifyInOrder([() => repo.tick('c1', 3), () => repo.untick('c1', 3)]),
  );

  blocTest<SavingsBloc, SavingsState>(
    'a failed tick keeps the challenges and tells why',
    setUp: () => when(() => repo.tick('c1', 3)).thenThrow(failure),
    build: () => SavingsBloc(repo),
    seed: () => SavingsLoaded([c]),
    act: (b) => b.add(const TickSavings('c1', 3, ticked: true)),
    expect: () => [
      SavingsLoaded([c], failure: failure, failureSeq: 1),
    ],
  );
}
