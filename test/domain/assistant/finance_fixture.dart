import 'package:halia/domain/assistant/finance_snapshot.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/models/budget_goal.dart';
import 'package:halia/domain/models/expense.dart';
import 'package:halia/domain/models/income.dart';
import 'package:halia/domain/models/loan.dart';
import 'package:halia/domain/models/loan_entry.dart';
import 'package:halia/domain/models/personal_asset.dart';
import 'package:halia/domain/models/stock_transaction.dart';
import 'package:halia/domain/models/transfer.dart';
import 'package:halia/domain/money/money.dart';

Money php(String v) => Money.parse(v, Currency.php);

Expense expense(
  String id,
  String amount,
  DateTime date, {
  String category = 'food',
  String account = 'a1',
  String note = '',
}) => Expense(
  id: id,
  amount: php(amount),
  categoryId: category,
  date: date,
  note: note,
  budgetId: '',
  accountId: account,
);

/// A small book: two accounts, a few months of records, a loan, a budget,
/// an asset and one stock.
FinanceSnapshot sampleSnapshot() => FinanceSnapshot(
  now: DateTime(2026, 12, 18, 9, 30),
  defaultCurrency: Currency.php,
  accounts: [
    Account(
      id: 'a1',
      name: 'GoTyme',
      type: AccountType.bank,
      balance: php('5000'),
      iconKey: 'bank',
      colorHex: 0,
    ),
    Account(
      id: 'a2',
      name: 'Cash',
      type: AccountType.cash,
      balance: php('250.50'),
      iconKey: 'cash',
      colorHex: 0,
    ),
    Account(
      id: 'a3',
      name: 'Dollars',
      type: AccountType.bank,
      balance: Money.parse('100', Currency.usd),
      iconKey: 'bank',
      colorHex: 0,
    ),
  ],
  expenses: [
    expense('e1', '150', DateTime(2026, 12, 2), note: 'Jollibee'),
    expense('e2', '50.25', DateTime(2026, 12, 15), category: 'transport'),
    expense('e3', '300', DateTime(2026, 12, 17), note: 'Groceries'),
    expense('e4', '1000', DateTime(2026, 11, 20), category: 'bills'),
    expense('e5', '99', DateTime(2026, 12, 19), note: 'Tomorrow'),
  ],
  incomes: [
    Income(
      id: 'i1',
      amount: php('20000'),
      categoryId: 'salary',
      date: DateTime(2026, 12, 15),
      accountId: 'a1',
    ),
    Income(
      id: 'i2',
      amount: php('18000'),
      categoryId: 'salary',
      date: DateTime(2026, 11, 15),
      accountId: 'a1',
    ),
    Income(
      id: 'i3',
      amount: php('12.40'),
      categoryId: 'dividend',
      date: DateTime(2026, 12, 1),
      accountId: 'a1',
      stockSymbol: 'BDO',
    ),
  ],
  transfers: [
    Transfer(
      id: 't1',
      fromAccountId: 'a1',
      toAccountId: 'a2',
      amount: php('500'),
      date: DateTime(2026, 12, 10),
      note: 'ATM',
    ),
  ],
  loans: [
    Loan(
      id: 'l1',
      name: 'Gemma',
      opening: php('8000'),
      openingDate: DateTime(2026, 10, 1),
      repaid: php('2000'),
      dueDay: 15,
    ),
  ],
  loanEntries: [
    LoanEntry(
      id: 'le1',
      loanId: 'l1',
      kind: LoanEntryKind.repay,
      accountId: 'a1',
      amount: php('2000'),
      date: DateTime(2026, 12, 15),
    ),
  ],
  budgets: [
    BudgetGoal(
      id: 'b1',
      name: 'Food',
      targetAmount: php('3000'),
      spent: php('450'),
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 31),
    ),
  ],
  assets: [
    PersonalAsset(
      id: 'as1',
      name: 'Laptop',
      cost: php('36000'),
      acquiredOn: DateTime(2026, 6, 18),
      usefulLifeMonths: 36,
    ),
  ],
  trades: [
    StockTransaction(
      id: 's1',
      symbol: 'BDO',
      shares: 100,
      price: Decimal.parse('140'),
      averageCost: Decimal.parse('140.5'),
      type: StockTransactionType.buy,
      date: DateTime(2026, 11, 3),
      accountId: '',
      totalWithFees: php('14050'),
    ),
  ],
  expenseCategoryNames: const {
    'food': 'Food',
    'transport': 'Transport',
    'bills': 'Bills',
  },
  incomeCategoryNames: const {'salary': 'Salary'},
);
