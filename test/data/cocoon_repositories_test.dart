import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/stocks/weekly_bars.dart';
import 'package:halia/domain/stocks/chart_drawing.dart';
import 'package:halia/domain/stocks/chart_indicator.dart';
import 'package:halia/data/repositories/cocoon_account_repository.dart';
import 'package:halia/data/repositories/cocoon_budget_repository.dart';
import 'package:halia/data/repositories/cocoon_expense_repository.dart';
import 'package:halia/data/repositories/cocoon_income_repository.dart';
import 'package:halia/data/core/dragonfi_client.dart';
import 'package:halia/data/core/philstocks_client.dart';
import 'package:halia/data/repositories/cocoon_loan_repository.dart';
import 'package:halia/data/repositories/cocoon_settings_repository.dart';
import 'package:halia/data/repositories/cocoon_stock_repository.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/models/budget_goal.dart';
import 'package:halia/domain/models/expense.dart';
import 'package:halia/domain/models/income.dart';
import 'package:halia/domain/models/loan.dart';
import 'package:halia/domain/models/loan_entry.dart';
import 'package:halia/domain/models/stock_transaction.dart';
import 'package:halia/domain/money/money.dart';

import 'package:http/http.dart' as http;

import 'cocoon_test_db.dart';

void main() {
  const php = Currency.php;
  final clock = FixedClock(DateTime.utc(2026, 11, 20, 8));
  Money m(String s) => Money.parse(s, php);

  late TestDb t;
  late CocoonAccountRepository accounts;
  late CocoonExpenseRepository expenses;
  late CocoonIncomeRepository incomes;
  late CocoonBudgetRepository budgets;

  Account account(String id, String balance, {Currency currency = php}) =>
      Account(
        id: id,
        name: id,
        type: AccountType.bank,
        balance: Money.parse(balance, currency),
        iconKey: 'wallet',
        colorHex: 0xFF000000,
      );

  Expense expense(
    String id,
    String amount, {
    String accountId = 'a1',
    String budgetId = 'b1',
  }) => Expense(
    id: id,
    amount: m(amount),
    categoryId: 'food',
    date: DateTime(2026, 11, 20),
    budgetId: budgetId,
    accountId: accountId,
  );

  Future<Money> balanceOf(String id) async =>
      (await accounts.watchAccounts().first)
          .firstWhere((a) => a.id == id)
          .balance;

  setUp(() async {
    t = await TestDb.open();
    accounts = CocoonAccountRepository(t.db, clock);
    expenses = CocoonExpenseRepository(t.db, clock);
    incomes = CocoonIncomeRepository(t.db, clock);
    budgets = CocoonBudgetRepository(t.db, clock);
    await accounts.addAccount(account('a1', '1000.00'));
    await accounts.addAccount(account('a2', '0.00'));
  });

  tearDown(() => t.close());

  group('expenses move the balance in the same transaction', () {
    test('add debits exactly', () async {
      await expenses.addExpense(expense('e1', '0.10'));
      await expenses.addExpense(expense('e2', '0.20'));
      expect(await balanceOf('a1'), m('999.70'));
    });

    test('update refunds the old amount and charges the new account', () async {
      await expenses.addExpense(expense('e1', '100.00'));
      await accounts.addAccount(account('a3', '50.00'));
      await expenses.updateExpense(expense('e1', '30.00', accountId: 'a3'));
      expect(await balanceOf('a1'), m('1000.00'));
      expect(await balanceOf('a3'), m('20.00'));
    });

    test('delete refunds', () async {
      await expenses.addExpense(expense('e1', '100.00'));
      await expenses.deleteExpense('e1');
      expect(await balanceOf('a1'), m('1000.00'));
      expect(await expenses.watchAllExpenses().first, isEmpty);
    });

    test('a failed update leaves balance and expense unchanged', () async {
      await expenses.addExpense(expense('e1', '100.00'));
      await expectLater(
        expenses.updateExpense(expense('e1', '30.00', accountId: 'missing')),
        throwsA(isA<Failure>()),
      );
      expect(await balanceOf('a1'), m('900.00'));
      final all = await expenses.watchAllExpenses().first;
      expect(all.single.amount, m('100.00'));
    });

    test('currency mismatch is rejected and nothing is written', () async {
      final usd = Expense(
        id: 'e1',
        amount: Money.parse('5.00', Currency.usd),
        categoryId: 'food',
        date: DateTime(2026, 11, 20),
        budgetId: 'b1',
        accountId: 'a1',
      );
      await expectLater(
        expenses.addExpense(usd),
        throwsA(isA<ValidationFailure>()),
      );
      expect(await balanceOf('a1'), m('1000.00'));
      expect(await expenses.watchAllExpenses().first, isEmpty);
    });
  });

  test('income credits and delete refunds', () async {
    final income = Income(
      id: 'i1',
      amount: m('250.55'),
      categoryId: 'salary',
      date: DateTime(2026, 11, 20),
      accountId: 'a2',
    );
    await incomes.addIncome(income);
    expect(await balanceOf('a2'), m('250.55'));
    await incomes.deleteIncome('i1');
    expect(await balanceOf('a2'), m('0.00'));
  });

  group('transfer', () {
    test('moves the exact amount', () async {
      await accounts.transfer(fromId: 'a1', toId: 'a2', amount: m('0.10'));
      expect(await balanceOf('a1'), m('999.90'));
      expect(await balanceOf('a2'), m('0.10'));
    });

    test('insufficient funds changes nothing', () async {
      await expectLater(
        accounts.transfer(fromId: 'a2', toId: 'a1', amount: m('1.00')),
        throwsA(isA<ValidationFailure>()),
      );
      expect(await balanceOf('a1'), m('1000.00'));
      expect(await balanceOf('a2'), m('0.00'));
      expect(await accounts.watchTransfers().first, isEmpty);
    });

    test('is recorded with its date and note, newest first', () async {
      await accounts.transfer(
        fromId: 'a1',
        toId: 'a2',
        amount: m('5.00'),
        date: DateTime(2026, 11, 20),
        note: 'Rent share',
      );
      await accounts.transfer(
        fromId: 'a1',
        toId: 'a2',
        amount: m('1.25'),
        date: DateTime(2026, 11, 21),
      );
      final list = await accounts.watchTransfers().first;
      expect(list.map((t) => t.amount), [m('1.25'), m('5.00')]);
      expect(list.last.fromAccountId, 'a1');
      expect(list.last.toAccountId, 'a2');
      expect(list.last.note, 'Rent share');
      expect(list.last.date, DateTime(2026, 11, 20));
    });

    test('deleting a transfer moves the money back', () async {
      await accounts.transfer(fromId: 'a1', toId: 'a2', amount: m('40.00'));
      final id = (await accounts.watchTransfers().first).single.id;
      await accounts.deleteTransfer(id);
      expect(await balanceOf('a1'), m('1000.00'));
      expect(await balanceOf('a2'), m('0.00'));
      expect(await accounts.watchTransfers().first, isEmpty);
    });

    test('a transfer whose money was spent cannot be deleted', () async {
      await accounts.transfer(fromId: 'a1', toId: 'a2', amount: m('40.00'));
      await accounts.transfer(fromId: 'a2', toId: 'a1', amount: m('30.00'));
      final first = (await accounts.watchTransfers().first)
          .firstWhere((t) => t.amount == m('40.00'))
          .id;
      await expectLater(
        accounts.deleteTransfer(first),
        throwsA(isA<ValidationFailure>()),
      );
      expect(await balanceOf('a2'), m('10.00'));
    });
  });

  test('budget spent is an aggregate of its own expenses', () async {
    await budgets.addBudget(
      BudgetGoal.create(
        id: 'b1',
        name: 'Food',
        targetAmount: m('500.00'),
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 30),
      ),
    );
    await expenses.addExpense(expense('e1', '12.34'));
    await expenses.addExpense(expense('e2', '0.66'));
    await expenses.addExpense(expense('e3', '99.00', budgetId: 'other'));
    expect(await budgets.watchSpent('b1').first, m('13.00'));
    final list = await budgets.watchBudgets().first;
    expect(list.single.spent, m('13.00'));
    expect(list.single.remaining, m('487.00'));
  });

  group('loans', () {
    late CocoonLoanRepository loans;
    setUp(() => loans = CocoonLoanRepository(t.db, clock));

    Loan loan(String id, String opening) => Loan(
      id: id,
      name: 'Loan $id',
      opening: m(opening),
      openingDate: DateTime(2026, 10, 1),
    );

    LoanEntry entry(
      String id,
      LoanEntryKind kind,
      String amount, {
      String loanId = 'l1',
      String accountId = 'a1',
    }) => LoanEntry(
      id: id,
      loanId: loanId,
      kind: kind,
      accountId: accountId,
      amount: m(amount),
      date: DateTime(2026, 11, 20),
    );

    test('borrowing adds cash and debt; repaying takes both away', () async {
      await loans.addLoan(loan('l1', '6500.00'));
      await loans.addEntry(entry('b1', LoanEntryKind.borrow, '1500.00'));
      expect(await balanceOf('a1'), m('2500.00'));
      await loans.addEntry(entry('r1', LoanEntryKind.repay, '2000.00'));
      expect(await balanceOf('a1'), m('500.00'));

      var l = (await loans.watchLoans().first).single;
      expect(l.added, m('1500.00'));
      expect(l.repaid, m('2000.00'));
      expect(l.remaining, m('6000.00'));
      // Not income or spending.
      expect(await incomes.watchAllIncomes().first, isEmpty);
      expect(await expenses.watchAllExpenses().first, isEmpty);

      await loans.updateEntry(
        (await loans.watchEntries().first)
            .firstWhere((e) => e.id == 'r1')
            .copyWith(amount: m('500.00'), accountId: 'a2'),
      );
      expect(await balanceOf('a1'), m('2500.00'));
      expect(await balanceOf('a2'), m('-500.00'));
      await loans.deleteEntry('b1');
      expect(await balanceOf('a1'), m('1000.00'));
      l = (await loans.watchLoans().first).single;
      expect(l.remaining, m('6000.00'));
    });

    test('rejects a missing name and a bad due day', () async {
      await expectLater(
        loans.addLoan(loan('l1', '1.00').copyWith(name: ' ')),
        throwsA(isA<Failure>()),
      );
      await expectLater(
        loans.addLoan(loan('l1', '1.00').copyWith(dueDay: () => 32)),
        throwsA(isA<Failure>()),
      );
    });

    test('a first payment date is kept', () async {
      await loans.addLoan(
        loan(
          'l1',
          '10243.60',
        ).copyWith(dueDay: () => 15, firstDueDate: () => DateTime(2027, 1, 15)),
      );
      final l = (await loans.watchLoans().first).single;
      expect(l.dueDay, 15);
      expect(l.firstDueDate, DateTime(2027, 1, 15));
    });

    test('a loan with entries cannot be deleted; an empty one can', () async {
      await loans.addLoan(loan('l1', '100.00'));
      await loans.addEntry(entry('r1', LoanEntryKind.repay, '40.00'));
      await expectLater(loans.deleteLoan('l1'), throwsA(isA<Failure>()));
      await loans.deleteEntry('r1');
      await loans.deleteLoan('l1');
      expect(await loans.watchLoans().first, isEmpty);
    });

    test('past records convert to entries without moving balances', () async {
      await loans.addLoan(loan('l1', '500.00'));
      await expenses.addExpense(expense('e1', '40.00', budgetId: ''));
      await incomes.addIncome(
        Income(
          id: 'i1',
          amount: m('300.00'),
          categoryId: 'other',
          date: DateTime(2026, 11, 12),
          accountId: 'a1',
          note: 'from Sam',
        ),
      );
      final before = await balanceOf('a1');
      await loans.convertRecords('l1', expenseIds: {'e1'}, incomeIds: {'i1'});
      expect(await balanceOf('a1'), before);
      expect(await expenses.watchAllExpenses().first, isEmpty);
      expect(await incomes.watchAllIncomes().first, isEmpty);
      final l = (await loans.watchLoans().first).single;
      expect(l.repaid, m('40.00'));
      expect(l.added, m('300.00'));
      final es = await loans.watchEntries().first;
      expect(
        es.firstWhere((e) => e.kind == LoanEntryKind.borrow).note,
        'from Sam',
      );
    });

    test(
      'an expense the lender paid adds to the loan and no account',
      () async {
        await loans.addLoan(loan('l1', '0.00'));
        final before = await balanceOf('a1');
        await expenses.addExpense(
          expense(
            'e1',
            '3725.00',
            accountId: '',
            budgetId: '',
          ).copyWith(loanId: 'l1', paidByLender: true),
        );
        var l = (await loans.watchLoans().first).single;
        expect(l.added, m('3725.00'));
        expect(l.remaining, m('3725.00'));
        expect(await balanceOf('a1'), before);

        // Changing it to an ordinary expense from an account charges it.
        final e = (await expenses.watchAllExpenses().first).single;
        await expenses.updateExpense(
          e.copyWith(accountId: 'a1', loanId: '', paidByLender: false),
        );
        l = (await loans.watchLoans().first).single;
        expect(l.added, m('0.00'));
        expect(await balanceOf('a1'), before - m('3725.00'));
        await expenses.deleteExpense('e1');
        expect(await balanceOf('a1'), before);
      },
    );

    test('editing keeps the totals', () async {
      await loans.addLoan(loan('l1', '100.00'));
      await loans.addEntry(entry('r1', LoanEntryKind.repay, '40.00'));
      final l = (await loans.watchLoans().first).single;
      await loans.updateLoan(l.copyWith(opening: m('150.00')));
      final after = (await loans.watchLoans().first).single;
      expect(after.remaining, m('110.00'));
    });
  });

  group('stock trades', () {
    late CocoonStockRepository stocks;
    setUp(() {
      stocks = CocoonStockRepository(
        t.db,
        clock,
        DragonFiClient(http.Client()),
        PhilstocksClient(http.Client()),
      );
    });

    StockTransaction trade(String total, {String accountId = 'a1'}) =>
        StockTransaction(
          id: 't1',
          symbol: 'COL',
          shares: 3200,
          price: Decimal.parse('0.889'),
          averageCost: Decimal.parse('0.889'),
          type: StockTransactionType.buy,
          date: DateTime(2026, 11, 1),
          accountId: accountId,
          totalWithFees: m(total),
        );

    test('editing a buy refunds the old cost and charges the new', () async {
      await stocks.recordTrade(trade('853.19'));
      expect(await balanceOf('a1'), m('146.81'));
      await stocks.updateTrade(trade('808.26'));
      expect(await balanceOf('a1'), m('191.74'));
      final saved = (await stocks.watchTransactions().first).single;
      expect(saved.totalWithFees, m('808.26'));
    });

    test('turning a buy into shares already owned refunds it', () async {
      await stocks.recordTrade(trade('853.19'));
      await stocks.updateTrade(trade('808.32', accountId: ''));
      expect(await balanceOf('a1'), m('1000.00'));
    });

    test('deleting a trade refunds it and removes it', () async {
      await stocks.recordTrade(trade('853.19'));
      await stocks.deleteTrade('t1');
      expect(await balanceOf('a1'), m('1000.00'));
      expect(await stocks.watchTransactions().first, isEmpty);
    });

    test('editing a missing trade fails and changes nothing', () async {
      await expectLater(
        stocks.updateTrade(trade('10.00')),
        throwsA(isA<NotFoundFailure>()),
      );
      expect(await balanceOf('a1'), m('1000.00'));
    });
  });

  test('hiding amounts is remembered', () async {
    final settings = CocoonSettingsRepository(t.db);
    expect(await settings.getHideAmounts(), isFalse);
    await settings.saveHideAmounts(true);
    expect(await CocoonSettingsRepository(t.db).getHideAmounts(), isTrue);
  });

  test('chart indicators are remembered, starting with the TPO', () async {
    final settings = CocoonSettingsRepository(t.db);
    expect(await settings.getChartIndicators(), IndicatorConfig.starter);
    const mine = [
      IndicatorConfig(id: 1, kind: IndicatorKind.tpo, visible: false),
      IndicatorConfig(
        id: 2,
        kind: IndicatorKind.sma,
        length: 50,
        source: PriceSource.hlc3,
        color: 0xFFF59E0B,
        width: 2,
      ),
      IndicatorConfig(id: 3, kind: IndicatorKind.bb, stdDev: 2.5),
    ];
    await settings.saveChartIndicators(mine);
    expect(await CocoonSettingsRepository(t.db).getChartIndicators(), mine);
  });

  test('chart drawings are kept for each stock', () async {
    final settings = CocoonSettingsRepository(t.db);
    expect(await settings.getChartDrawings('NIKL'), isEmpty);
    const lines = [
      ChartDrawing(
        id: 'a',
        kind: DrawingKind.fib,
        points: [
          DrawingPoint('2026-11-03', 3.95),
          DrawingPoint('2026-12-18', 3.24),
        ],
        color: '#787B86',
      ),
    ];
    await settings.saveChartDrawings('nikl', lines);
    final again = CocoonSettingsRepository(t.db);
    expect(await again.getChartDrawings('NIKL'), lines);
    expect(await again.getChartDrawings('COL'), isEmpty);
    expect(await again.getChartMagnet(), DrawingMagnet.off);
    await again.saveChartMagnet(DrawingMagnet.strong);
    expect(await again.getChartMagnet(), DrawingMagnet.strong);
  });

  test('starred intervals survive a restart, even with none left', () async {
    final settings = CocoonSettingsRepository(t.db);
    expect(await settings.getChartIntervals(), BarSize.starters);
    await settings.saveChartIntervals({BarSize.line, BarSize.twoHours});
    final again = CocoonSettingsRepository(t.db);
    expect(await again.getChartIntervals(), {BarSize.line, BarSize.twoHours});
    await again.saveChartIntervals({});
    expect(await again.getChartIntervals(), isEmpty);
    await t.db.prefs.setString(
      CocoonSettingsRepository.chartIntervalsKey,
      'nonsense',
    );
    expect(await again.getChartIntervals(), BarSize.starters);
  });

  test('a cash dividend keeps its stock and credits the account', () async {
    await incomes.addIncome(
      Income(
        id: 'd1',
        amount: m('125.50'),
        categoryId: 'inc_c5',
        date: DateTime(2026, 11, 25),
        accountId: 'a1',
        stockSymbol: 'COL',
      ),
    );
    final saved = (await incomes.watchAllIncomes().first).single;
    expect(saved.stockSymbol, 'COL');
    expect(await balanceOf('a1'), m('1125.50'));
  });
}
