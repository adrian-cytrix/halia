import '../models/account.dart';
import '../models/budget_goal.dart';
import '../models/expense.dart';
import '../models/income.dart';
import '../models/loan.dart';
import '../models/loan_entry.dart';
import '../models/personal_asset.dart';
import '../models/stock_transaction.dart';
import '../models/transfer.dart';
import '../money/money.dart';

/// Everything the assistant's tools read, taken at one moment.
class FinanceSnapshot {
  const FinanceSnapshot({
    required this.now,
    required this.defaultCurrency,
    this.accounts = const [],
    this.expenses = const [],
    this.incomes = const [],
    this.transfers = const [],
    this.loans = const [],
    this.loanEntries = const [],
    this.budgets = const [],
    this.assets = const [],
    this.trades = const [],
    this.expenseCategoryNames = const {},
    this.incomeCategoryNames = const {},
  });

  final DateTime now;
  final Currency defaultCurrency;
  final List<Account> accounts;
  final List<Expense> expenses;
  final List<Income> incomes;
  final List<Transfer> transfers;
  final List<Loan> loans;
  final List<LoanEntry> loanEntries;
  final List<BudgetGoal> budgets;
  final List<PersonalAsset> assets;
  final List<StockTransaction> trades;

  /// Category id → name, built-in and custom.
  final Map<String, String> expenseCategoryNames;
  final Map<String, String> incomeCategoryNames;
}
