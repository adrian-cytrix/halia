import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/core/categories_data.dart';
import '../../data/core/income_categories_data.dart';
import '../../domain/models/account.dart';
import '../../domain/models/category.dart';
import '../../domain/money/money.dart';
import '../bloc/account/account_bloc.dart';
import '../bloc/category/category_bloc.dart';
import '../bloc/category/category_state.dart';
import '../bloc/income/income_category_bloc.dart';
import '../bloc/settings/settings_bloc.dart';

/// Expense categories (defaults plus custom), watched.
List<ExpenseCategory> watchExpenseCategories(BuildContext context) {
  final s = context.watch<CategoryBloc>().state;
  return s is CategoryLoaded ? s.categories : CategoriesData.defaultCategories;
}

/// Income categories (defaults plus custom), watched.
List<ExpenseCategory> watchIncomeCategories(BuildContext context) {
  final s = context.watch<IncomeCategoryBloc>().state;
  return s is IncomeCategoryLoaded
      ? s.categories
      : IncomeCategoriesData.defaultCategories;
}

/// The category with [id]; one that was deleted shows as "Uncategorized".
ExpenseCategory categoryById(List<ExpenseCategory> all, String id) =>
    all.firstWhere(
      (c) => c.id == id,
      orElse: () => ExpenseCategory(
        id: id,
        name: 'Uncategorized',
        iconKey: 'dots',
        colorHex: 0xFF90A4AE,
      ),
    );

/// Accounts once loaded, else empty.
List<Account> watchAccounts(BuildContext context) {
  final s = context.watch<AccountBloc>().state;
  return s is AccountLoaded ? s.accounts : const [];
}

Account? accountById(List<Account> all, String id) {
  for (final a in all) {
    if (a.id == id) return a;
  }
  return null;
}

Currency watchDefaultCurrency(BuildContext context) =>
    context.select<SettingsBloc, Currency>((b) => b.state.defaultCurrency);

/// "22 Nov 2026".
String formatDay(DateTime d) => '${d.day} ${formatMonth(d)}';

/// "Nov 2026".
String formatMonth(DateTime d) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[d.month - 1]} ${d.year}';
}

/// The user's category for loans, if they made one (by name), for presets.
ExpenseCategory? loanCategory(List<ExpenseCategory> all) =>
    all.where((c) => c.name.toLowerCase().contains('loan')).firstOrNull;
