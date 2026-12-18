import 'package:injectable/injectable.dart';

import '../../domain/assistant/finance_snapshot.dart';
import '../../domain/clock.dart';
import '../../domain/models/category.dart';
import '../../domain/money/money.dart';
import '../../domain/repositories/account_repository.dart';
import '../../domain/repositories/asset_repository.dart';
import '../../domain/repositories/assistant_repository.dart';
import '../../domain/repositories/budget_repository.dart';
import '../../domain/repositories/category_repository.dart';
import '../../domain/repositories/expense_repository.dart';
import '../../domain/repositories/income_repository.dart';
import '../../domain/repositories/loan_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/repositories/stock_repository.dart';
import '../core/categories_data.dart';
import '../core/income_categories_data.dart';

/// Reads the current data through the repositories (the first value of
/// each watch stream). Read-only.
@Scope('session')
@LazySingleton(as: FinanceSnapshotSource)
class RepositoryFinanceSnapshotSource implements FinanceSnapshotSource {
  RepositoryFinanceSnapshotSource(
    this._clock,
    this._settings,
    this._accounts,
    this._expenses,
    this._incomes,
    this._loans,
    this._budgets,
    this._assets,
    this._stocks,
    this._categories,
    this._incomeCategories,
  );

  final Clock _clock;
  final SettingsRepository _settings;
  final AccountRepository _accounts;
  final ExpenseRepository _expenses;
  final IncomeRepository _incomes;
  final LoanRepository _loans;
  final BudgetRepository _budgets;
  final AssetRepository _assets;
  final StockRepository _stocks;
  final CategoryRepository _categories;
  final IncomeCategoryRepository _incomeCategories;

  @override
  Future<FinanceSnapshot> load() async {
    final currency = Currency.of(await _settings.getCurrency());
    final expenseCats = mergeCategories(
      CategoriesData.defaultCategories,
      await _categories.watchCustomCategories().first,
    );
    final incomeCats = mergeCategories(
      IncomeCategoriesData.defaultCategories,
      await _incomeCategories.watchCustomCategories().first,
    );
    return FinanceSnapshot(
      now: _clock.now(),
      defaultCurrency: currency,
      accounts: await _accounts.watchAccounts().first,
      expenses: await _expenses.watchAllExpenses().first,
      incomes: await _incomes.watchAllIncomes().first,
      transfers: await _accounts.watchTransfers().first,
      loans: await _loans.watchLoans().first,
      loanEntries: await _loans.watchEntries().first,
      budgets: await _budgets.watchBudgets().first,
      assets: await _assets.watchAssets().first,
      trades: await _stocks.watchTransactions().first,
      expenseCategoryNames: {for (final c in expenseCats) c.id: c.name},
      incomeCategoryNames: {for (final c in incomeCats) c.id: c.name},
    );
  }
}
