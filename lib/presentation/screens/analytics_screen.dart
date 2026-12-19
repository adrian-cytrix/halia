import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import 'package:go_router/go_router.dart';

import '../../data/core/expense_analytics.dart';
import '../../domain/analytics/cash_flow.dart';
import '../../domain/analytics/period.dart';
import '../../domain/analytics/spending_insights.dart';
import '../../domain/models/account.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/income.dart';
import '../../domain/models/stock_transaction.dart';
import '../../domain/money/money.dart';
import '../bloc/account/account_bloc.dart';
import '../bloc/budget/budget_bloc.dart';
import '../bloc/expense/expense_bloc.dart';
import '../bloc/income/income_bloc.dart';
import '../bloc/loan/loan_bloc.dart';
import '../bloc/stocks/stocks_bloc.dart';
import '../bloc/transfer/transfer_bloc.dart';
import '../format/due_dates.dart';
import '../router/routes.dart';
import '../icons.dart';
import '../theme/halia_theme.dart';
import '../widgets/charts.dart';
import '../widgets/lookups.dart';
import '../widgets/private_amounts.dart';
import '../widgets/wallet_filter.dart';
import 'analytics_cash_flow_tab.dart';
import 'analytics_dashboard.dart';
import 'analytics_spending_charts.dart';

/// Spending charts for the default currency. Chart geometry is `double`,
/// converted from [Money] at the chart boundary only.
class AnalyticsScreen extends HookWidget {
  const AnalyticsScreen({super.key, this.now});

  /// Overrides "today" in tests.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final today = now ?? DateTime.now();
    final period = useState(
      AnalyticsPeriod(year: false, anchor: today, today: today),
    );
    final p = period.value;
    final tab = useState(0);
    final wallet = useState(allWallets);
    final state = context.watch<ExpenseBloc>().state;
    final currency = watchDefaultCurrency(context);
    final categories = watchExpenseCategories(context);
    final incomeState = context.watch<IncomeBloc>().state;
    final budgetState = context.watch<BudgetBloc>().state;
    final incomeCategories = watchIncomeCategories(context);
    final accountState = context.watch<AccountBloc>().state;
    final transferState = context.watch<TransferBloc>().state;
    final loanState = context.watch<LoanBloc>().state;
    final trades = context.select<StocksBloc, List<StockTransaction>>(
      (b) => b.state.portfolioTransactions,
    );
    final year = p.year;
    final hidden = context.amountsHidden;
    String fmt(double v) => maskAmount(
      Money.parse(v.toStringAsFixed(currency.scale), currency),
      hidden,
    );
    final accounts = accountState is AccountLoaded
        ? accountState.accounts
        : const <Account>[];
    // One wallet's records only, when one is picked. Transfers, trades and
    // loan money still move that wallet's balance, so CashFlow gets them
    // all and keeps the ones touching the wallet.
    final w = accounts.any((a) => a.id == wallet.value)
        ? wallet.value
        : allWallets;
    bool mine(String accountId) => w == allWallets || accountId == w;
    final allExpenses = state is ExpenseLoaded
        ? state.expenses
        : const <Expense>[];
    final allIncomes = incomeState is IncomeLoaded
        ? incomeState.incomes
        : const <Income>[];
    final expenses = [
      for (final e in allExpenses)
        if (mine(e.accountId)) e,
    ];
    final incomes = [
      for (final i in allIncomes)
        if (mine(i.accountId)) i,
    ];
    final flow = CashFlow(
      expenses: expenses,
      incomes: incomes,
      accounts: [
        for (final a in accounts)
          if (mine(a.id)) a,
      ],
      transfers: transferState is TransferLoaded
          ? transferState.transfers
          : const [],
      trades: trades,
      loanEntries: loanState is LoanLoaded ? loanState.entries : const [],
      currency: currency,
      now: today,
      asOf: p.end,
    );

    final dash = analyticsFitsOneScreen(context);
    SpendingInsights? insightsFor(List<Expense> expenses) => year || !p.current
        ? null
        : SpendingInsights(
            expenses: expenses,
            incomes: incomes,
            budgets: budgetState is BudgetLoaded && w == allWallets
                ? budgetState.budgets
                : const [],
            currency: currency,
            now: now,
          );
    final comparePrevious =
        flow.firstExpense != null &&
        !DateTime(
          p.start.year,
          p.start.month - 1,
        ).isBefore(DateTime(flow.firstExpense!.year, flow.firstExpense!.month));

    final Widget body = switch (state) {
      ExpenseError(:final message) => MinimalErrorState(
        title: "Couldn't load your spending",
        message: message,
        onRetry: () => context.read<ExpenseBloc>().add(const LoadAllExpenses()),
      ),
      ExpenseLoaded() when dash && tab.value == 1 => CashFlowDashboard(
        flow: flow,
        period: p,
        incomeName: (id) => categoryById(incomeCategories, id).name,
        incomeColor: (id) =>
            HaliaTheme.user(categoryById(incomeCategories, id).colorHex),
        expenseName: (id) => categoryById(categories, id).name,
      ),
      ExpenseLoaded() when tab.value == 1 => CashFlowTab(
        flow: flow,
        period: p,
        incomeName: (id) => categoryById(incomeCategories, id).name,
        incomeColor: (id) =>
            HaliaTheme.user(categoryById(incomeCategories, id).colorHex),
        expenseName: (id) => categoryById(categories, id).name,
      ),
      ExpenseLoaded() when expenses.isEmpty => MinimalEmptyState(
        icon: LucideIcons.chartPie,
        title: w == allWallets
            ? 'No spending yet'
            : 'No spending from this wallet',
        body: w == allWallets
            ? 'Charts appear once you add expenses.'
            : 'Pick another wallet or All wallets.',
      ),
      ExpenseLoaded() when dash => SpendingDashboard(
        expenses: expenses,
        currency: currency,
        period: p,
        firstExpense: flow.firstExpense,
        insights: insightsFor(expenses),
        comparePrevious: comparePrevious,
        categoryName: (id) => categoryById(categories, id).name,
        categoryColor: (id) =>
            HaliaTheme.user(categoryById(categories, id).colorHex),
        format: fmt,
      ),
      ExpenseLoaded() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!year && p.current)
            _Guidance(
              insights: insightsFor(expenses)!,
              categoryName: (id) => categoryById(categories, id).name,
            ),
          _Charts(
            analytics: ExpenseAnalytics(expenses, currency, now: p.end),
            period: p,
            // The month before is only worth comparing once it was tracked.
            comparePrevious:
                flow.firstExpense != null &&
                !DateTime(p.start.year, p.start.month - 1).isBefore(
                  DateTime(flow.firstExpense!.year, flow.firstExpense!.month),
                ),
            categoryName: (id) => categoryById(categories, id).name,
            categoryColor: (id) =>
                HaliaTheme.user(categoryById(categories, id).colorHex),
          ),
          SpendingCharts(
            expenses: expenses,
            currency: currency,
            period: p,
            firstRecord: flow.firstExpense,
            categoryName: (id) => categoryById(categories, id).name,
            categoryColor: (id) =>
                HaliaTheme.user(categoryById(categories, id).colorHex),
            format: fmt,
          ),
          const MinimalGap(MinimalSpacing.s24),
        ],
      ),
      _ => const MinimalLoadingState(),
    };

    final tabs = MinimalTabBar(
      tabs: const ['Spending', 'Income & expenses'],
      selectedIndex: tab.value,
      onChanged: (i) => tab.value = i,
      padding: const EdgeInsets.symmetric(horizontal: MinimalSpacing.s16),
    );
    // The picker spans every record, so changing the wallet keeps the
    // month or year that is showing.
    final first = CashFlow(
      expenses: allExpenses,
      incomes: allIncomes,
      accounts: const [],
      currency: currency,
      now: today,
    ).firstRecord;
    final walletFilter = accounts.length > 1
        ? WalletFilter(
            accounts: accounts,
            value: w,
            onChanged: (v) => wallet.value = v,
          )
        : null;
    final picker = _PeriodPicker(
      period: p,
      first: first ?? today,
      onChanged: (v) => period.value = v,
      inline: dash,
    );

    return MinimalScaffold(
      topBar: const MinimalAppBar(
        title: 'Analytics',
        parent: 'Back',
        actions: [HideAmountsButton()],
      ),
      // On a computer window it all fits on one screen; phones scroll.
      scroll: !dash,
      body: ChartAmountsHidden(
        hidden: hidden,
        child: dash
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 340),
                            child: tabs,
                          ),
                        ),
                      ),
                      if (walletFilter != null)
                        Padding(
                          padding: const EdgeInsets.only(
                            left: MinimalSpacing.s16,
                            bottom: MinimalSpacing.s8,
                          ),
                          child: SizedBox(width: 200, child: walletFilter),
                        ),
                      picker,
                    ],
                  ),
                  Expanded(child: body),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  tabs,
                  if (walletFilter != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        MinimalSpacing.s16,
                        MinimalSpacing.s8,
                        MinimalSpacing.s16,
                        0,
                      ),
                      child: walletFilter,
                    ),
                  picker,
                  body,
                ],
              ),
      ),
    );
  }
}

class _Charts extends StatelessWidget {
  const _Charts({
    required this.analytics,
    required this.period,
    required this.comparePrevious,
    required this.categoryName,
    required this.categoryColor,
  });

  final ExpenseAnalytics analytics;
  final AnalyticsPeriod period;
  final bool comparePrevious;
  final String Function(String id) categoryName;
  final Color Function(String id) categoryColor;

  @override
  Widget build(BuildContext context) {
    final a = analytics;
    final hidden = context.amountsHidden;
    String money(Money v) => maskAmount(v, hidden);
    String fmt(double v) =>
        money(Money.parse(v.toStringAsFixed(a.currency.scale), a.currency));

    final month = !period.year;
    final total = month ? a.thisMonthTotal : a.ytdTotal;
    final byCategory =
        (month ? a.categoryTotalsThisMonth : a.categoryTotalsYTD).entries
            .where((e) => e.value.isPositive)
            .toList()
          ..sort((x, y) => y.value.compareTo(x.value));

    final prev = a.prevMonthTotal;
    final delta = total - prev;
    final daily = a.dailyTotalsThisMonth;
    final ytd = a.ytdMonthlyTotals;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: MinimalInsets.screen,
          child: MinimalStatRow(
            children: [
              MinimalStat(
                label: 'Spent ${period.span}',
                value: money(total),
                large: true,
              ),
              if (month && comparePrevious)
                MinimalStat(
                  label: period.previousName,
                  value: money(prev),
                  delta: money(delta.abs()),
                  deltaUp: delta.isPositive,
                  deltaGood: !delta.isPositive,
                )
              else if (!month)
                MinimalStat(
                  label: 'Monthly average',
                  value: money(
                    ytd.isEmpty
                        ? Money.zero(a.currency)
                        : total.allocate(ytd.length).first,
                  ),
                ),
            ],
          ),
        ),
        MinimalSectionHeader(month ? 'By day' : 'By month'),
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: month
              ? BarsChart(
                  labels: [for (var d = 1; d <= daily.length; d++) '$d'],
                  // Every fifth day (1, 6, 11, ...) so numbers don't overlap.
                  labelEvery: 5,
                  series: [
                    ChartSeries(
                      'Spent',
                      daily,
                      color: context.minimalTheme.primary,
                    ),
                  ],
                  format: fmt,
                  height: 160,
                )
              : MinimalLineChart(
                  series: [
                    MinimalChartSeries('Spent', [
                      for (final m in ytd) m.total.toDouble(),
                    ]),
                  ],
                  labels: [for (final m in ytd) m.label],
                  format: fmt,
                ),
        ),
        MinimalSectionHeader('By category', count: '${byCategory.length}'),
        if (byCategory.isEmpty)
          const MinimalEmptyState(
            icon: LucideIcons.chartPie,
            title: 'Nothing spent in this period',
          )
        else ...[
          Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: Center(
              child: MinimalPieChart(
                slices: [
                  for (final e in byCategory)
                    MinimalChartSlice(
                      categoryName(e.key),
                      e.value.toDouble(),
                      color: categoryColor(e.key),
                    ),
                ],
                centerLabel: 'Total',
                centerValue: money(total),
                legend: false,
                format: fmt,
              ),
            ),
          ),
          MinimalListSection(
            children: [
              for (final e in byCategory)
                MinimalListTile(
                  title: categoryName(e.key),
                  icon: LucideIcons.circle,
                  iconColor: categoryColor(e.key),
                  subtitle: total.isZero
                      ? null
                      : '${(e.value.ratioTo(total) * 100).round()}%',
                  meta: money(e.value),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// What to do about this month's spending: the pace against earlier
/// months, what is left of this month's income, budgets heading over,
/// categories above their usual, and the biggest expenses.
class _Guidance extends StatelessWidget {
  const _Guidance({required this.insights, required this.categoryName});

  final SpendingInsights insights;
  final String Function(String id) categoryName;

  @override
  Widget build(BuildContext context) {
    final i = insights;
    final hidden = context.amountsHidden;
    String m(Money v) => maskAmount(v, hidden);
    final byDay = 'by the ${ordinal(i.dayOfMonth)}';
    final ahead = i.aheadOfUsual;
    final banners = <Widget>[
      if (!i.hasHistory)
        MinimalBanner(
          title: 'On pace for about ${m(i.projectedMonth)} this month',
          message:
              '${m(i.spentSoFar)} spent in ${i.dayOfMonth} days, kept up for '
              'the whole month. Comparisons with earlier months start once a '
              'full month is recorded from the 1st.',
        )
      else if (ahead.isPositive)
        MinimalBanner(
          tone: MinimalTone.warning,
          icon: LucideIcons.trendingUp,
          title: '${m(ahead)} more than usual $byDay',
          message:
              '${m(i.spentSoFar)} spent so far; earlier months averaged '
              '${m(i.usualByToday)} $byDay. If the rest of the month goes '
              'as usual, it ends near ${m(i.projectedMonth)} '
              '(usual month: ${m(i.usualMonth)}).',
        )
      else
        MinimalBanner(
          tone: MinimalTone.success,
          icon: LucideIcons.trendingDown,
          title: '${m(ahead.abs())} less than usual $byDay',
          message:
              '${m(i.spentSoFar)} spent so far; earlier months averaged '
              '${m(i.usualByToday)} $byDay. On course for about '
              '${m(i.projectedMonth)} (usual month: ${m(i.usualMonth)}).',
        ),
      if (i.earnedSoFar.isPositive)
        if (i.leftOver.isNegative)
          MinimalBanner(
            tone: MinimalTone.destructive,
            title: 'Spent ${m(i.leftOver.abs())} more than came in',
            message:
                'So far this month ${m(i.earnedSoFar)} came in and '
                '${m(i.spentSoFar)} went out. Income you are still expecting '
                'this month will narrow the gap.',
          )
        else
          MinimalBanner(
            icon: LucideIcons.piggyBank,
            title: '${m(i.leftOver)} left from this month\'s income',
            message: i.perDayToBreakEven == null
                ? null
                : 'To keep spending under income, stay within '
                      '${m(i.perDayToBreakEven!)} a day for the last '
                      '${i.daysLeft} days.',
          ),
    ];
    final risks = i.budgetsAtRisk;
    final above = i.categoriesAboveUsual.take(4).toList();
    final biggest = i.biggestThisMonth();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final b in banners)
          Padding(padding: MinimalInsets.horizontal16Vertical8, child: b),
        if (risks.isNotEmpty) ...[
          MinimalSectionHeader(
            'Budgets heading over',
            count: '${risks.length}',
          ),
          MinimalListSection(
            children: [
              for (final r in risks)
                MinimalListTile(
                  title: r.budget.name,
                  icon: LucideIcons.triangleAlert,
                  subtitle: r.budget.remaining.isPositive
                      ? 'At this rate ${m(r.projected)} of '
                            '${m(r.budget.targetAmount)}. Keep to '
                            '${m(r.perDayLeft)} a day for ${r.daysLeft} '
                            'days.'
                      : 'Already ${m(r.budget.remaining.abs())} over '
                            '${m(r.budget.targetAmount)}.',
                  chevron: true,
                  onTap: () => context.pushNamed(
                    Routes.budget.name,
                    pathParameters: {'budgetId': r.budget.id},
                  ),
                ),
            ],
          ),
        ],
        if (above.isNotEmpty) ...[
          MinimalSectionHeader('More than usual', count: '${above.length}'),
          MinimalListSection(
            children: [
              for (final c in above)
                MinimalListTile(
                  title: categoryName(c.categoryId),
                  icon: LucideIcons.arrowUpRight,
                  subtitle: c.usual.isZero
                      ? 'Usually nothing $byDay'
                      : 'Usually ${m(c.usual)} $byDay',
                  meta: '+${m(c.now - c.usual)}',
                ),
            ],
          ),
        ],
        if (biggest.isNotEmpty) ...[
          const MinimalSectionHeader('Biggest this month'),
          MinimalListSection(
            children: [
              for (final e in biggest)
                MinimalListTile(
                  title: e.note.isNotEmpty
                      ? e.note
                      : categoryName(e.categoryId),
                  subtitle:
                      '${categoryName(e.categoryId)} · ${formatDay(e.date)}',
                  meta: m(e.amount),
                  chevron: true,
                  onTap: () => context.pushNamed(
                    Routes.editExpense.name,
                    pathParameters: {'expenseId': e.id},
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Month or year, and which one: arrows step through them, the select
/// jumps to any one from the first record to now.
class _PeriodPicker extends StatelessWidget {
  const _PeriodPicker({
    required this.period,
    required this.first,
    required this.onChanged,
    this.inline = false,
  });

  final AnalyticsPeriod period;
  final DateTime first;
  final ValueChanged<AnalyticsPeriod> onChanged;

  /// Everything on one row, for the one-screen layout.
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final p = period;
    final today = p.today;
    final options = <DateTime>[
      if (p.year)
        for (var y = today.year; y >= first.year; y--) DateTime(y)
      else
        for (
          var m = DateTime(today.year, today.month);
          !m.isBefore(DateTime(first.year, first.month));
          m = DateTime(m.year, m.month - 1)
        )
          m,
    ];
    final earliest = options.last;
    String label(DateTime d) =>
        AnalyticsPeriod(year: p.year, anchor: d, today: today).name;
    final kind = MinimalSegmentedButton<bool>(
      value: p.year,
      segments: const [
        MinimalButtonSegment(false, 'Month'),
        MinimalButtonSegment(true, 'Year'),
      ],
      // Keep the same month or year when switching.
      onChanged: (y) {
        var anchor = !y && p.current ? today : p.start;
        final firstMonth = DateTime(first.year, first.month);
        if (anchor.isBefore(firstMonth)) anchor = firstMonth;
        onChanged(AnalyticsPeriod(year: y, anchor: anchor, today: today));
      },
    );
    final which = Row(
      children: [
        MinimalIconButton(
          LucideIcons.chevronLeft,
          label: p.year ? 'Previous year' : 'Previous month',
          variant: MinimalIconButtonVariant.outline,
          onPressed: p.start.isAfter(earliest)
              ? () => onChanged(p.shift(-1))
              : null,
        ),
        const MinimalGap(MinimalSpacing.s8),
        Expanded(
          child: MinimalSelect<DateTime>(
            label: p.year ? 'Year' : 'Month',
            value: p.start,
            options: [
              for (final d in options) MinimalSelectOption(d, label(d)),
            ],
            onChanged: (d) => onChanged(
              AnalyticsPeriod(year: p.year, anchor: d, today: today),
            ),
          ),
        ),
        const MinimalGap(MinimalSpacing.s8),
        MinimalIconButton(
          LucideIcons.chevronRight,
          label: p.year ? 'Next year' : 'Next month',
          variant: MinimalIconButtonVariant.outline,
          onPressed: p.current ? null : () => onChanged(p.shift(1)),
        ),
      ],
    );
    if (inline) {
      return Padding(
        padding: MinimalInsets.horizontal16Vertical8,
        child: Row(
          children: [
            SizedBox(width: 180, child: kind),
            const MinimalGap(MinimalSpacing.s12),
            SizedBox(width: 380, child: which),
          ],
        ),
      );
    }
    return Padding(
      padding: MinimalInsets.horizontal16Vertical8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [kind, const MinimalGap(MinimalSpacing.s8), which],
      ),
    );
  }
}
