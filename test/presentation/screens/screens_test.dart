import 'package:flutter/widgets.dart' show Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/income.dart';
import 'package:halia/domain/models/stock_transaction.dart';
import 'package:halia/presentation/bloc/stocks/stocks_state.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/models/market_mover.dart';
import 'package:halia/domain/models/loan.dart';
import 'package:halia/domain/models/loan_entry.dart';
import 'package:halia/domain/models/transfer.dart';
import 'package:halia/presentation/bloc/account/account_bloc.dart';
import 'package:halia/presentation/bloc/budget/budget_bloc.dart';
import 'package:halia/presentation/bloc/expense/expense_bloc.dart';
import 'package:halia/presentation/bloc/income/income_bloc.dart';
import 'package:halia/presentation/bloc/loan/loan_bloc.dart';
import 'package:halia/presentation/bloc/settings/settings_bloc.dart';
import 'package:halia/presentation/bloc/transfer/transfer_bloc.dart';
import 'package:halia/presentation/router/routes.dart';
import 'package:halia/presentation/screens/budgets_screen.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'harness.dart';

const _pages = {
  'dashboard': '/dashboard',
  'wallet': '/wallet',
  'history': '/history',
  'invest': '/stocks',
  'settings': '/settings',
  'budgets': '/budgets',
  'budget': '/budgets/b1',
  'analytics': '/analytics',
  'expense categories': '/settings/categories/expenses',
  'income categories': '/settings/categories/incomes',
  'new expense': '/expenses/new',
  'new income': '/incomes/new',
  'new account': '/wallet/accounts/new',
  'transfer': '/wallet/transfer',
  'trade': '/stocks/trade',
  'loans': '/loans',
  'loan': '/loans/l1',
  'new loan': '/loans/new',
  'edit loan': '/loans/l1/edit',
  'link loan records': '/loans/l1/link',
};

void main() {
  setUpAll(Harness.registerFallbacks);

  for (final MapEntry(key: name, value: path) in _pages.entries) {
    for (final mode in ['light', 'dark']) {
      testWidgets('$name renders in $mode mode', (tester) async {
        final h = Harness(themeMode: mode);
        await h.pump(tester, location: path);
        expect(tester.takeException(), isNull);
        expect(find.byType(MinimalScaffold), findsWidgets);
      });
    }
    testWidgets('$name has no overflow at 2x text', (tester) async {
      final h = Harness();
      await h.pump(tester, location: path, textScale: 2);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('dashboard shows loading while expenses load', (tester) async {
    final h = Harness();
    when(() => h.expenses.state).thenReturn(const ExpenseLoading());
    await h.pump(tester, settle: false);
    expect(find.byType(MinimalLoadingState), findsOneWidget);
  });

  testWidgets('dashboard shows the month and budgets', (tester) async {
    final h = Harness();
    await h.pump(tester);
    expect(find.text('NET THIS MONTH'), findsOneWidget);
    expect(find.byType(BudgetTile), findsOneWidget);
  });

  testWidgets('dashboard with no budgets offers to create one', (tester) async {
    final h = Harness();
    when(() => h.budgets.state).thenReturn(const BudgetLoaded([]));
    await h.pump(tester);
    await tester.scrollUntilVisible(find.text('New budget'), 200);
    expect(find.text('No budgets yet'), findsOneWidget);
    await tester.tap(find.text('New budget'));
    await tester.pumpAndSettle();
    expect(find.text('Save budget'), findsOneWidget);
  });

  testWidgets('history error retries the load', (tester) async {
    final h = Harness();
    when(() => h.expenses.state)
        .thenReturn(const ExpenseError(StorageFailure('read')));
    await h.pump(tester, location: '/history');
    expect(find.byType(MinimalErrorState), findsOneWidget);
    clearInteractions(h.expenses);
    await tester.tap(
      find.descendant(
        of: find.byType(MinimalErrorState),
        matching: find.byType(MinimalButton),
      ),
    );
    verify(() => h.expenses.add(const LoadAllExpenses())).called(1);
  });

  testWidgets('history with nothing shows an empty state', (tester) async {
    final h = Harness();
    when(() => h.expenses.state).thenReturn(const ExpenseLoaded([]));
    when(() => h.incomes.state).thenReturn(const IncomeLoaded([]));
    when(() => h.transfers.state).thenReturn(const TransferLoaded([]));
    await h.pump(tester, location: '/history');
    expect(find.text('Nothing here yet'), findsOneWidget);
  });

  testWidgets('the tab bar switches tabs', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await tester.tap(find.text('Wallet').first);
    await tester.pumpAndSettle();
    expect(h.router.state.uri.path, Routes.wallet.path);
    await tester.tap(find.text('Settings').first);
    await tester.pumpAndSettle();
    expect(h.router.state.uri.path, Routes.settings.path);
  });

  testWidgets('settings deletes local data after confirming', (tester) async {
    final h = Harness();
    await h.pump(tester, location: '/settings');
    await tester.ensureVisible(find.text('Delete my data on this device'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete my data on this device'));
    await tester.pumpAndSettle();
    expect(find.text('Delete all data?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    verify(() => h.session.deleteLocalData()).called(1);
  });

  testWidgets('settings changes the appearance', (tester) async {
    final h = Harness();
    await h.pump(tester, location: '/settings');
    await tester.tap(find.text('Dark'));
    await tester.pump();
    verify(() => h.settings.add(const UpdateThemeMode('dark'))).called(1);
  });

  testWidgets('history shows transfers with both accounts', (tester) async {
    final h = Harness();
    await h.pump(tester, location: '/history');
    expect(find.text('Wallet to Savings'), findsOneWidget);

    await tester.tap(find.text('Transfers'));
    await tester.pumpAndSettle();
    expect(find.text('Wallet to Savings'), findsOneWidget);
    expect(find.text('Lunch', findRichText: true), findsNothing);
  });

  testWidgets('a transfer can be deleted from history', (tester) async {
    final h = Harness();
    await h.pump(tester, location: '/history');
    await tester.tap(find.text('Wallet to Savings'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this transfer?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    verify(() => h.transfers.add(const DeleteTransfer('t1'))).called(1);
  });

  testWidgets('a transfer records its date and note', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.transfer.name);
    await tester.tap(find.widgetWithText(MinimalSelect<String>, 'From'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wallet').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MinimalSelect<String>, 'To'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Savings').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(MinimalTextField).first, '50');
    await tester.enterText(find.byType(MinimalTextField).last, 'Rent');
    await tester.tap(find.widgetWithText(MinimalButton, 'Transfer'));
    await tester.pumpAndSettle();
    final event =
        verify(() => h.accounts.add(captureAny())).captured.last
            as TransferFunds;
    expect(event.fromAccountId, 'a1');
    expect(event.toAccountId, 'a2');
    expect(event.amount, php('50'));
    expect(event.note, 'Rent');
    expect(event.date, isNotNull);
  });

  testWidgets('a recovered transfer shows that its amount is unknown', (
    tester,
  ) async {
    final h = Harness();
    when(() => h.transfers.state).thenReturn(
      TransferLoaded([
        Transfer(
          id: 'recovered-1',
          fromAccountId: 'a1',
          toAccountId: 'a2',
          amount: php('0'),
          date: today,
        ),
      ]),
    );
    await h.pump(tester, location: '/history');
    expect(find.textContaining('Amount not recorded'), findsOneWidget);
    await tester.tap(find.text('Wallet to Savings'));
    await tester.pumpAndSettle();
    expect(find.text('Not recorded'), findsOneWidget);
  });

  testWidgets("a transfer's note can be edited", (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(
      tester,
      Routes.editTransfer.name,
      pathParameters: {'transferId': 't1'},
    );
    expect(find.text('Payday'), findsOneWidget);
    await tester.enterText(find.byType(MinimalTextField), 'Salary');
    await tester.tap(find.widgetWithText(MinimalButton, 'Save'));
    await tester.pumpAndSettle();
    final event =
        verify(() => h.transfers.add(captureAny())).captured.last
            as UpdateTransferDetails;
    expect(event.id, 't1');
    expect(event.note, 'Salary');
    expect(event.date, toSavings.date);
  });

  testWidgets('loans list owed and paid-off loans with the total left', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester, location: '/loans');
    expect(find.text('Gemma'), findsOneWidget);
    expect(find.text('₱6,000.00 left'), findsOneWidget);
    expect(find.text('Paid off'), findsWidgets);
    expect(find.text('STILL OWED'), findsOneWidget);
  });

  testWidgets('a loan shows its payments and bills the lender paid', (
    tester,
  ) async {
    final h = Harness();
    when(() => h.loans.state).thenReturn(
      LoanLoaded(
        [gemma, sam],
        entries: [
          LoanEntry(
            id: 'r1',
            loanId: 'l1',
            kind: LoanEntryKind.repay,
            accountId: 'a1',
            amount: php('2000'),
            date: today,
          ),
        ],
      ),
    );
    when(() => h.expenses.state).thenReturn(
      ExpenseLoaded([
        lunch.copyWith(
          loanId: 'l1',
          budgetId: '',
          accountId: '',
          paidByLender: true,
        ),
      ]),
    );
    await h.pump(tester, location: '/loans/l1');
    expect(find.text('Payment'), findsOneWidget);
    expect(find.text('Bill paid by Gemma'), findsOneWidget);
    expect(find.text('₱8,000.00'), findsWidgets);
  });

  testWidgets('deleting a loan asks first', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.loan.name, pathParameters: {'loanId': 'l1'});
    await tester.tap(find.bySemanticsLabel('Delete loan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    final event =
        verify(() => h.loans.add(captureAny())).captured.last as DeleteLoan;
    expect(event.id, 'l1');
  });

  testWidgets('the dashboard lists loans still owed', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await tester.scrollUntilVisible(find.text('Gemma'), 200);
    expect(find.text('Sam'), findsNothing);
  });

  testWidgets('a loan with no amount yet is listed as owed, not paid off', (
    tester,
  ) async {
    final h = Harness();
    when(() => h.loans.state).thenReturn(
      LoanLoaded([
        Loan(
          id: 'l3',
          name: 'New loan',
          opening: php('0'),
          openingDate: today,
          monthlyPayment: php('3725'),
          dueDay: 30,
        ),
      ]),
    );
    await h.pump(tester, location: '/loans');
    expect(find.text('No amount yet'), findsOneWidget);
    expect(find.text('PAID OFF'), findsNothing);
  });

  testWidgets('past expenses can be linked to a loan', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(
      tester,
      Routes.linkLoanRecords.name,
      pathParameters: {'loanId': 'l1'},
    );
    await tester.tap(find.textContaining('Lunch').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move 1'));
    await tester.pumpAndSettle();
    final event =
        verify(() => h.loans.add(captureAny())).captured.last
            as ConvertLoanRecords;
    expect(event.loanId, 'l1');
    expect(event.expenseIds, {'e1'});
    expect(event.incomeIds, isEmpty);
  });

  testWidgets('history lists loan payments, left out of the month net', (
    tester,
  ) async {
    final h = Harness();
    when(() => h.loans.state).thenReturn(
      LoanLoaded(
        [gemma, sam],
        entries: [
          LoanEntry(
            id: 'r1',
            loanId: 'l1',
            kind: LoanEntryKind.repay,
            accountId: 'a1',
            amount: php('2000'),
            date: today,
          ),
        ],
      ),
    );
    when(() => h.expenses.state).thenReturn(const ExpenseLoaded([]));
    when(() => h.incomes.state).thenReturn(const IncomeLoaded([]));
    when(() => h.transfers.state).thenReturn(const TransferLoaded([]));
    await h.pump(tester, location: '/history');
    expect(find.text('Paid Gemma'), findsOneWidget);
    // The repayment isn't spending, so the month's net stays at zero.
    expect(find.textContaining('₱2,000.00'), findsOneWidget);
  });

  group('hide amounts', () {
    for (final (name, location) in [
      ('Home', '/dashboard'),
      ('Wallet', '/wallet'),
      ('Loans', '/loans'),
      ('Invest', '/stocks'),
      ('Assets', '/assets'),
    ]) {
      testWidgets('$name masks every amount when hidden', (tester) async {
        final h = Harness();
        when(() => h.settings.state).thenReturn(
          const SettingsState(
            themeMode: 'light',
            hideAmounts: true,
            loaded: true,
          ),
        );
        await h.pump(tester, location: location);
        final texts = [
          for (final w in tester.widgetList<Text>(find.byType(Text)))
            w.data ?? w.textSpan?.toPlainText() ?? '',
        ];
        expect(texts.where((t) => RegExp(r'₱\s*-?[0-9]').hasMatch(t)), isEmpty);
        expect(texts.where((t) => t.contains('₱*****')), isNotEmpty);
        expect(find.bySemanticsLabel('Show amounts'), findsOneWidget);
      });
    }

    testWidgets('the eye button hides amounts', (tester) async {
      final h = Harness();
      await h.pump(tester);
      expect(find.textContaining('₱*****'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Hide amounts'));
      await tester.pump();
      verify(() => h.settings.add(const SetHideAmounts(true))).called(1);
    });
  });

  testWidgets('market movers switch between gainers and losers', (
    tester,
  ) async {
    final h = Harness();
    MarketMover m(String sym, double pct) => MarketMover(
      symbol: sym,
      name: '$sym Corp',
      currentPrice: Decimal.parse('1.5'),
      changePrice: Decimal.parse('0.1'),
      changePercent: pct,
    );
    when(() => h.stocks.state).thenReturn(
      StocksState(
        marketMovers: MarketMoversData(
          isMarketOpen: false,
          lastTradeTime: DateTime(2026, 11, 24),
          topGainers: [m('UPA', 9.5)],
          topLosers: [m('DOWNB', -7.25)],
        ),
      ),
    );
    await h.pump(tester, location: '/stocks');
    await tester.tap(find.text('Market'));
    await tester.pumpAndSettle();
    expect(find.text('UPA'), findsOneWidget);
    expect(find.text('DOWNB'), findsNothing);
    await tester.tap(find.text('Top losers (1)'));
    await tester.pumpAndSettle();
    expect(find.text('DOWNB'), findsOneWidget);
    expect(find.text('UPA'), findsNothing);
  });

  testWidgets('Invest hides shares and average cost too', (tester) async {
    final h = Harness();
    when(() => h.settings.state).thenReturn(
      const SettingsState(themeMode: 'light', hideAmounts: true, loaded: true),
    );
    when(() => h.stocks.state).thenReturn(
      StocksState(
        portfolioTransactions: [
          StockTransaction(
            id: 't1',
            symbol: 'NIKL',
            shares: 3300,
            price: Decimal.parse('4.6564'),
            averageCost: Decimal.parse('4.6564'),
            type: StockTransactionType.buy,
            date: DateTime(2026, 11, 1),
            accountId: '',
            totalWithFees: Money.parse('15366.20', Currency.php),
          ),
        ],
      ),
    );
    await h.pump(tester, location: '/stocks');
    expect(find.textContaining('3300'), findsNothing);
    expect(find.textContaining('4.6564'), findsNothing);
    expect(find.textContaining('***** shares'), findsOneWidget);
  });

  testWidgets('Invest lists cash dividends', (tester) async {
    final h = Harness();
    when(() => h.incomes.state).thenReturn(
      IncomeLoaded([
        salary,
        Income(
          id: 'd1',
          amount: php('125.50'),
          categoryId: 'inc_c5',
          date: DateTime.now(),
          accountId: 'a1',
          stockSymbol: 'COL',
        ),
      ]),
    );
    await h.pump(tester, location: '/stocks');
    expect(find.text('COL dividend'), findsOneWidget);
    expect(find.text('Received this year'), findsOneWidget);
    expect(find.text('₱125.50'), findsOneWidget);
  });
}
