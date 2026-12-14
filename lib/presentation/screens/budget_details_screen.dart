import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../bloc/budget/budget_bloc.dart';
import '../bloc/expense/expense_bloc.dart';
import '../icons.dart';
import '../widgets/private_amounts.dart';
import '../router/routes.dart';
import '../widgets/lookups.dart';
import 'budgets_screen.dart';

class BudgetDetailsScreen extends StatelessWidget {
  const BudgetDetailsScreen({super.key, required this.budgetId});

  final String budgetId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<BudgetBloc>().state;
    final budget = state is BudgetLoaded
        ? state.budgets.where((b) => b.id == budgetId).firstOrNull
        : null;
    if (budget == null) {
      return MinimalScaffold(
        topBar: const MinimalAppBar(title: 'Budget'),
        body: state is BudgetLoaded
            ? const MinimalEmptyState(
                icon: LucideIcons.target,
                title: 'This budget no longer exists',
              )
            : const MinimalLoadingState(),
      );
    }

    final expenseState = context.watch<ExpenseBloc>().state;
    final expenses = [
      if (expenseState is ExpenseLoaded)
        for (final e in expenseState.expenses)
          if (e.budgetId == budget.id && e.amount.currency == budget.currency)
            e,
    ]..sort((a, b) => b.date.compareTo(a.date));
    final categories = watchExpenseCategories(context);
    final today = DateTime.now();
    final daysLeft = budget.endDate.difference(today).inDays + 1;
    final over = budget.remaining.isNegative;

    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: budget.name,
        subtitle:
            '${formatDay(budget.startDate)} – ${formatDay(budget.endDate)}',
        actions: [
          MinimalIconButton(
            LucideIcons.pencil,
            label: 'Edit budget',
            onPressed: () => context.pushNamed(
              Routes.editBudget.name,
              pathParameters: {'budgetId': budget.id},
            ),
          ),
          MinimalIconButton(
            LucideIcons.trash2,
            label: 'Delete budget',
            onPressed: () async {
              final sure =
                  await showMinimalDialog<bool>(
                    context,
                    builder: (_) => const MinimalDialog(
                      title: 'Delete this budget?',
                      message: 'Its expenses stay, without a budget.',
                      confirmLabel: 'Delete',
                      cancelLabel: 'Keep',
                      destructive: true,
                    ),
                  ) ??
                  false;
              if (sure && context.mounted) {
                context.read<BudgetBloc>().add(DeleteBudget(budget.id));
                context.pop();
              }
            },
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MinimalStatRow(
            children: [
              MinimalStat(label: 'Spent', value: context.amount(budget.spent)),
              MinimalStat(
                label: over ? 'Over by' : 'Left',
                value: context.amount(budget.remaining.abs()),
                tone: over ? MinimalTone.destructive : null,
              ),
              MinimalStat(
                label: 'Days left',
                value: daysLeft < 0 ? 'Ended' : '$daysLeft',
              ),
            ],
          ),
          Padding(
            padding: MinimalInsets.horizontal16Vertical12,
            child: MinimalMeter(
              label: 'Limit ${context.amount(budget.targetAmount)}',
              value: budgetRatio(budget).clamp(0, 1),
              valueLabel: '${(budgetRatio(budget) * 100).round()}%',
              warningAt: 0.8,
              destructiveAt: 1,
            ),
          ),
          MinimalSectionHeader('Expenses', count: '${expenses.length}'),
          if (expenses.isEmpty)
            const MinimalEmptyState(
              icon: LucideIcons.receipt,
              title: 'Nothing spent yet',
              body: 'Pick this budget when you add an expense.',
            )
          else
            MinimalListSection(
              children: [
                for (final e in expenses)
                  MinimalListTile(
                    title: categoryById(categories, e.categoryId).name,
                    subtitle: e.note.isEmpty
                        ? formatDay(e.date)
                        : '${formatDay(e.date)} · ${e.note}',
                    icon: iconForKey(
                      categoryById(categories, e.categoryId).iconKey,
                    ),
                    meta: context.amount(-e.amount),
                    onTap: () => context.pushNamed(
                      Routes.editExpense.name,
                      pathParameters: {'expenseId': e.id},
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
