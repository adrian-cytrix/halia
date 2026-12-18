import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/money/money.dart';
import '../bloc/budget/budget_bloc.dart';
import '../bloc/expense/expense_bloc.dart';
import '../bloc/income/income_bloc.dart';
import '../bloc/loan/loan_bloc.dart';
import '../widgets/private_amounts.dart';
import '../icons.dart';
import '../router/routes.dart';
import '../theme/halia_theme.dart';
import '../widgets/lookups.dart';
import 'budgets_screen.dart';
import 'loans_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, this.now});

  /// Overrides "today" in tests.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final today = now ?? DateTime.now();
    final currency = watchDefaultCurrency(context);
    final expenseState = context.watch<ExpenseBloc>().state;
    final incomeState = context.watch<IncomeBloc>().state;
    final budgetState = context.watch<BudgetBloc>().state;
    final loanState = context.watch<LoanBloc>().state;
    final openLoans = [
      if (loanState is LoanLoaded)
        for (final l in loanState.loans)
          if (!l.isSettled) l,
    ];
    final expenseCats = watchExpenseCategories(context);

    bool thisMonth(DateTime d) =>
        d.year == today.year && d.month == today.month;

    final expenses = expenseState is ExpenseLoaded
        ? expenseState.expenses
        : null;
    final incomes = incomeState is IncomeLoaded ? incomeState.incomes : null;

    final spent = expenses
        ?.where((e) => thisMonth(e.date) && e.amount.currency == currency)
        .map((e) => e.amount)
        .sum(currency);
    final earned = incomes
        ?.where((i) => thisMonth(i.date) && i.amount.currency == currency)
        .map((i) => i.amount)
        .sum(currency);

    final Widget summary;
    if (expenseState is ExpenseError || incomeState is IncomeError) {
      summary = MinimalErrorState(
        title: "Couldn't load this month",
        message: expenseState is ExpenseError
            ? expenseState.message
            : (incomeState as IncomeError).message,
        onRetry: () {
          context.read<ExpenseBloc>().add(const LoadAllExpenses());
          context.read<IncomeBloc>().add(const LoadIncomes());
        },
      );
    } else if (spent == null || earned == null) {
      summary = const MinimalLoadingState();
    } else {
      final net = earned - spent;
      summary = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MinimalStat(
            label: 'Net this month',
            value: context.amount(net, signed: true),
            tone: context.amountsHidden
                ? MinimalTone.neutral
                : net.isNegative
                ? MinimalTone.destructive
                : net.isZero
                ? MinimalTone.neutral
                : MinimalTone.success,
            large: true,
          ),
          const MinimalGap(MinimalSpacing.s12),
          MinimalStatRow(
            children: [
              MinimalStat(
                label: 'Spent',
                value: context.amount(spent),
                icon: LucideIcons.arrowUpRight,
              ),
              MinimalStat(
                label: 'Earned',
                value: context.amount(earned),
                icon: LucideIcons.arrowDownLeft,
              ),
            ],
          ),
        ],
      );
    }

    final recent = [...?expenses]..sort((a, b) => b.date.compareTo(a.date));

    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: 'Hi there',
        subtitle: formatDay(today),
        large: true,
        actions: [
          const HideAmountsButton(),
          MinimalIconButton(
            LucideIcons.sparkles,
            label: 'Ask AI',
            onPressed: () => context.pushNamed(Routes.assistant.name),
          ),
          MinimalIconButton(
            LucideIcons.chartPie,
            label: 'Analytics',
            onPressed: () => context.pushNamed(Routes.analytics.name),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(padding: MinimalInsets.screen, child: summary),
          Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: Wrap(
              spacing: MinimalSpacing.s8,
              runSpacing: MinimalSpacing.s8,
              children: [
                MinimalButton(
                  'Expense',
                  icon: LucideIcons.minus,
                  onPressed: () => context.pushNamed(Routes.addExpense.name),
                ),
                MinimalButton(
                  'Income',
                  icon: LucideIcons.plus,
                  variant: MinimalButtonVariant.secondary,
                  onPressed: () => context.pushNamed(Routes.addIncome.name),
                ),
                MinimalButton(
                  'Transfer',
                  icon: LucideIcons.arrowLeftRight,
                  variant: MinimalButtonVariant.secondary,
                  onPressed: () => context.pushNamed(Routes.transfer.name),
                ),
              ],
            ),
          ),
          if (openLoans.isNotEmpty) ...[
            MinimalSectionHeader(
              'Loans',
              trailing: MinimalButton(
                'See all',
                variant: MinimalButtonVariant.ghost,
                size: MinimalButtonSize.small,
                onPressed: () => context.pushNamed(Routes.loans.name),
              ),
            ),
            MinimalListSection(
              children: [for (final l in openLoans.take(3)) LoanTile(l)],
            ),
          ],
          MinimalSectionHeader(
            'Budgets',
            trailing: MinimalButton(
              'See all',
              variant: MinimalButtonVariant.ghost,
              size: MinimalButtonSize.small,
              onPressed: () => context.pushNamed(Routes.budgets.name),
            ),
          ),
          switch (budgetState) {
            BudgetLoaded(:final budgets) when budgets.isEmpty =>
              MinimalEmptyState(
                icon: LucideIcons.target,
                title: 'No budgets yet',
                body: 'Set a spending limit for a period.',
                actionLabel: 'New budget',
                onAction: () => context.pushNamed(Routes.addBudget.name),
              ),
            BudgetLoaded(:final budgets) => MinimalListSection(
              children: [for (final b in budgets.take(3)) BudgetTile(b)],
            ),
            BudgetError(:final message) => MinimalErrorState(
              title: "Couldn't load budgets",
              message: message,
              onRetry: () =>
                  context.read<BudgetBloc>().add(const LoadBudgets()),
            ),
            _ => const MinimalLoadingState(),
          },
          if (recent.isNotEmpty) ...[
            MinimalSectionHeader(
              'Recent expenses',
              trailing: MinimalButton(
                'History',
                variant: MinimalButtonVariant.ghost,
                size: MinimalButtonSize.small,
                onPressed: () => context.goNamed(Routes.history.name),
              ),
            ),
            MinimalListSection(
              children: [
                for (final e in recent.take(5))
                  Builder(
                    builder: (context) {
                      final cat = categoryById(expenseCats, e.categoryId);
                      return MinimalListTile(
                        title: cat.name,
                        subtitle: e.note.isEmpty
                            ? formatDay(e.date)
                            : '${formatDay(e.date)} · ${e.note}',
                        icon: iconForKey(cat.iconKey),
                        iconColor: HaliaTheme.user(cat.colorHex),
                        meta: context.amount(-e.amount, signed: true),
                        onTap: () => context.pushNamed(
                          Routes.editExpense.name,
                          pathParameters: {'expenseId': e.id},
                        ),
                      );
                    },
                  ),
              ],
            ),
          ],
          const MinimalGap(MinimalSpacing.s24),
        ],
      ),
    );
  }
}
