import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/budget_goal.dart';
import '../bloc/budget/budget_bloc.dart';
import '../widgets/private_amounts.dart';
import '../icons.dart';
import '../router/routes.dart';

/// Share of the budget spent, for a meter (0 when the limit is zero).
double budgetRatio(BudgetGoal b) =>
    b.targetAmount.isZero ? 0 : b.spent.ratioTo(b.targetAmount);

/// One budget row: name, period, spent of limit, and a meter.
class BudgetTile extends StatelessWidget {
  const BudgetTile(this.budget, {super.key});

  final BudgetGoal budget;

  @override
  Widget build(BuildContext context) {
    final b = budget;
    return MinimalListTile(
      title: b.name,
      icon: LucideIcons.target,
      meta: '${context.amount(b.spent)} / ${context.amount(b.targetAmount)}',
      below: MinimalMeter(
        label: '${(budgetRatio(b) * 100).round()}% spent',
        value: budgetRatio(b).clamp(0, 1),
        warningAt: 0.8,
        destructiveAt: 1,
      ),
      chevron: true,
      onTap: () => context.pushNamed(
        Routes.budget.name,
        pathParameters: {'budgetId': b.id},
      ),
    );
  }
}

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<BudgetBloc>().state;
    void add() => context.pushNamed(Routes.addBudget.name);
    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: 'Budgets',
        actions: [
          MinimalIconButton(
            LucideIcons.plus,
            label: 'New budget',
            onPressed: add,
          ),
        ],
      ),
      body: switch (state) {
        BudgetInitial() || BudgetLoading() => const MinimalLoadingState(),
        BudgetError(:final failure) => MinimalErrorState(
          title: "Couldn't load budgets",
          message: failure.userMessage,
          onRetry: () => context.read<BudgetBloc>().add(const LoadBudgets()),
        ),
        BudgetLoaded(:final budgets) when budgets.isEmpty => MinimalEmptyState(
          icon: LucideIcons.target,
          title: 'No budgets yet',
          body: 'Set a limit for a period, then assign expenses to it.',
          actionLabel: 'New budget',
          onAction: add,
        ),
        BudgetLoaded(:final budgets) => MinimalListSection(
          children: [for (final b in budgets) BudgetTile(b)],
        ),
      },
    );
  }
}
