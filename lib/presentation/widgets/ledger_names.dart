import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/ledger/account_ledger.dart';
import '../../domain/models/account.dart';
import '../../domain/models/category.dart';
import '../bloc/loan/loan_bloc.dart';
import '../icons.dart';
import '../router/routes.dart';
import 'lookups.dart';

/// What a ledger entry is called: its category, the other account, the
/// loan or the stock.
class LedgerNames {
  const LedgerNames._(
    this._expenseCats,
    this._incomeCats,
    this._accounts,
    this._loans,
  );

  factory LedgerNames.watch(BuildContext context) {
    final loans = context.watch<LoanBloc>().state;
    return LedgerNames._(
      watchExpenseCategories(context),
      watchIncomeCategories(context),
      watchAccounts(context),
      {
        if (loans is LoanLoaded)
          for (final l in loans.loans) l.id: l.name,
      },
    );
  }

  final List<ExpenseCategory> _expenseCats;
  final List<ExpenseCategory> _incomeCats;
  final List<Account> _accounts;
  final Map<String, String> _loans;

  String title(LedgerEntry e) {
    final out = e.amount.isNegative;
    return switch (e.kind) {
      LedgerKind.expense => categoryById(_expenseCats, e.about).name,
      LedgerKind.income => categoryById(_incomeCats, e.about).name,
      LedgerKind.transfer =>
        '${out ? 'Transfer to' : 'Transfer from'} '
            '${accountById(_accounts, e.about)?.name ?? 'a deleted account'}',
      LedgerKind.loan =>
        out
            ? 'Paid ${_loans[e.about] ?? 'a loan'}'
            : 'Borrowed from ${_loans[e.about] ?? 'a loan'}',
      LedgerKind.trade => out ? 'Bought ${e.about}' : 'Sold ${e.about}',
      LedgerKind.adjustment => 'Reconciliation adjustment',
    };
  }

  IconData icon(LedgerEntry e) => switch (e.kind) {
    LedgerKind.expense => iconForKey(
      categoryById(_expenseCats, e.about).iconKey,
    ),
    LedgerKind.income => iconForKey(categoryById(_incomeCats, e.about).iconKey),
    LedgerKind.transfer => LucideIcons.arrowLeftRight,
    LedgerKind.loan => LucideIcons.handCoins,
    LedgerKind.trade => LucideIcons.chartLine,
    LedgerKind.adjustment => LucideIcons.scale,
  };
}

/// Opens the record behind [e]; null for one with no page of its own.
VoidCallback? openLedgerEntry(BuildContext context, LedgerEntry e) {
  final (Routes route, String param)? to = switch (e.kind) {
    LedgerKind.expense => (Routes.editExpense, 'expenseId'),
    LedgerKind.income => (Routes.editIncome, 'incomeId'),
    LedgerKind.transfer => (Routes.editTransfer, 'transferId'),
    LedgerKind.loan => (Routes.editLoanEntry, 'entryId'),
    LedgerKind.trade => (Routes.editTrade, 'tradeId'),
    LedgerKind.adjustment => null,
  };
  if (to == null) return null;
  return () => context.pushNamed(to.$1.name, pathParameters: {to.$2: e.id});
}
