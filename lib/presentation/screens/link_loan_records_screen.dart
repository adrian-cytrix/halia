import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../bloc/expense/expense_bloc.dart';
import '../bloc/income/income_bloc.dart';
import '../bloc/loan/loan_bloc.dart';
import '../icons.dart';
import '../widgets/private_amounts.dart';
import '../widgets/lookups.dart';

/// Turns past expenses into repayments and incomes into borrowing for a
/// loan, so they stop counting as spending and income. Balances stay.
class LinkLoanRecordsScreen extends HookWidget {
  const LinkLoanRecordsScreen({super.key, required this.loanId});

  final String loanId;

  @override
  Widget build(BuildContext context) {
    final loanState = context.watch<LoanBloc>().state;
    final loan = loanState is LoanLoaded
        ? loanState.loans.where((l) => l.id == loanId).firstOrNull
        : null;
    final expenseState = context.watch<ExpenseBloc>().state;
    final incomeState = context.watch<IncomeBloc>().state;
    final accounts = watchAccounts(context);
    final expenseCats = watchExpenseCategories(context);
    final incomeCats = watchIncomeCategories(context);

    final allExpenses = expenseState is ExpenseLoaded
        ? expenseState.expenses
        : const [];
    final allIncomes = incomeState is IncomeLoaded
        ? incomeState.incomes
        : const [];
    final pickedExpenses = useState<Set<String>?>(null);
    final pickedIncomes = useState<Set<String>?>(null);

    if (loan == null) {
      return MinimalScaffold(
        topBar: const MinimalAppBar(title: 'Move past records'),
        body: loanState is LoanLoaded
            ? const MinimalEmptyState(
                icon: LucideIcons.handCoins,
                title: 'This loan no longer exists',
              )
            : const MinimalLoadingState(),
      );
    }

    // Records of this loan's currency that are free or already this loan's.
    final expenses = [
      for (final e in allExpenses)
        if (e.amount.currency == loan.currency &&
            !e.paidByLender &&
            e.loanId.isEmpty)
          e,
    ]..sort((a, b) => b.date.compareTo(a.date));
    final incomes = [
      for (final i in allIncomes)
        if (i.amount.currency == loan.currency && i.loanId.isEmpty) i,
    ]..sort((a, b) => b.date.compareTo(a.date));
    final ex =
        pickedExpenses.value ??
        {
          for (final e in expenses)
            if (e.loanId == loan.id) e.id as String,
        };
    final inc =
        pickedIncomes.value ??
        {
          for (final i in incomes)
            if (i.loanId == loan.id) i.id as String,
        };

    String sub(DateTime d, String accountId, String note) => [
      formatDay(d),
      accountById(accounts, accountId)?.name ?? 'Unknown account',
      if (note.isNotEmpty) note,
    ].join(' · ');

    Widget tick(bool on) => Icon(
      on ? LucideIcons.squareCheck : LucideIcons.square,
      color: on
          ? context.minimalTheme.colors.foreground
          : context.minimalTheme.colors.mutedForeground,
    );

    return MinimalScaffold(
      topBar: MinimalAppBar(title: 'Move past records', subtitle: loan.name),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: Text(
              'Tick expenses that were really payments on this loan, and '
              'incomes that were money you borrowed. They become repayments '
              'and borrowing, so they stop counting as spending and income. '
              'Balances stay the same.',
            ),
          ),
          MinimalSectionHeader(
            'Expenses that were payments',
            count: '${ex.length}',
          ),
          if (expenses.isEmpty)
            const MinimalEmptyState(
              icon: LucideIcons.receipt,
              title: 'No expenses to link',
            )
          else
            MinimalListSection(
              children: [
                for (final e in expenses)
                  MinimalListTile(
                    title: categoryById(expenseCats, e.categoryId).name,
                    subtitle: sub(e.date, e.accountId, e.note),
                    meta: context.amount(-e.amount),
                    leading: tick(ex.contains(e.id)),
                    selected: ex.contains(e.id),
                    onTap: () => pickedExpenses.value = ex.contains(e.id)
                        ? ({...ex}..remove(e.id))
                        : {...ex, e.id},
                  ),
              ],
            ),
          MinimalSectionHeader(
            'Incomes that were borrowing',
            count: '${inc.length}',
          ),
          if (incomes.isEmpty)
            const MinimalEmptyState(
              icon: LucideIcons.receipt,
              title: 'No incomes to link',
            )
          else
            MinimalListSection(
              children: [
                for (final i in incomes)
                  MinimalListTile(
                    title: categoryById(incomeCats, i.categoryId).name,
                    subtitle: sub(i.date, i.accountId, i.note),
                    meta: '+${context.amount(i.amount)}',
                    leading: tick(inc.contains(i.id)),
                    selected: inc.contains(i.id),
                    onTap: () => pickedIncomes.value = inc.contains(i.id)
                        ? ({...inc}..remove(i.id))
                        : {...inc, i.id},
                  ),
              ],
            ),
        ],
      ),
      footer: MinimalButton(
        ex.isEmpty && inc.isEmpty
            ? 'Pick records to move'
            : 'Move ${ex.length + inc.length}',
        expand: true,
        onPressed: ex.isEmpty && inc.isEmpty
            ? null
            : () {
                context.read<LoanBloc>().add(
                  ConvertLoanRecords(loan.id, expenseIds: ex, incomeIds: inc),
                );
                context.pop();
              },
      ),
    );
  }
}
