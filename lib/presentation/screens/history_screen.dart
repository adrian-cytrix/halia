import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/account.dart';
import '../../domain/money/money.dart';
import '../bloc/attachment/attachment_bloc.dart';
import '../bloc/expense/expense_bloc.dart';
import '../bloc/income/income_bloc.dart';
import '../bloc/loan/loan_bloc.dart';
import '../../domain/models/loan_entry.dart';
import '../bloc/transfer/transfer_bloc.dart';
import '../icons.dart';
import '../widgets/private_amounts.dart';
import '../router/routes.dart';
import '../theme/halia_theme.dart';
import '../widgets/lookups.dart';
import '../widgets/wallet_filter.dart';

enum _Filter { all, expenses, incomes, transfers }

enum _Kind { expense, income, transfer, loan }

/// One row: an expense, an income, a transfer between accounts, or money
/// moving between an account and a loan (borrowed or repaid). For a loan
/// row, [toAccountId] holds the loan's id.
typedef _Item = ({
  String id,
  _Kind kind,

  /// Negative for expenses; transfers are positive and don't count
  /// toward a month's net.
  Money signed,
  DateTime date,
  String categoryId,
  String note,
  String accountId,
  String toAccountId,
});

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

class HistoryScreen extends HookWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final filter = useState(_Filter.all);
    final wallet = useState(allWallets);
    final query = useTextEditingController();
    useListenable(query);
    final expenseState = context.watch<ExpenseBloc>().state;
    final incomeState = context.watch<IncomeBloc>().state;
    final transferState = context.watch<TransferBloc>().state;
    final loanState = context.watch<LoanBloc>().state;
    final loanEntries = loanState is LoanLoaded
        ? loanState.entries
        : const <LoanEntry>[];
    final loanNames = {
      if (loanState is LoanLoaded)
        for (final l in loanState.loans) l.id: l.name,
    };
    final expenseCats = watchExpenseCategories(context);
    final incomeCats = watchIncomeCategories(context);
    final accounts = watchAccounts(context);
    final currency = watchDefaultCurrency(context);

    final loading =
        expenseState is! ExpenseLoaded && expenseState is! ExpenseError ||
        incomeState is! IncomeLoaded && incomeState is! IncomeError ||
        transferState is TransferLoading;
    final failure = switch ((expenseState, incomeState, transferState)) {
      (ExpenseError(:final failure), _, _) => failure,
      (_, IncomeError(:final failure), _) => failure,
      (_, _, TransferError(:final failure)) => failure,
      _ => null,
    };

    final expenses = expenseState is ExpenseLoaded
        ? expenseState.expenses
        : const [];
    final incomes = incomeState is IncomeLoaded
        ? incomeState.incomes
        : const [];
    final transfers = transferState is TransferLoaded
        ? transferState.transfers
        : const [];

    final items = useMemoized(() {
      final f = filter.value;
      final all = <_Item>[
        if (f == _Filter.all || f == _Filter.expenses)
          for (final e in expenses)
            (
              id: e.id,
              kind: _Kind.expense,
              signed: -e.amount,
              date: e.date,
              categoryId: e.categoryId,
              note: e.note,
              accountId: e.accountId,
              toAccountId: '',
            ),
        if (f == _Filter.all || f == _Filter.incomes)
          for (final i in incomes)
            (
              id: i.id,
              kind: _Kind.income,
              signed: i.amount,
              date: i.date,
              categoryId: i.categoryId,
              note: i.note,
              accountId: i.accountId,
              toAccountId: '',
            ),
        if (f == _Filter.all || f == _Filter.transfers)
          for (final t in transfers)
            (
              id: t.id,
              kind: _Kind.transfer,
              signed: t.amount,
              date: t.date,
              categoryId: '',
              note: t.note,
              accountId: t.fromAccountId,
              toAccountId: t.toAccountId,
            ),
        if (f == _Filter.all || f == _Filter.transfers)
          for (final e in loanEntries)
            (
              id: e.id,
              kind: _Kind.loan,
              signed: e.signed,
              date: e.date,
              categoryId: '',
              note: e.note,
              accountId: e.accountId,
              toAccountId: e.loanId,
            ),
      ];
      return all..sort((a, b) => b.date.compareTo(a.date));
    }, [expenses, incomes, transfers, loanEntries, filter.value]);

    String accountName(String id) =>
        accountById(accounts, id)?.name ?? 'Deleted account';

    String title(_Item it) => switch (it.kind) {
      _Kind.expense => categoryById(expenseCats, it.categoryId).name,
      _Kind.income => categoryById(incomeCats, it.categoryId).name,
      _Kind.transfer => 'Transfer',
      _Kind.loan =>
        it.signed.isNegative
            ? 'Paid ${loanNames[it.toAccountId] ?? 'a loan'}'
            : 'Borrowed from ${loanNames[it.toAccountId] ?? 'a loan'}',
    };

    // A wallet's own records, and transfers or loan money in or out of it.
    final w = wallet.value;
    final inWallet = w == allWallets || accountById(accounts, w) == null
        ? items
        : [
            for (final it in items)
              if (it.accountId == w ||
                  it.kind == _Kind.transfer && it.toAccountId == w)
                it,
          ];

    final q = query.text.trim().toLowerCase();
    final shown = q.isEmpty
        ? inWallet
        : [
            for (final it in inWallet)
              if (title(it).toLowerCase().contains(q) ||
                  it.note.toLowerCase().contains(q) ||
                  (it.kind == _Kind.transfer || it.kind == _Kind.loan) &&
                      (accountName(it.accountId).toLowerCase().contains(q) ||
                          accountName(it.toAccountId)
                              .toLowerCase()
                              .contains(q)))
                it,
          ];

    // Grouped by month, newest first.
    final groups = <(int, int), List<_Item>>{};
    for (final it in shown) {
      (groups[(it.date.year, it.date.month)] ??= []).add(it);
    }

    Widget body;
    if (failure != null) {
      body = MinimalErrorState(
        title: "Couldn't load history",
        message: failure.userMessage,
        onRetry: () {
          context.read<ExpenseBloc>().add(const LoadAllExpenses());
          context.read<IncomeBloc>().add(const LoadIncomes());
          context.read<TransferBloc>().add(const LoadTransfers());
        },
      );
    } else if (loading) {
      body = const MinimalLoadingState();
    } else if (items.isEmpty) {
      body = filter.value == _Filter.transfers
          ? MinimalEmptyState(
              icon: LucideIcons.arrowLeftRight,
              title: 'No transfers yet',
              body: 'Money you move between accounts shows up here.',
              actionLabel: 'New transfer',
              onAction: () => context.pushNamed(Routes.transfer.name),
            )
          : MinimalEmptyState(
              icon: LucideIcons.history,
              title: 'Nothing here yet',
              body: 'Expenses, incomes and transfers you add show up here.',
              actionLabel: 'Add expense',
              onAction: () => context.pushNamed(Routes.addExpense.name),
            );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (shown.isEmpty)
            const MinimalEmptyState(
              icon: LucideIcons.search,
              title: 'No matches',
            ),
          for (final MapEntry(key: (year, month), value: list)
              in groups.entries) ...[
            MinimalSectionHeader(
              '${_months[month - 1]} $year',
              // Net flow in the default currency; transfers and other
              // currencies are left out.
              trailing: Text(
                context.amount(
                  list
                      .where(
                        (i) =>
                            i.kind != _Kind.transfer &&
                            i.kind != _Kind.loan &&
                            i.signed.currency == currency,
                      )
                      .map((i) => i.signed)
                      .sum(currency),
                  signed: true,
                ),
                style: context.minimalTheme.text.mono,
              ),
            ),
            MinimalListSection(
              children: [
                for (final it in list)
                  if (it.kind == _Kind.loan)
                    MinimalListTile(
                      title: title(it),
                      subtitle: [
                        formatDay(it.date),
                        accountName(it.accountId),
                        if (it.note.isNotEmpty) it.note,
                      ].join(' · '),
                      icon: LucideIcons.handCoins,
                      meta: context.amount(it.signed, signed: true),
                      onTap: () => context.pushNamed(
                        Routes.editLoanEntry.name,
                        pathParameters: {'entryId': it.id},
                      ),
                    )
                  else if (it.kind == _Kind.transfer)
                    _TransferTile(
                      item: it,
                      from: accountById(accounts, it.accountId),
                      to: accountById(accounts, it.toAccountId),
                    )
                  else
                    _RecordTile(
                      item: it,
                      title: title(it),
                      categories: it.kind == _Kind.income
                          ? incomeCats
                          : expenseCats,
                      accountName: accountById(accounts, it.accountId)?.name,
                    ),
              ],
            ),
          ],
        ],
      );
    }

    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: 'History',
        actions: [
          const HideAmountsButton(),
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
          Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: MinimalSegmentedButton<_Filter>(
              value: filter.value,
              expand: true,
              small: true,
              segments: const [
                MinimalButtonSegment(_Filter.all, 'All'),
                MinimalButtonSegment(_Filter.expenses, 'Expenses'),
                MinimalButtonSegment(_Filter.incomes, 'Incomes'),
                MinimalButtonSegment(_Filter.transfers, 'Transfers'),
              ],
              onChanged: (v) => filter.value = v,
            ),
          ),
          if (accounts.length > 1)
            Padding(
              padding: MinimalInsets.horizontal16Vertical8,
              child: WalletFilter(
                accounts: accounts,
                value: wallet.value,
                onChanged: (v) => wallet.value = v,
              ),
            ),
          Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: MinimalSearchField(
              hint: 'Search category, note or account',
              controller: query,
              clearable: true,
            ),
          ),
          body,
        ],
      ),
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({
    required this.item,
    required this.title,
    required this.categories,
    required this.accountName,
  });

  final _Item item;
  final String title;
  final List categories;
  final String? accountName;

  @override
  Widget build(BuildContext context) {
    final cat = categoryById(categories.cast(), item.categoryId);
    final hasFiles = context.select<AttachmentBloc, bool>((b) {
      final s = b.state;
      return s is AttachmentLoaded && s.ownerIds.contains(item.id);
    });
    final parts = [
      formatDay(item.date),
      ?accountName,
      if (item.note.isNotEmpty) item.note,
    ];
    return MinimalListTile(
      title: title,
      subtitle: parts.join(' · '),
      icon: iconForKey(cat.iconKey),
      iconColor: HaliaTheme.user(cat.colorHex),
      trailing: hasFiles
          ? Icon(
              LucideIcons.paperclip,
              size: 14,
              color: context.minimalTheme.mutedForeground,
              semanticLabel: 'Has attachments',
            )
          : null,
      meta: context.amount(item.signed, signed: true),
      onTap: () => item.kind == _Kind.income
          ? context.pushNamed(
              Routes.editIncome.name,
              pathParameters: {'incomeId': item.id},
            )
          : context.pushNamed(
              Routes.editExpense.name,
              pathParameters: {'expenseId': item.id},
            ),
    );
  }
}

class _TransferTile extends StatelessWidget {
  const _TransferTile({required this.item, this.from, this.to});

  final _Item item;
  final Account? from;
  final Account? to;

  @override
  Widget build(BuildContext context) {
    final fromName = from?.name ?? 'Deleted account';
    final toName = to?.name ?? 'Deleted account';
    // Recovered transfers from before they were recorded have no amount.
    final known = !item.signed.isZero;
    final amount = context.amount(item.signed);
    return MinimalListTile(
      title: '$fromName to $toName',
      subtitle: [
        'Transfer',
        formatDay(item.date),
        if (!known) 'Amount not recorded',
        if (item.note.isNotEmpty) item.note,
      ].join(' · '),
      icon: LucideIcons.arrowLeftRight,
      meta: known ? amount : '—',
      onTap: () => context.pushNamed(
        Routes.editTransfer.name,
        pathParameters: {'transferId': item.id},
      ),
    );
  }
}
