import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/loan.dart';
import '../../domain/models/loan_entry.dart';
import '../../domain/money/money.dart';
import '../bloc/expense/expense_bloc.dart';
import '../bloc/loan/loan_bloc.dart';
import '../format/due_dates.dart';
import '../widgets/private_amounts.dart';
import '../icons.dart';
import '../router/routes.dart';
import '../widgets/loan_form.dart';
import '../widgets/lookups.dart';

/// Share of the loan paid back, for a meter (0 before anything is owed).
double loanPaidRatio(Loan l) => l.total.isZero
    ? (l.isEmpty ? 0 : 1)
    : l.repaid.ratioTo(l.total).clamp(0, 1).toDouble();

/// One loan row: name, what is left of the total, and a paid meter.
class LoanTile extends StatelessWidget {
  const LoanTile(this.loan, {super.key});

  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final l = loan;
    return MinimalListTile(
      title: l.name,
      subtitle: l.isSettled
          ? 'Paid off'
          : l.isEmpty
          ? 'No amount yet'
          : _schedule(context, l) ?? 'No due date',
      icon: LucideIcons.handCoins,
      meta: l.isSettled
          ? context.amount(l.total)
          : '${context.amount(l.remaining)} left',
      muted: l.isSettled,
      // A settled loan says "Paid off" already; an open one shows how much
      // of it has been paid back so far.
      below: l.isSettled
          ? null
          : MinimalMeter(
              label: '${context.amount(l.repaid)} paid back',
              value: loanPaidRatio(l),
            ),
      chevron: true,
      onTap: () =>
          context.pushNamed(Routes.loan.name, pathParameters: {'loanId': l.id}),
    );
  }
}

String? _schedule(BuildContext context, Loan l) {
  final parts = [
    if (l.monthlyPayment case final m?) '${context.amount(m)} a month',
    if (l.dueDay case final d?)
      'Next due ${formatDay(loanNextDue(d, l.firstDueDate, DateTime.now()))}',
  ];
  return parts.isEmpty ? null : parts.join(', ');
}

class LoansScreen extends StatelessWidget {
  const LoansScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<LoanBloc>().state;
    void add() => context.pushNamed(Routes.addLoan.name);
    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: 'Loans',
        actions: [
          const HideAmountsButton(),
          MinimalIconButton(
            LucideIcons.plus,
            label: 'New loan',
            onPressed: add,
          ),
        ],
      ),
      body: switch (state) {
        LoanInitial() || LoanLoading() => const MinimalLoadingState(),
        LoanError(:final failure) => MinimalErrorState(
          title: "Couldn't load loans",
          message: failure.userMessage,
          onRetry: () => context.read<LoanBloc>().add(const LoadLoans()),
        ),
        LoanLoaded(:final loans) when loans.isEmpty => MinimalEmptyState(
          icon: LucideIcons.handCoins,
          title: 'No loans yet',
          body:
              'Add money you owe, then link your payments to it when you '
              'add an expense.',
          actionLabel: 'New loan',
          onAction: add,
        ),
        LoanLoaded(:final loans) => _LoanList(loans),
      },
    );
  }
}

class _LoanList extends StatelessWidget {
  const _LoanList(this.loans);

  final List<Loan> loans;

  @override
  Widget build(BuildContext context) {
    final open = [
      for (final l in loans)
        if (!l.isSettled) l,
    ];
    final settled = [
      for (final l in loans)
        if (l.isSettled) l,
    ];
    // Totals per currency, so mixed currencies are never added together.
    final owed = <String, Money>{};
    for (final l in open) {
      owed.update(
        l.currency.code,
        (m) => m + l.remaining,
        ifAbsent: () => l.remaining,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (owed.isNotEmpty)
          MinimalStatRow(
            children: [
              for (final m in owed.values)
                MinimalStat(label: 'Still owed', value: context.amount(m)),
            ],
          ),
        if (open.isNotEmpty) ...[
          MinimalSectionHeader('Owed', count: '${open.length}'),
          MinimalListSection(children: [for (final l in open) LoanTile(l)]),
        ],
        if (settled.isNotEmpty) ...[
          MinimalSectionHeader('Paid off', count: '${settled.length}'),
          MinimalListSection(children: [for (final l in settled) LoanTile(l)]),
        ],
      ],
    );
  }
}

Loan? _find(LoanState state, String id) => state is LoanLoaded
    ? state.loans.where((l) => l.id == id).firstOrNull
    : null;

Widget _missing(LoanState state) => MinimalScaffold(
  topBar: const MinimalAppBar(title: 'Loan'),
  body: state is LoanLoaded
      ? const MinimalEmptyState(
          icon: LucideIcons.handCoins,
          title: 'This loan no longer exists',
        )
      : const MinimalLoadingState(),
);

class LoanDetailsScreen extends StatelessWidget {
  const LoanDetailsScreen({super.key, required this.loanId});

  final String loanId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<LoanBloc>().state;
    final loan = _find(state, loanId);
    if (loan == null) return _missing(state);

    final expenseState = context.watch<ExpenseBloc>().state;
    final entries = state is LoanLoaded ? state.entries : const <LoanEntry>[];
    final accounts = watchAccounts(context);
    String from(String accountId) =>
        accountById(accounts, accountId)?.name ?? 'Deleted account';
    final rows =
        <
            ({
              DateTime date,
              String title,
              IconData icon,
              String sub,
              String meta,
              VoidCallback onTap,
            })
          >[
            for (final e in entries)
              if (e.loanId == loan.id)
                (
                  date: e.date,
                  title: e.kind == LoanEntryKind.repay ? 'Payment' : 'Borrowed',
                  icon: e.kind == LoanEntryKind.repay
                      ? LucideIcons.arrowUpRight
                      : LucideIcons.arrowDownLeft,
                  sub: [
                    formatDay(e.date),
                    from(e.accountId),
                    if (e.note.isNotEmpty) e.note,
                  ].join(' · '),
                  meta: e.kind == LoanEntryKind.repay
                      ? context.amount(-e.amount)
                      : '+${context.amount(e.amount)}',
                  onTap: () => context.pushNamed(
                    Routes.editLoanEntry.name,
                    pathParameters: {'entryId': e.id},
                  ),
                ),
            if (expenseState is ExpenseLoaded)
              for (final e in expenseState.expenses)
                if (e.paidByLender &&
                    e.loanId == loan.id &&
                    e.amount.currency == loan.currency)
                  (
                    date: e.date,
                    title: 'Bill paid by ${loan.name}',
                    icon: LucideIcons.receipt,
                    sub: [
                      formatDay(e.date),
                      if (e.note.isNotEmpty) e.note,
                    ].join(' · '),
                    meta: '+${context.amount(e.amount)}',
                    onTap: () => context.pushNamed(
                      Routes.editExpense.name,
                      pathParameters: {'expenseId': e.id},
                    ),
                  ),
          ]
          ..sort((a, b) => b.date.compareTo(a.date));
    final over = loan.remaining.isNegative;
    void record(Routes route) =>
        context.pushNamed(route.name, pathParameters: {'loanId': loan.id});

    return MinimalScaffold(
      footer: Row(
        children: [
          Expanded(
            child: MinimalButton(
              'Pay',
              icon: LucideIcons.minus,
              expand: true,
              onPressed: () => record(Routes.payLoan),
            ),
          ),
          const SizedBox(width: MinimalSpacing.s8),
          Expanded(
            child: MinimalButton(
              'Borrow more',
              icon: LucideIcons.plus,
              variant: MinimalButtonVariant.secondary,
              expand: true,
              onPressed: () => record(Routes.borrowOnLoan),
            ),
          ),
        ],
      ),
      topBar: MinimalAppBar(
        title: loan.name,
        subtitle: _schedule(context, loan),
        actions: [
          MinimalIconButton(
            LucideIcons.arrowRightLeft,
            label: 'Move past records',
            onPressed: () => context.pushNamed(
              Routes.linkLoanRecords.name,
              pathParameters: {'loanId': loan.id},
            ),
          ),
          MinimalIconButton(
            LucideIcons.pencil,
            label: 'Edit loan',
            onPressed: () => context.pushNamed(
              Routes.editLoan.name,
              pathParameters: {'loanId': loan.id},
            ),
          ),
          MinimalIconButton(
            LucideIcons.trash2,
            label: 'Delete loan',
            onPressed: () async {
              final sure =
                  await showMinimalDialog<bool>(
                    context,
                    builder: (_) => const MinimalDialog(
                      title: 'Delete this loan?',
                      message:
                          'Only a loan with no borrowing or payments can be '
                          'deleted.',
                      confirmLabel: 'Delete',
                      cancelLabel: 'Keep',
                      destructive: true,
                    ),
                  ) ??
                  false;
              if (sure && context.mounted) {
                context.read<LoanBloc>().add(DeleteLoan(loan.id));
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
              MinimalStat(label: 'Borrowed', value: context.amount(loan.total)),
              MinimalStat(label: 'Paid', value: context.amount(loan.repaid)),
              MinimalStat(
                label: over ? 'Overpaid' : 'Left',
                value: context.amount(loan.remaining.abs()),
                tone: over ? MinimalTone.warning : null,
              ),
            ],
          ),
          Padding(
            padding: MinimalInsets.horizontal16Vertical12,
            child: MinimalMeter(
              label:
                  'Owed ${context.amount(loan.opening)} as of '
                  '${formatDay(loan.openingDate)}',
              value: loanPaidRatio(loan),
              valueLabel: '${(loanPaidRatio(loan) * 100).round()}% paid',
            ),
          ),
          if (loan.note.isNotEmpty)
            Padding(
              padding: MinimalInsets.horizontal16,
              child: Text(loan.note, style: context.minimalTheme.text.caption),
            ),
          MinimalSectionHeader('Activity', count: '${rows.length}'),
          if (rows.isEmpty)
            const MinimalEmptyState(
              icon: LucideIcons.receipt,
              title: 'No payments yet',
              body:
                  'Tap Pay to record one. To move a payment you added as '
                  'an expense, use the arrows button at the top.',
            )
          else
            MinimalListSection(
              children: [
                for (final r in rows)
                  MinimalListTile(
                    title: r.title,
                    subtitle: r.sub,
                    icon: r.icon,
                    meta: r.meta,
                    onTap: r.onTap,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class AddLoanScreen extends StatelessWidget {
  const AddLoanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return LoanForm(
      title: 'New loan',
      defaultCurrency: watchDefaultCurrency(context),
      onSave: (d) {
        final id = const Uuid().v4();
        final received = d.accountId.isNotEmpty && d.opening.isPositive;
        // Money received now is borrowing into that account, so the loan
        // starts at zero and the borrowing makes up what is owed.
        context.read<LoanBloc>().add(
          AddLoan(
            Loan(
              id: id,
              name: d.name,
              opening: received ? Money.zero(d.opening.currency) : d.opening,
              openingDate: d.openingDate,
              monthlyPayment: d.monthlyPayment,
              dueDay: d.dueDay,
              firstDueDate: d.firstDueDate,
              note: d.note,
            ),
            firstBorrowing: received
                ? LoanEntry(
                    id: const Uuid().v4(),
                    loanId: id,
                    kind: LoanEntryKind.borrow,
                    accountId: d.accountId,
                    amount: d.opening,
                    date: d.openingDate,
                  )
                : null,
          ),
        );
      },
    );
  }
}

class EditLoanScreen extends StatelessWidget {
  const EditLoanScreen({super.key, required this.loanId});

  final String loanId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<LoanBloc>().state;
    final loan = _find(state, loanId);
    if (loan == null) return _missing(state);
    return LoanForm(
      key: ValueKey(loan.id),
      title: 'Edit loan',
      defaultCurrency: loan.currency,
      onLinkRecords: () => context.pushNamed(
        Routes.linkLoanRecords.name,
        pathParameters: {'loanId': loan.id},
      ),
      initial: (
        name: loan.name,
        opening: loan.opening,
        openingDate: loan.openingDate,
        monthlyPayment: loan.monthlyPayment,
        dueDay: loan.dueDay,
        firstDueDate: loan.firstDueDate,
        note: loan.note,
        accountId: '',
      ),
      onSave: (d) => context.read<LoanBloc>().add(
        UpdateLoan(
          loan.copyWith(
            name: d.name,
            opening: d.opening,
            openingDate: d.openingDate,
            monthlyPayment: () => d.monthlyPayment,
            dueDay: () => d.dueDay,
            firstDueDate: () => d.firstDueDate,
            note: d.note,
          ),
        ),
      ),
    );
  }
}
