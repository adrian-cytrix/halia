import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/ledger/account_ledger.dart';
import 'package:halia/domain/ledger/reconcile_sheet.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/models/expense.dart';
import 'package:halia/domain/models/reconciliation.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/repositories/account_repository.dart';
import 'package:halia/domain/repositories/expense_repository.dart';
import 'package:halia/domain/repositories/income_repository.dart';
import 'package:halia/domain/repositories/loan_repository.dart';
import 'package:halia/domain/repositories/reconciliation_repository.dart';
import 'package:halia/domain/repositories/stock_repository.dart';
import 'package:halia/presentation/bloc/ledger/ledger_bloc.dart';
import 'package:mocktail/mocktail.dart';

class _Accounts extends Mock implements AccountRepository {}

class _Expenses extends Mock implements ExpenseRepository {}

class _Incomes extends Mock implements IncomeRepository {}

class _Loans extends Mock implements LoanRepository {}

class _Stocks extends Mock implements StockRepository {}

class _Reconciliations extends Mock implements ReconciliationRepository {}

void main() {
  late _Accounts accounts;
  late _Expenses expenses;
  late _Incomes incomes;
  late _Loans loans;
  late _Stocks stocks;
  late _Reconciliations recons;

  Money m(String s) => Money.parse(s, Currency.php);
  final bank = Account(
    id: 'a1',
    name: 'Bank',
    type: AccountType.bank,
    balance: m('900'),
    iconKey: 'building-bank',
    colorHex: 0,
  );
  final lunch = Expense(
    id: 'e1',
    amount: m('100'),
    categoryId: 'food',
    date: DateTime(2026, 11, 3),
    budgetId: '',
    accountId: 'a1',
  );
  Reconciliation open(String ending) => Reconciliation(
    id: 'r1',
    accountId: 'a1',
    statementDate: DateTime(2026, 11, 30),
    endingBalance: m(ending),
    adjustment: m('0'),
  );
  final tick = ClearedEntry(
    reconciliationId: 'r1',
    entryKey: 'expense:e1',
    amount: m('-100'),
  );

  setUpAll(() {
    registerFallbackValue(m('0'));
    registerFallbackValue(<LedgerEntry>[]);
    registerFallbackValue(DateTime(2026));
  });

  setUp(() {
    accounts = _Accounts();
    expenses = _Expenses();
    incomes = _Incomes();
    loans = _Loans();
    stocks = _Stocks();
    recons = _Reconciliations();
    when(accounts.watchAccounts).thenAnswer((_) => Stream.value([bank]));
    when(accounts.watchTransfers).thenAnswer((_) => Stream.value([]));
    when(expenses.watchAllExpenses).thenAnswer((_) => Stream.value([lunch]));
    when(incomes.watchAllIncomes).thenAnswer((_) => Stream.value([]));
    when(loans.watchEntries).thenAnswer((_) => Stream.value([]));
    when(stocks.watchTransactions).thenAnswer((_) => Stream.value([]));
  });

  void reconciliations(
    List<Reconciliation> r, [
    List<ClearedEntry> c = const [],
  ]) {
    when(() => recons.watchReconciliations('a1'))
        .thenAnswer((_) => Stream.value(r));
    when(() => recons.watchCleared('a1')).thenAnswer((_) => Stream.value(c));
  }

  LedgerBloc build() => LedgerBloc(
    accounts,
    expenses,
    incomes,
    loans,
    stocks,
    recons,
    const Clock(),
  );

  Future<LedgerBloc> loaded() async {
    final b = build()..add(const LoadLedger('a1'));
    await b.stream.firstWhere((s) => s is LedgerLoaded);
    return b;
  }

  blocTest<LedgerBloc, LedgerState>(
    'loads the ledger with its running balance',
    setUp: () => reconciliations([]),
    build: build,
    act: (b) => b.add(const LoadLedger('a1')),
    expect: () => [
      isA<LedgerLoading>(),
      isA<LedgerLoaded>()
          .having((s) => s.sheet.ledger.opening, 'opening', m('1000'))
          .having((s) => s.sheet.open, 'open', isNull),
    ],
  );

  blocTest<LedgerBloc, LedgerState>(
    'says so when the account is gone',
    setUp: () {
      reconciliations([]);
      when(accounts.watchAccounts).thenAnswer((_) => Stream.value([]));
    },
    build: build,
    act: (b) => b.add(const LoadLedger('a1')),
    expect: () => [isA<LedgerLoading>(), const LedgerMissing()],
  );

  blocTest<LedgerBloc, LedgerState>(
    'a failing stream becomes an error',
    setUp: () {
      reconciliations([]);
      when(expenses.watchAllExpenses)
          .thenAnswer((_) => Stream.error(const StorageFailure('x')));
    },
    build: build,
    act: (b) => b.add(const LoadLedger('a1')),
    expect: () => [isA<LedgerLoading>(), isA<LedgerError>()],
  );

  test('start and ticks go to the repository', () async {
    reconciliations([open('900')]);
    when(() => recons.setCleared(any(), any(), cleared: any(named: 'cleared')))
        .thenAnswer((_) async {});
    when(
      () => recons.start(
        accountId: any(named: 'accountId'),
        statementDate: any(named: 'statementDate'),
        endingBalance: any(named: 'endingBalance'),
      ),
    ).thenAnswer((_) async {});
    final b = await loaded();
    b
      ..add(
        StartReconciling(
          statementDate: DateTime(2026, 11, 30),
          endingBalance: m('900'),
        ),
      )
      ..add(const TickEntries({'expense:e1', 'expense:other'}, ticked: true));
    await pumpEventQueue();
    verify(
      () => recons.start(
        accountId: 'a1',
        statementDate: DateTime(2026, 11, 30),
        endingBalance: m('900'),
      ),
    ).called(1);
    final entries =
        verify(() => recons.setCleared('r1', captureAny(), cleared: true))
                .captured
                .single
            as List<LedgerEntry>;
    expect(entries.map((e) => e.key), ['expense:e1']);
    await b.close();
  });

  void allowFinish() => when(
    () => recons.finish(
      any(),
      ticked: any(named: 'ticked'),
      adjustment: any(named: 'adjustment'),
    ),
  ).thenAnswer((_) async {});

  test('finishes with no adjustment when the two agree', () async {
    reconciliations([open('900')], [tick]);
    allowFinish();
    final b = await loaded();
    b.add(const FinishReconciling());
    await pumpEventQueue();
    verify(
      () => recons.finish(
        'r1',
        ticked: any(named: 'ticked', that: hasLength(1)),
        adjustment: m('0'),
      ),
    ).called(1);
    await b.close();
  });

  test('will not finish with a difference unless told to adjust', () async {
    reconciliations([open('889.50')], [tick]);
    allowFinish();
    final b = await loaded();
    b.add(const FinishReconciling());
    await pumpEventQueue();
    expect((b.state as LedgerLoaded).failure, isA<ValidationFailure>());
    verifyNever(
      () => recons.finish(
        any(),
        ticked: any(named: 'ticked'),
        adjustment: any(named: 'adjustment'),
      ),
    );
    b.add(const FinishReconciling(adjust: true));
    await pumpEventQueue();
    verify(
      () => recons.finish(
        'r1',
        ticked: any(named: 'ticked'),
        adjustment: m('-10.50'),
      ),
    ).called(1);
    await b.close();
  });

  test('a failed write keeps the ledger and carries the failure', () async {
    reconciliations([open('900')]);
    when(() => recons.discard(any()))
        .thenThrow(const StorageFailure('discard'));
    final b = await loaded();
    b.add(const DiscardReconciling());
    await pumpEventQueue();
    final s = b.state as LedgerLoaded;
    expect(s.failure, isA<StorageFailure>());
    expect(
      s.sheet.statusOf(s.sheet.ledger.rows.single.entry),
      EntryStatus.uncleared,
    );
    await b.close();
  });

  test('closing stops listening', () async {
    reconciliations([]);
    final source = StreamController<List<Expense>>();
    when(expenses.watchAllExpenses).thenAnswer((_) => source.stream);
    final b = build()..add(const LoadLedger('a1'));
    await pumpEventQueue();
    expect(source.hasListener, isTrue);
    await b.close();
    expect(source.hasListener, isFalse);
  });
}
