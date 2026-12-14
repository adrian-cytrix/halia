import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/cocoon/docs/docs.dart';
import 'package:halia/data/cocoon/fixups/convert_loan_links.dart';
import 'package:halia/data/repositories/cocoon_account_repository.dart';
import 'package:halia/data/repositories/cocoon_expense_repository.dart';
import 'package:halia/data/repositories/cocoon_income_repository.dart';
import 'package:halia/data/repositories/cocoon_loan_repository.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/models/expense.dart';
import 'package:halia/domain/models/income.dart';
import 'package:halia/domain/models/loan.dart';
import 'package:halia/domain/models/loan_entry.dart';
import 'package:halia/domain/money/money.dart';

import 'cocoon_test_db.dart';

void main() {
  final clock = FixedClock(DateTime.utc(2026, 11, 24, 8));
  Money m(String s) => Money.parse(s, Currency.php);

  test('linked incomes and expenses become loan entries, once', () async {
    final t = await TestDb.open();
    addTearDown(t.close);
    final accounts = CocoonAccountRepository(t.db, clock);
    final expenses = CocoonExpenseRepository(t.db, clock);
    final incomes = CocoonIncomeRepository(t.db, clock);
    final loans = CocoonLoanRepository(t.db, clock);
    await accounts.addAccount(
      Account(
        id: 'cash',
        name: 'Cash',
        type: AccountType.wallet,
        balance: m('1000.00'),
        iconKey: 'wallet',
        colorHex: 0,
      ),
    );
    await loans.addLoan(
      Loan(
        id: 'gemma',
        name: 'Gemma',
        opening: m('6500.00'),
        openingDate: DateTime(2026, 10, 31),
      ),
    );
    await loans.addLoan(
      Loan(
        id: 'sam',
        name: 'Sam',
        opening: m('0.00'),
        openingDate: DateTime(2026, 11, 24),
      ),
    );
    Expense exp(String id, String a, {String loanId = ''}) => Expense(
      id: id,
      amount: m(a),
      categoryId: 'bills',
      date: DateTime(2026, 11, 14),
      budgetId: '',
      accountId: 'cash',
      loanId: loanId,
    );
    await expenses.addExpense(exp('pay', '2000.00', loanId: 'gemma'));
    await expenses.addExpense(exp('food', '20.00'));
    await expenses.addExpense(exp('gone', '5.00', loanId: 'deleted-loan'));
    await expenses.addExpense(
      Expense(
        id: 'bill',
        amount: m('3725.00'),
        categoryId: 'bills',
        date: DateTime(2026, 11, 24),
        budgetId: '',
        accountId: '',
        loanId: 'sam',
        paidByLender: true,
      ),
    );
    await incomes.addIncome(
      Income(
        id: 'borrow',
        amount: m('1500.00'),
        categoryId: 'other',
        date: DateTime(2026, 11, 24),
        accountId: 'cash',
        loanId: 'gemma',
      ),
    );
    final before = (await accounts.watchAccounts().first).single.balance;

    await ConvertLoanLinks.runOnce(t.db, clock: clock);
    await ConvertLoanLinks.runOnce(t.db, clock: clock);

    expect((await accounts.watchAccounts().first).single.balance, before);
    final left = {
      for (final e in await expenses.watchAllExpenses().first) e.id: e,
    };
    expect(left.keys.toSet(), {'food', 'gone', 'bill'});
    expect(left['gone']!.loanId, '');
    expect(left['bill']!.paidByLender, isTrue);
    expect(await incomes.watchAllIncomes().first, isEmpty);
    final entries = await loans.watchEntries().first;
    expect(entries.map((e) => (e.id, e.kind)).toSet(), {
      ('from-expense-pay', LoanEntryKind.repay),
      ('from-income-borrow', LoanEntryKind.borrow),
    });
    final byId = {for (final l in await loans.watchLoans().first) l.id: l};
    expect(byId['gemma']!.remaining, m('6000.00'));
    expect(byId['sam']!.remaining, m('3725.00'));
    expect(await t.db.prefs.getBool(ConvertLoanLinks.doneFlag), isTrue);
    expect((await t.db.collection(loan_entries).get()).docs.length, 2);
  });
}
