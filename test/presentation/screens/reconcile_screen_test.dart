import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/ledger/account_ledger.dart';
import 'package:halia/domain/ledger/reconcile_sheet.dart';
import 'package:halia/domain/ledger/statement_parser.dart';
import 'package:halia/domain/models/expense.dart';
import 'package:halia/domain/models/reconciliation.dart';
import 'package:halia/domain/models/transfer.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/injection.dart';
import 'package:halia/presentation/bloc/ledger/ledger_bloc.dart';
import 'package:halia/presentation/bloc/ledger/statement_import_cubit.dart';
import 'package:halia/presentation/router/routes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'harness.dart';

class _MockLedger extends MockBloc<LedgerEvent, LedgerState>
    implements LedgerBloc {}

class _MockImport extends MockCubit<StatementImportState>
    implements StatementImportCubit {}

void main() {
  late _MockLedger ledger;
  late _MockImport import;

  setUpAll(() {
    Harness.registerFallbacks();
    registerFallbackValue(const LoadLedger(''));
    registerFallbackValue(Uint8List(0));
  });
  setUp(() {
    ledger = _MockLedger();
    import = _MockImport();
    when(() => import.state).thenReturn(const StatementImportState());
    getIt
      ..registerFactory<LedgerBloc>(() => ledger)
      ..registerFactory<StatementImportCubit>(() => import);
  });
  tearDown(() async {
    await getIt.unregister<LedgerBloc>();
    await getIt.unregister<StatementImportCubit>();
  });

  // Savings: starts at 110.50, 300 in on the 3rd, 100 and 10.50 out.
  final sheetLedger = AccountLedger.build(
    account: savings,
    expenses: [
      for (final (id, day, amount) in [('x1', 5, '100'), ('x2', 9, '10.50')])
        Expense(
          id: id,
          amount: php(amount),
          categoryId: 'c1',
          date: DateTime(2026, 11, day),
          note: 'Note $id',
          budgetId: '',
          accountId: 'a2',
        ),
    ],
    incomes: const [],
    transfers: [
      Transfer(
        id: 't1',
        fromAccountId: 'a1',
        toAccountId: 'a2',
        amount: php('300'),
        date: DateTime(2026, 11, 3),
      ),
    ],
    loanEntries: const [],
    trades: const [],
    reconciliations: const [],
  );
  Reconciliation recon(String ending, {bool open = true}) => Reconciliation(
    id: 'r1',
    accountId: 'a2',
    statementDate: DateTime(2026, 11, 30),
    endingBalance: php(ending),
    adjustment: php('0'),
    finishedAt: open ? null : DateTime(2026, 12),
  );
  ClearedEntry tick(String key, String amount) =>
      ClearedEntry(reconciliationId: 'r1', entryKey: key, amount: php(amount));
  LedgerLoaded state([
    List<Reconciliation> r = const [],
    List<ClearedEntry> c = const [],
  ]) => LedgerLoaded(
    ReconcileSheet.build(
      ledger: sheetLedger,
      reconciliations: r,
      cleared: c,
      today: DateTime(2027, 1, 5),
    ),
  );
  final everything = [
    tick('transfer:t1', '300'),
    tick('expense:x1', '-100'),
    tick('expense:x2', '-10.50'),
  ];

  Future<Harness> open(
    WidgetTester tester,
    LedgerState s, {
    String page = 'reconcile',
    Size size = const Size(390, 844),
    double textScale = 1,
    bool settle = true,
    String themeMode = 'light',
  }) async {
    when(() => ledger.state).thenReturn(s);
    final h = Harness(themeMode: themeMode);
    await h.pump(
      tester,
      location: '/wallet/accounts/a2/$page',
      size: size,
      textScale: textScale,
      settle: settle,
    );
    expect(tester.takeException(), isNull);
    return h;
  }

  testWidgets('a bank account opens its ledger, others their form', (
    tester,
  ) async {
    when(() => ledger.state).thenReturn(state());
    final h = Harness();
    await h.pump(tester, location: '/wallet');
    await tester.tap(find.text('Savings'));
    await tester.pumpAndSettle();
    expect(h.router.state.name, Routes.accountLedger.name);
    verify(() => ledger.add(const LoadLedger('a2'))).called(1);
    h.router.pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('E-wallet'));
    await tester.pumpAndSettle();
    expect(h.router.state.name, Routes.editAccount.name);
  });

  group('ledger', () {
    testWidgets('lists records with the balance after each', (tester) async {
      await open(tester, state(), page: 'ledger');
      expect(find.text('Never'), findsOneWidget);
      expect(find.text('Transfer from Wallet'), findsOneWidget);
      expect(find.text('Balance ₱410.50'), findsOneWidget);
      expect(find.text('Balance ₱310.50'), findsOneWidget);
      expect(find.text('Starting balance'), findsOneWidget);
      expect(find.text('₱110.50'), findsOneWidget);
      expect(find.text('Reconcile Nov 2026'), findsOneWidget);
    });

    testWidgets('is a table on a wide window, with status', (tester) async {
      await open(
        tester,
        state([recon('299', open: false)], everything),
        page: 'ledger',
        size: const Size(1280, 800),
        themeMode: 'dark',
      );
      expect(find.byType(MinimalTable), findsOneWidget);
      expect(find.text('Reconciled'), findsNWidgets(3));
      expect(find.textContaining('30 NOV 2026'), findsOneWidget);
      // 300 in the records against a statement of 299.
      expect(find.text('Reconciled records have changed'), findsOneWidget);
      await tester.tap(find.text('Not reconciled'));
      await tester.pumpAndSettle();
      expect(find.text('Everything is reconciled'), findsOneWidget);
    });

    testWidgets('the last statement can be reopened', (tester) async {
      await open(
        tester,
        state([recon('300', open: false)], everything),
        page: 'ledger',
      );
      expect(find.text('Reconciled records have changed'), findsNothing);
      await tester.tap(find.textContaining('Tap to reopen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reopen'));
      await tester.pumpAndSettle();
      verify(() => ledger.add(const ReopenReconciliation('r1'))).called(1);
    });

    testWidgets('lists the months, and starts the one tapped', (tester) async {
      final h = await open(tester, state(), page: 'ledger');
      expect(find.text('Nov 2026'), findsOneWidget);
      expect(find.text('Not done'), findsNWidgets(2));
      await tester.tap(find.text('Dec 2026'));
      await tester.pumpAndSettle();
      expect(h.router.state.name, Routes.reconcile.name);
      expect(h.router.state.uri.queryParameters, {'date': '2026-12-31'});
      await tester.enterText(find.byType(MinimalTextField).first, '300');
      await tester.tap(find.text('Start reconciling'));
      verify(
        () => ledger.add(
          StartReconciling(
            statementDate: DateTime(2026, 12, 31),
            endingBalance: php('300'),
          ),
        ),
      ).called(1);
    });

    testWidgets('a month in progress is the only one to open', (tester) async {
      final h = await open(tester, state([recon('300')]), page: 'ledger');
      expect(find.text('Continue reconciling'), findsOneWidget);
      await tester.tap(find.text('Dec 2026'));
      await tester.pumpAndSettle();
      expect(h.router.state.name, Routes.accountLedger.name);
      await tester.tap(find.text('Nov 2026'));
      await tester.pumpAndSettle();
      expect(h.router.state.name, Routes.reconcile.name);
    });

    testWidgets('shows that it is loading', (tester) async {
      await open(tester, const LedgerLoading(), page: 'ledger', settle: false);
      expect(find.byType(MinimalLoadingState), findsOneWidget);
    });

    testWidgets('an error can be retried', (tester) async {
      await open(
        tester,
        const LedgerError(StorageFailure('x')),
        page: 'ledger',
      );
      clearInteractions(ledger);
      await tester.tap(find.text('Try again'));
      verify(() => ledger.add(const LoadLedger('a2'))).called(1);
    });
  });

  group('start', () {
    testWidgets('needs an ending balance, then starts', (tester) async {
      await open(tester, state());
      await tester.tap(find.text('Start reconciling'));
      await tester.pumpAndSettle();
      expect(find.text('Enter an amount'), findsOneWidget);
      await tester.enterText(find.byType(MinimalTextField).first, '-1,300.5');
      await tester.tap(find.text('Start reconciling'));
      final event =
          verify(() => ledger.add(captureAny())).captured.last
              as StartReconciling;
      expect(event.endingBalance, php('-1300.50'));
      // The oldest month that isn't done, not the last one.
      expect(event.statementDate, DateTime(2026, 11, 30));
    });

    testWidgets('a read statement fills in its date and balance', (
      tester,
    ) async {
      whenListen(
        import,
        Stream.value(
          StatementImportState(
            fileName: 'nov.pdf',
            statement: StatementReading(
              lines: [
                StatementLine(
                  date: DateTime(2026, 11, 3),
                  amount: php('300'),
                  description: 'Transfer',
                ),
              ],
              endingBalance: php('300'),
              endDate: DateTime(2026, 11, 28),
            ),
          ),
        ),
        initialState: const StatementImportState(),
      );
      await open(tester, state());
      expect(find.text('nov.pdf'), findsOneWidget);
      await tester.tap(find.text('Start reconciling'));
      verify(
        () => ledger.add(
          StartReconciling(
            statementDate: DateTime(2026, 11, 28),
            endingBalance: php('300'),
          ),
        ),
      ).called(1);
    });
  });

  group('working', () {
    testWidgets('ticks by hand and will not finish early', (tester) async {
      await open(tester, state([recon('300')], everything.sublist(0, 2)));
      expect(find.text('₱10.50 still to explain'), findsOneWidget);
      await tester.tap(find.text('₱10.50 still to explain'));
      verifyNever(() => ledger.add(const FinishReconciling()));

      await tester.scrollUntilVisible(find.textContaining('Note x2'), 200);
      await tester.tap(find.textContaining('Note x2'));
      verify(() => ledger.add(const TickEntries({'expense:x2'}, ticked: true)))
          .called(1);
    });

    testWidgets('finishes when the two agree', (tester) async {
      await open(tester, state([recon('300')], everything));
      expect(find.text('Finish with an adjustment'), findsNothing);
      await tester.tap(find.text('Finish'));
      verify(() => ledger.add(const FinishReconciling())).called(1);
    });

    testWidgets('adjusting asks first', (tester) async {
      await open(tester, state([recon('299')], everything));
      await tester.tap(find.text('Finish with an adjustment'));
      await tester.pumpAndSettle();
      expect(find.textContaining('-₱1.00 away'), findsOneWidget);
      await tester.tap(find.text('Adjust and finish'));
      await tester.pumpAndSettle();
      verify(() => ledger.add(const FinishReconciling(adjust: true))).called(1);
    });

    testWidgets('a statement offers matches and what is missing', (
      tester,
    ) async {
      StatementLine line(int day, String amount, String what) => StatementLine(
        date: DateTime(2026, 11, day),
        amount: php(amount),
        description: what,
      );
      when(() => import.state).thenReturn(
        StatementImportState(
          fileName: 'nov.csv',
          statement: StatementReading(
            lines: [
              line(3, '300', 'In'),
              line(6, '-100', 'Shop'),
              line(28, '-15', 'InstaPay fee'),
            ],
            endingBalance: php('300'),
            endDate: DateTime(2026, 11, 30),
          ),
        ),
      );
      final h = await open(tester, state([recon('300')]));
      expect(find.text('2 records match the statement'), findsOneWidget);
      await tester.tap(find.text('Tick all matches'));
      verify(
        () => ledger.add(
          const TickEntries({'transfer:t1', 'expense:x1'}, ticked: true),
        ),
      ).called(1);
      expect(find.textContaining('Not on the statement'), findsOneWidget);

      // The missing fee becomes an expense, filled in.
      await tester.scrollUntilVisible(find.text('InstaPay fee'), 200);
      await tester.tap(find.text('InstaPay fee'));
      await tester.pumpAndSettle();
      expect(find.text('Income'), findsNothing);
      await tester.tap(find.text('Expense'));
      await tester.pumpAndSettle();
      expect(h.router.state.name, Routes.addExpense.name);
      expect(find.text('15.00'), findsOneWidget);
      expect(find.text('InstaPay fee'), findsOneWidget);
    });

    testWidgets('a locked file asks for its password', (tester) async {
      when(() => import.unlock(any())).thenAnswer((_) async {});
      when(() => import.state).thenReturn(
        StatementImportState(
          locked: LockedStatement(
            fileName: 'nov.pdf',
            bytes: Uint8List(0),
            currency: Currency.php,
            wasTried: true,
          ),
        ),
      );
      await open(tester, state([recon('300')]));
      expect(find.text("That password didn't open the file"), findsOneWidget);
      await tester.enterText(find.byType(MinimalTextField), 'sesame');
      await tester.ensureVisible(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      verify(() => import.unlock('sesame')).called(1);
    });

    testWidgets('says it is reconciled, and leaves', (tester) async {
      when(() => ledger.state).thenReturn(state());
      final h = Harness();
      await h.pump(tester, location: '/wallet/accounts/a2/ledger');
      whenListen(
        ledger,
        Stream.fromIterable([
          state([recon('300')], everything),
          state([recon('300', open: false)], everything),
        ]),
        initialState: state([recon('300')], everything),
      );
      await h.push(
        tester,
        Routes.reconcile.name,
        pathParameters: {'accountId': 'a2'},
      );
      expect(find.text('Reconciled to 30 Nov 2026'), findsOneWidget);
      expect(h.router.state.name, Routes.accountLedger.name);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    });

    testWidgets('fits at twice the text size', (tester) async {
      await open(tester, state([recon('299')], everything), textScale: 2);
      await open(
        tester,
        state([recon('299', open: false)], everything),
        page: 'ledger',
        textScale: 2,
      );
    });
  });
}
