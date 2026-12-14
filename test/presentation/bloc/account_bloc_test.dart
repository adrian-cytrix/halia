import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/repositories/account_repository.dart';
import 'package:halia/presentation/bloc/account/account_bloc.dart';
import 'package:mocktail/mocktail.dart';

class _MockAccountRepository extends Mock implements AccountRepository {}

void main() {
  const php = Currency.php;
  late _MockAccountRepository repo;

  final wallet = Account(
    id: 'a1',
    name: 'Wallet',
    type: AccountType.wallet,
    balance: Money.fromMinor(150000, php),
    iconKey: 'wallet',
    colorHex: 0xFF000000,
  );

  setUpAll(() {
    registerFallbackValue(wallet);
    registerFallbackValue(Money.zero(php));
  });

  setUp(() => repo = _MockAccountRepository());

  AccountBloc build() => AccountBloc(repo);

  test('initial state is loading', () {
    expect(build().state, const AccountLoading());
  });

  blocTest<AccountBloc, AccountState>(
    'emits Loaded when accounts stream',
    setUp: () =>
        when(() => repo.watchAccounts())
            .thenAnswer((_) => Stream.value([wallet])),
    build: build,
    act: (b) => b.add(const LoadAccounts()),
    expect: () => [
      const AccountLoading(),
      AccountLoaded([wallet]),
    ],
  );

  blocTest<AccountBloc, AccountState>(
    'emits Loaded with an empty list',
    setUp: () =>
        when(() => repo.watchAccounts())
            .thenAnswer((_) => Stream.value(const [])),
    build: build,
    act: (b) => b.add(const LoadAccounts()),
    expect: () => [const AccountLoading(), const AccountLoaded([])],
  );

  blocTest<AccountBloc, AccountState>(
    'emits Error when the stream fails',
    setUp: () => when(() => repo.watchAccounts())
        .thenAnswer((_) => Stream.error(const StorageFailure('watchAccounts'))),
    build: build,
    act: (b) => b.add(const LoadAccounts()),
    expect: () => [
      const AccountLoading(),
      isA<AccountError>().having(
        (s) => s.failure,
        'failure',
        isA<StorageFailure>(),
      ),
    ],
  );

  blocTest<AccountBloc, AccountState>(
    'transfer is one repository call with the exact amount',
    setUp: () => when(
      () => repo.transfer(
        fromId: any(named: 'fromId'),
        toId: any(named: 'toId'),
        amount: any(named: 'amount'),
      ),
    ).thenAnswer((_) async {}),
    build: build,
    act: (b) => b.add(
      TransferFunds(
        fromAccountId: 'a1',
        toAccountId: 'a2',
        amount: Money.parse('0.10', php),
      ),
    ),
    expect: () => <AccountState>[],
    verify: (_) => verify(
      () => repo.transfer(
        fromId: 'a1',
        toId: 'a2',
        amount: Money.fromMinor(10, php),
      ),
    ).called(1),
  );

  blocTest<AccountBloc, AccountState>(
    'a failed transfer surfaces a failure instead of being swallowed',
    setUp: () {
      when(() => repo.watchAccounts())
          .thenAnswer((_) => Stream.value([wallet]));
      when(
        () => repo.transfer(
          fromId: any(named: 'fromId'),
          toId: any(named: 'toId'),
          amount: any(named: 'amount'),
        ),
      ).thenThrow(const ValidationFailure('Insufficient funds.'));
    },
    build: build,
    act: (b) async {
      b.add(const LoadAccounts());
      await Future<void>.delayed(Duration.zero);
      b.add(
        TransferFunds(
          fromAccountId: 'a1',
          toAccountId: 'a2',
          amount: Money.parse('5', php),
        ),
      );
    },
    expect: () => [
      const AccountLoading(),
      AccountLoaded([wallet]),
      isA<AccountLoaded>()
          .having((s) => s.failure, 'failure', isA<ValidationFailure>())
          .having((s) => s.failureSeq, 'failureSeq', 1),
    ],
  );

  blocTest<AccountBloc, AccountState>(
    'double submit of a transfer makes one call (droppable)',
    setUp: () => when(
      () => repo.transfer(
        fromId: any(named: 'fromId'),
        toId: any(named: 'toId'),
        amount: any(named: 'amount'),
      ),
    ).thenAnswer((_) => Future<void>.delayed(const Duration(milliseconds: 20))),
    build: build,
    act: (b) {
      final e = TransferFunds(
        fromAccountId: 'a1',
        toAccountId: 'a2',
        amount: Money.parse('1', php),
      );
      b
        ..add(e)
        ..add(e);
    },
    wait: const Duration(milliseconds: 50),
    verify: (_) => verify(
      () => repo.transfer(
        fromId: any(named: 'fromId'),
        toId: any(named: 'toId'),
        amount: any(named: 'amount'),
      ),
    ).called(1),
  );

  test('close cancels the accounts subscription', () async {
    final controller = StreamController<List<Account>>();
    when(() => repo.watchAccounts()).thenAnswer((_) => controller.stream);
    final bloc = build()..add(const LoadAccounts());
    await Future<void>.delayed(Duration.zero);
    expect(controller.hasListener, isTrue);
    await bloc.close();
    expect(controller.hasListener, isFalse);
    await controller.close();
  });
}
