import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart' show Scrollable;
import 'package:halia/domain/models/loan_entry.dart';
import 'package:halia/domain/models/stock_transaction.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/presentation/bloc/assistant/assistant_bloc.dart';
import 'package:halia/presentation/bloc/attachment/attachment_bloc.dart';
import 'package:halia/presentation/bloc/budget/budget_bloc.dart';
import 'package:halia/presentation/bloc/expense/expense_bloc.dart';
import 'package:halia/presentation/bloc/income/income_bloc.dart';
import 'package:halia/domain/receipts/receipt_parser.dart';
import 'package:halia/presentation/bloc/loan/loan_bloc.dart';
import 'package:halia/presentation/bloc/receipt/receipt_scan_cubit.dart';
import 'package:halia/presentation/bloc/stocks/stocks_event.dart';
import 'package:halia/presentation/bloc/stocks/stocks_state.dart';
import 'package:halia/presentation/icons.dart';
import 'package:halia/presentation/router/routes.dart';
import 'package:halia/presentation/screens/dashboard_screen.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'harness.dart';

void main() {
  setUpAll(Harness.registerFallbacks);

  Future<void> pickFirstOption(
    WidgetTester tester,
    String label,
    String option,
  ) async {
    await tester.tap(find.widgetWithText(MinimalSelect<String>, label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  testWidgets('a budget can be created and the form pops back', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.addBudget.name);
    expect(tester.takeException(), isNull);

    await tester.enterText(find.byType(MinimalTextField).at(0), 'Groceries');
    await tester.enterText(find.byType(MinimalTextField).at(1), '500');
    await tester.tap(find.text('Save budget'));
    await tester.pumpAndSettle();

    final event =
        verify(() => h.budgets.add(captureAny())).captured.last as AddBudget;
    expect(event.budget.name, 'Groceries');
    expect(event.budget.targetAmount, php('500'));
    expect(find.byType(DashboardScreen), findsOneWidget);
  });

  testWidgets('an expense saves without a budget', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.addExpense.name);
    expect(find.text('Budget (optional)'), findsOneWidget);

    await tester.enterText(find.byType(MinimalTextField).first, '12.50');
    await pickFirstOption(tester, 'Pay from', 'Wallet');
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();

    final event =
        verify(() => h.expenses.add(captureAny())).captured.last as AddExpense;
    expect(event.expense.budgetId, '');
    expect(event.expense.amount, Money.parse('12.50', Currency.php));
    expect(event.expense.accountId, 'a1');
    expect(find.byType(DashboardScreen), findsOneWidget);
  });

  testWidgets('an expense with a bad amount shows an error and does not save', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.addExpense.name);

    await tester.enterText(find.byType(MinimalTextField).first, '1.234');
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a number with at most 2 decimals'), findsOneWidget);
    verifyNever(() => h.expenses.add(any(that: isA<AddExpense>())));
  });

  testWidgets('editing an expense loads it and can delete it', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(
      tester,
      Routes.editExpense.name,
      pathParameters: {'expenseId': lunch.id},
    );
    expect(find.text('120.50'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    final event =
        verify(() => h.expenses.add(captureAny())).captured.last
            as DeleteExpense;
    expect(event.id, lunch.id);
  });

  testWidgets('a loan saves its starting balance and due day', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.addLoan.name);
    await tester.enterText(find.byType(MinimalTextField).at(0), 'Nelia');
    await tester.tap(find.text('Save loan'));
    await tester.pumpAndSettle();
    expect(
      find.text('Enter how much you owe (0 if you will link the borrowing)'),
      findsOneWidget,
    );
    verifyNever(() => h.loans.add(any(that: isA<AddLoan>())));
    await tester.enterText(find.byType(MinimalTextField).at(1), '10000');
    final due = find.widgetWithText(
      MinimalSelect<int>,
      'Payment due every month on (optional)',
    );
    await tester.scrollUntilVisible(
      due,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(due);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('The 15th'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('The 15th'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save loan'));
    await tester.pumpAndSettle();
    final event =
        verify(() => h.loans.add(captureAny())).captured.last as AddLoan;
    expect(event.loan.name, 'Nelia');
    expect(event.loan.opening, php('10000'));
    expect(event.loan.dueDay, 15);
    expect(event.loan.monthlyPayment, isNull);
  });

  testWidgets('a new loan received into an account records the borrowing', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.addLoan.name);
    await tester.enterText(find.byType(MinimalTextField).at(0), 'Sam');
    await tester.enterText(find.byType(MinimalTextField).at(1), '3000');
    await pickFirstOption(tester, 'Money received into (optional)', 'Wallet');
    expect(find.text('Received on'), findsOneWidget);
    await tester.tap(find.text('Save loan'));
    await tester.pumpAndSettle();

    final event =
        verify(() => h.loans.add(captureAny())).captured.last as AddLoan;
    expect(event.loan.opening, php('0'));
    final b = event.firstBorrowing!;
    expect(b.kind, LoanEntryKind.borrow);
    expect(b.amount, php('3000'));
    expect(b.accountId, 'a1');
    expect(b.loanId, event.loan.id);
    verifyNever(() => h.incomes.add(any()));
  });

  testWidgets('Pay records a repayment and interest as an expense', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.payLoan.name, pathParameters: {'loanId': 'l1'});
    expect(find.textContaining('Pay Gemma'), findsOneWidget);
    await tester.enterText(find.byType(MinimalTextField).at(0), '500');
    await pickFirstOption(tester, 'Paid from', 'Wallet');
    await tester.enterText(find.byType(MinimalTextField).at(1), '25');
    await tester.tap(find.text('Save payment'));
    await tester.pumpAndSettle();
    final entry =
        (verify(() => h.loans.add(captureAny())).captured.last as AddLoanEntry)
            .entry;
    expect(entry.kind, LoanEntryKind.repay);
    expect(entry.amount, php('500'));
    expect(entry.accountId, 'a1');
    final interest =
        (verify(() => h.expenses.add(captureAny())).captured.last as AddExpense)
            .expense;
    expect(interest.amount, php('25'));
    expect(interest.loanId, '');
  });

  testWidgets('an expense the lender paid needs no account', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.addExpense.name);
    await tester.enterText(find.byType(MinimalTextField).first, '3725');
    await pickFirstOption(tester, 'Who paid?', 'Gemma paid it directly');
    expect(find.text('Pay from'), findsNothing);
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();
    final e =
        (verify(() => h.expenses.add(captureAny())).captured.last as AddExpense)
            .expense;
    expect(e.paidByLender, isTrue);
    expect(e.accountId, '');
    expect(e.loanId, 'l1');
  });

  testWidgets('shares already owned can be added without an account', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.trade.name);
    await tester.enterText(find.byType(MinimalTextField).at(0), 'nikl');
    await tester.enterText(find.byType(MinimalTextField).at(1), '4.6564');
    await tester.enterText(find.byType(MinimalTextField).at(2), '3300');
    await pickFirstOption(tester, 'Pay from', 'Shares I already own');
    expect(find.text('Average cost per share (PHP)'), findsOneWidget);
    await tester.tap(find.text('Add holding'));
    await tester.pumpAndSettle();
    final e =
        verify(() => h.stocks.add(captureAny())).captured.last
            as ExecuteStockTrade;
    expect(e.existingHolding, isTrue);
    expect(e.symbol, 'NIKL');
    expect(e.shares, 3300);
  });

  testWidgets('a saved trade can be edited and deleted', (tester) async {
    final h = Harness();
    final col = StockTransaction(
      id: 't-col',
      symbol: 'COL',
      shares: 3200,
      price: Decimal.parse('0.889'),
      averageCost: Decimal.parse('0.889'),
      type: StockTransactionType.buy,
      date: DateTime(2026, 11, 1),
      accountId: 'a1',
      totalWithFees: php('2853.19'),
    );
    when(() => h.stocks.state)
        .thenReturn(StocksState(portfolioTransactions: [col]));
    await h.pump(tester);
    await h.push(
      tester,
      Routes.editTrade.name,
      pathParameters: {'tradeId': 't-col'},
    );
    expect(find.text('Edit trade'), findsOneWidget);
    expect(find.text('0.889'), findsOneWidget);
    expect(find.text('3200'), findsOneWidget);
    await tester.enterText(find.byType(MinimalTextField).at(1), '0.8776');
    await pickFirstOption(tester, 'Pay from', 'Shares I already own');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    final e =
        verify(() => h.stocks.add(captureAny())).captured.last
            as ExecuteStockTrade;
    expect(e.id, 't-col');
    expect(e.replacesExisting, isTrue);
    expect(e.existingHolding, isTrue);
    expect(e.price, Decimal.parse('0.8776'));

    await h.push(
      tester,
      Routes.editTrade.name,
      pathParameters: {'tradeId': 't-col'},
    );
    await tester.tap(find.bySemanticsLabel('Delete trade'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    final d =
        verify(() => h.stocks.add(captureAny())).captured.last
            as DeleteStockTrade;
    expect(d.id, 't-col');
  });

  testWidgets('a buy can take the exact total from the broker', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.trade.name);
    await tester.enterText(find.byType(MinimalTextField).at(0), 'col');
    await tester.enterText(find.byType(MinimalTextField).at(1), '0.8776');
    await tester.enterText(find.byType(MinimalTextField).at(2), '3200');
    await pickFirstOption(tester, 'Pay from', 'Wallet');
    await tester.enterText(find.byType(MinimalTextField).at(3), '2808.26');
    await tester.pumpAndSettle();
    expect(find.textContaining('As you entered it'), findsOneWidget);
    await tester.tap(find.text('Record buy'));
    await tester.pumpAndSettle();
    final e =
        verify(() => h.stocks.add(captureAny())).captured.last
            as ExecuteStockTrade;
    expect(e.total, php('2808.26'));
    expect(e.accountId, 'a1');
  });

  testWidgets('a stock dividend needs only the number of free shares', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.trade.name);
    await tester.enterText(find.byType(MinimalTextField).at(0), 'col');
    await pickFirstOption(tester, 'Pay from', 'Stock dividend (free shares)');
    expect(find.text('Price per share (PHP)').hitTestable(), findsNothing);
    await tester.enterText(
      find.widgetWithText(MinimalTextField, 'Free shares received'),
      '1200',
    );
    await tester.pump();
    await tester.tap(find.text('Add free shares'));
    await tester.pumpAndSettle();
    final e =
        verify(() => h.stocks.add(captureAny())).captured.last
            as ExecuteStockTrade;
    expect(e.stockDividend, isTrue);
    expect(e.shares, 1200);
    expect(e.accountId, '');
  });

  testWidgets('a cash dividend is saved as income tagged with the stock', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    await h.push(tester, Routes.cashDividend.name);
    await tester.enterText(find.byType(MinimalTextField).at(0), 'col');
    await tester.enterText(find.byType(MinimalTextField).at(1), '125.50');
    await pickFirstOption(tester, 'Received into', 'Wallet');
    await tester.tap(find.text('Record dividend'));
    await tester.pumpAndSettle();
    final income =
        (verify(() => h.incomes.add(captureAny())).captured.last as AddIncome)
            .income;
    expect(income.stockSymbol, 'COL');
    expect(income.amount, php('125.50'));
    expect(income.accountId, 'a1');
    expect(income.note, 'Cash dividend · COL');
  });

  testWidgets('a stock dividend can be edited', (tester) async {
    final h = Harness();
    final free = StockTransaction(
      id: 'sd1',
      symbol: 'COL',
      shares: 1200,
      price: Decimal.zero,
      averageCost: Decimal.zero,
      type: StockTransactionType.buy,
      date: DateTime(2026, 11, 11),
      accountId: '',
      totalWithFees: php('0'),
    );
    when(() => h.stocks.state)
        .thenReturn(StocksState(portfolioTransactions: [free]));
    await h.pump(tester);
    await h.push(
      tester,
      Routes.editTrade.name,
      pathParameters: {'tradeId': 'sd1'},
    );
    expect(find.text('Free shares received'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(MinimalTextField, 'Free shares received'),
      '1300',
    );
    await tester.pump();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    final e =
        verify(() => h.stocks.add(captureAny())).captured.last
            as ExecuteStockTrade;
    expect(e.stockDividend, isTrue);
    expect(e.replacesExisting, isTrue);
    expect(e.shares, 1300);
  });

  group('attachments', () {
    Future<Harness> openLunch(WidgetTester tester) async {
      final h = Harness();
      await h.pump(tester);
      await h.push(
        tester,
        Routes.editExpense.name,
        pathParameters: {'expenseId': lunch.id},
      );
      await tester.ensureVisible(find.text('lunch-receipt.pdf'));
      await tester.pumpAndSettle();
      return h;
    }

    testWidgets('an expense lists its receipt and opens it', (tester) async {
      final h = await openLunch(tester);
      expect(find.text('Attach another file'), findsOneWidget);
      await tester.tap(find.text('lunch-receipt.pdf'));
      await tester.pumpAndSettle();
      final event =
          verify(() => h.attachments.add(captureAny())).captured.last
              as OpenAttachment;
      expect(event.attachment, lunchReceipt);
    });

    testWidgets('a removed receipt is deleted only on save', (tester) async {
      final h = await openLunch(tester);
      await tester.tap(find.bySemanticsLabel('Remove lunch-receipt.pdf'));
      await tester.pumpAndSettle();
      expect(find.text('lunch-receipt.pdf'), findsNothing);
      expect(find.text('Attach a receipt'), findsOneWidget);
      verifyNever(() => h.attachments.add(any()));

      await tester.tap(find.text('Save expense'));
      await tester.pumpAndSettle();
      final event =
          verify(() => h.attachments.add(captureAny())).captured.last
              as DeleteAttachments;
      expect(event.ids, ['f1']);
    });

    testWidgets('deleting the expense deletes its files', (tester) async {
      final h = await openLunch(tester);
      await tester.tap(find.bySemanticsLabel('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      final event =
          verify(() => h.attachments.add(captureAny())).captured.last
              as DeleteAttachmentsOf;
      expect(event.ownerId, lunch.id);
    });

    testWidgets('a new income offers to attach a payslip', (tester) async {
      final h = Harness();
      await h.pump(tester);
      await h.push(tester, Routes.addIncome.name);
      await tester.ensureVisible(find.text('Attach a payslip'));
      expect(find.text('Attach a payslip'), findsOneWidget);
      expect(find.text('Choose an image or PDF'), findsOneWidget);
    });

    testWidgets('history marks records that have files', (tester) async {
      final h = Harness();
      await h.pump(tester, location: '/history');
      expect(find.byIcon(LucideIcons.paperclip), findsOneWidget);
    });

    testWidgets('a read receipt fills in the amount, date and note', (
      tester,
    ) async {
      final h = Harness();
      final scans = StreamController<ReceiptScanState>();
      addTearDown(scans.close);
      whenListen(
        h.receipts,
        scans.stream,
        initialState: const ReceiptScanIdle(),
      );
      await h.pump(tester);
      await h.push(tester, Routes.addExpense.name);
      await tester.ensureVisible(find.text('Read a receipt'));
      expect(find.text('Read a receipt'), findsOneWidget);

      scans.add(
        ReceiptScanRead(
          ReceiptReading(
            total: Decimal.parse('243.00'),
            date: DateTime(2026, 12, 15),
            merchant: 'Jollibee',
          ),
        ),
      );
      await tester.pumpAndSettle();
      verify(() => h.receipts.reset()).called(1);
      expect(find.textContaining('Check before saving'), findsOneWidget);

      await pickFirstOption(tester, 'Pay from', 'Wallet');
      await tester.tap(find.text('Save expense'));
      await tester.pumpAndSettle();
      final saved =
          (verify(() => h.expenses.add(captureAny())).captured.last
                  as AddExpense)
              .expense;
      expect(saved.amount, php('243.00'));
      expect(saved.date, DateTime(2026, 12, 15));
      expect(saved.note, 'Jollibee');
    });

    testWidgets('a receipt that could not be read says why', (tester) async {
      final h = Harness();
      final scans = StreamController<ReceiptScanState>();
      addTearDown(scans.close);
      whenListen(
        h.receipts,
        scans.stream,
        initialState: const ReceiptScanIdle(),
      );
      await h.pump(tester);
      await h.push(tester, Routes.addExpense.name);
      scans.add(const ReceiptScanRead(ReceiptReading()));
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't find an amount"), findsOneWidget);
    });

    testWidgets('AI reading is offered only once a key is saved', (
      tester,
    ) async {
      final h = Harness();
      await h.pump(tester);
      await h.push(tester, Routes.addExpense.name);
      expect(find.text('Read with Claude'), findsNothing);

      final withKey = Harness();
      when(() => withKey.assistant.state)
          .thenReturn(const AssistantState(loaded: true, hasKey: true));
      await withKey.pump(tester);
      await withKey.push(tester, Routes.addExpense.name);
      await tester.ensureVisible(find.text('Read with Claude'));
      expect(find.text('Read with Claude'), findsOneWidget);
    });

    testWidgets('an AI reading also picks the category', (tester) async {
      final h = Harness();
      final scans = StreamController<ReceiptScanState>();
      addTearDown(scans.close);
      whenListen(
        h.receipts,
        scans.stream,
        initialState: const ReceiptScanIdle(),
      );
      await h.pump(tester);
      await h.push(tester, Routes.addExpense.name);
      scans.add(
        ReceiptScanRead(
          ReceiptReading(total: Decimal.parse('65.00'), category: 'Transport'),
        ),
      );
      await tester.pumpAndSettle();
      await pickFirstOption(tester, 'Pay from', 'Wallet');
      await tester.tap(find.text('Save expense'));
      await tester.pumpAndSettle();
      final saved =
          (verify(() => h.expenses.add(captureAny())).captured.last
                  as AddExpense)
              .expense;
      expect(saved.categoryId, 'c2');
      expect(saved.amount, php('65.00'));
    });
  });
}
