import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/budget_goal.dart';
import '../bloc/budget/budget_bloc.dart';
import '../icons.dart';
import '../widgets/budget_form.dart';
import '../widgets/lookups.dart';

class AddBudgetScreen extends StatelessWidget {
  const AddBudgetScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BudgetForm(
      title: 'New budget',
      defaultCurrency: watchDefaultCurrency(context),
      onSave: (d) => context.read<BudgetBloc>().add(
        AddBudget(
          BudgetGoal.create(
            id: const Uuid().v4(),
            name: d.name,
            targetAmount: d.target,
            startDate: d.start,
            endDate: d.end,
          ),
        ),
      ),
    );
  }
}

class EditBudgetScreen extends StatelessWidget {
  const EditBudgetScreen({super.key, required this.budgetId});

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
    return BudgetForm(
      key: ValueKey(budget.id),
      title: 'Edit budget',
      defaultCurrency: budget.currency,
      initial: (
        name: budget.name,
        target: budget.targetAmount,
        start: budget.startDate,
        end: budget.endDate,
      ),
      onSave: (d) => context.read<BudgetBloc>().add(
        UpdateBudget(
          budget.copyWith(
            name: d.name,
            targetAmount: d.target,
            startDate: d.start,
            endDate: d.end,
          ),
        ),
      ),
    );
  }
}
