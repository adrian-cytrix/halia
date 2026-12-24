import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/ledger/account_ledger.dart';
import '../../domain/ledger/reconcile_sheet.dart';
import '../../domain/ledger/statement_months.dart';
import '../../domain/models/reconciliation.dart';
import '../bloc/ledger/ledger_bloc.dart';
import '../icons.dart';
import '../router/routes.dart';
import '../widgets/adaptive.dart';
import '../widgets/ledger_names.dart';
import '../widgets/lookups.dart';
import '../widgets/private_amounts.dart';

/// A bank account's ledger: every record that moved its balance, with the
/// balance after each and whether it is reconciled.
class AccountLedgerScreen extends StatelessWidget {
  const AccountLedgerScreen({super.key, required this.accountId});

  final String accountId;

  @override
  Widget build(BuildContext context) {
    void go(Routes route) =>
        context.pushNamed(route.name, pathParameters: {'accountId': accountId});
    return BlocConsumer<LedgerBloc, LedgerState>(
      listenWhen: (a, b) =>
          b is LedgerLoaded &&
          b.failure != null &&
          (a is! LedgerLoaded || a.failureSeq != b.failureSeq),
      listener: (context, s) => showMinimalSnackBar(
        context,
        (s as LedgerLoaded).failure!.userMessage,
      ),
      builder: (context, state) => MinimalScaffold(
        topBar: MinimalAppBar(
          title: state is LedgerLoaded
              ? state.sheet.ledger.account.name
              : 'Ledger',
          actions: [
            const HideAmountsButton(),
            if (state is LedgerLoaded)
              MinimalIconButton(
                LucideIcons.pencil,
                label: 'Edit account',
                onPressed: () => go(Routes.editAccount),
              ),
          ],
        ),
        body: switch (state) {
          LedgerLoading() => const MinimalLoadingState(),
          LedgerMissing() => const MinimalEmptyState(
            icon: LucideIcons.wallet,
            title: 'This account no longer exists',
          ),
          LedgerError(:final failure) => MinimalErrorState(
            title: "Couldn't load the ledger",
            message: failure.userMessage,
            onRetry: () =>
                context.read<LedgerBloc>().add(LoadLedger(accountId)),
          ),
          LedgerLoaded(:final sheet) => _Ledger(sheet: sheet),
        },
        footer: state is LedgerLoaded
            ? MinimalButton(
                switch (state.sheet) {
                  ReconcileSheet(open: _?) => 'Continue reconciling',
                  ReconcileSheet(nextMonth: final m?) =>
                    'Reconcile ${formatMonth(m.month)}',
                  _ => 'Reconcile with a statement',
                },
                expand: true,
                onPressed: () => go(Routes.reconcile),
              )
            : null,
      ),
    );
  }
}

class _Ledger extends HookWidget {
  const _Ledger({required this.sheet});

  final ReconcileSheet sheet;

  @override
  Widget build(BuildContext context) {
    final onlyOpen = useState(false);
    final ledger = sheet.ledger;
    final last = sheet.last;
    final rows = [
      for (final r in ledger.rows.reversed)
        if (!onlyOpen.value || _isOpen(sheet.statusOf(r.entry))) r,
    ];
    final wide = MediaQuery.sizeOf(context).width >= Breakpoints.rail;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MinimalStatRow(
          children: [
            MinimalStat(
              label: 'Balance',
              large: true,
              value: context.amount(ledger.account.balance),
            ),
            MinimalStat(
              label: last == null
                  ? 'Reconciled'
                  : 'Reconciled to ${formatDay(last.statementDate)}',
              value: last == null
                  ? 'Never'
                  : context.amount(last.endingBalance),
            ),
          ],
        ),
        if (!sheet.drift.isZero)
          Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: MinimalBanner(
              tone: MinimalTone.warning,
              title: 'Reconciled records have changed',
              message:
                  'They are ${context.amount(sheet.drift, signed: true)} off '
                  'the ${formatDay(last!.statementDate)} statement: one was '
                  'edited, deleted or moved, or the balance was typed over. '
                  'Edited ones say "Changed" below.',
            ),
          ),
        if (sheet.months.isNotEmpty) _Months(sheet: sheet),
        if (ledger.rows.isEmpty)
          const MinimalEmptyState(
            icon: LucideIcons.receipt,
            title: 'Nothing recorded yet',
            body:
                'Expenses, incomes, transfers, loan payments and trades on '
                'this account show up here.',
          )
        else ...[
          Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: MinimalSegmentedButton<bool>(
              value: onlyOpen.value,
              expand: !wide,
              small: true,
              segments: const [
                MinimalButtonSegment(false, 'All records'),
                MinimalButtonSegment(true, 'Not reconciled'),
              ],
              onChanged: (v) => onlyOpen.value = v,
            ),
          ),
          if (rows.isEmpty)
            const MinimalEmptyState(
              icon: LucideIcons.circleCheck,
              title: 'Everything is reconciled',
            )
          else if (wide)
            _Table(sheet: sheet, rows: rows, showOpening: !onlyOpen.value)
          else
            _List(sheet: sheet, rows: rows, showOpening: !onlyOpen.value),
        ],
      ],
    );
  }

  static bool _isOpen(EntryStatus s) => switch (s) {
    EntryStatus.uncleared || EntryStatus.ticked => true,
    EntryStatus.reconciled || EntryStatus.changed => false,
  };
}

String? _statusLabel(EntryStatus s) => switch (s) {
  EntryStatus.uncleared => null,
  EntryStatus.ticked => 'Ticked',
  EntryStatus.reconciled => 'Reconciled',
  EntryStatus.changed => 'Changed',
};

/// From tablet width up: a bank book, with money out and in side by side.
class _Table extends StatelessWidget {
  const _Table({
    required this.sheet,
    required this.rows,
    required this.showOpening,
  });

  final ReconcileSheet sheet;
  final List<LedgerRow> rows;
  final bool showOpening;

  @override
  Widget build(BuildContext context) {
    final names = LedgerNames.watch(context);
    MinimalCell status(EntryStatus s) => switch (_statusLabel(s)) {
      null => const MinimalCell(''),
      final label => MinimalCell.badge(
        label,
        tone: switch (s) {
          EntryStatus.reconciled => MinimalTone.success,
          EntryStatus.changed => MinimalTone.warning,
          _ => MinimalTone.neutral,
        },
      ),
    };
    return MinimalTable(
      columns: const [
        MinimalColumn('Date', width: 92),
        MinimalColumn('Record', flex: 2),
        MinimalColumn('Note', flex: 2),
        MinimalColumn('Status', width: 108),
        MinimalColumn('Out', width: 116, numeric: true),
        MinimalColumn('In', width: 116, numeric: true),
        MinimalColumn('Balance', width: 124, numeric: true),
      ],
      rows: [
        for (final (:entry, :balance) in rows)
          MinimalTableRow([
            MinimalCell(formatDay(entry.date)),
            MinimalCell(names.title(entry), strong: true),
            MinimalCell(entry.note),
            status(sheet.statusOf(entry)),
            MinimalCell(
              entry.amount.isNegative ? context.amount(-entry.amount) : '',
            ),
            MinimalCell(
              entry.amount.isNegative ? '' : context.amount(entry.amount),
            ),
            MinimalCell(context.amount(balance)),
          ], onPressed: openLedgerEntry(context, entry)),
        if (showOpening)
          MinimalTableRow([
            const MinimalCell(''),
            const MinimalCell('Starting balance'),
            const MinimalCell(''),
            const MinimalCell(''),
            const MinimalCell(''),
            const MinimalCell(''),
            MinimalCell(context.amount(sheet.ledger.opening)),
          ]),
      ],
    );
  }
}

/// On a phone: a row per record, its balance under it.
class _List extends StatelessWidget {
  const _List({
    required this.sheet,
    required this.rows,
    required this.showOpening,
  });

  final ReconcileSheet sheet;
  final List<LedgerRow> rows;
  final bool showOpening;

  @override
  Widget build(BuildContext context) {
    final names = LedgerNames.watch(context);
    return MinimalListSection(
      children: [
        for (final (:entry, :balance) in rows)
          MinimalListTile(
            title: names.title(entry),
            subtitle: [
              formatDay(entry.date),
              ?_statusLabel(sheet.statusOf(entry)),
              if (entry.note.isNotEmpty) entry.note,
            ].join(' · '),
            below: Text('Balance ${context.amount(balance)}'),
            icon: names.icon(entry),
            meta: context.amount(entry.amount, signed: true),
            onTap: openLedgerEntry(context, entry),
          ),
        if (showOpening)
          MinimalListTile(
            title: 'Starting balance',
            icon: LucideIcons.flag,
            meta: context.amount(sheet.ledger.opening),
          ),
      ],
    );
  }
}

/// Each month and whether it is reconciled, newest first. Tapping one that
/// isn't starts it; the latest finished one can be reopened.
class _Months extends HookWidget {
  const _Months({required this.sheet});

  final ReconcileSheet sheet;

  /// How many show before "Show all".
  static const _recent = 3;

  @override
  Widget build(BuildContext context) {
    final showAll = useState(false);
    final months = sheet.months.reversed.toList();
    final left = months.where((m) => m.status != MonthStatus.reconciled).length;

    Future<void> reopen(Reconciliation r) async {
      final sure = await showMinimalDialog<bool>(
        context,
        builder: (_) => MinimalDialog(
          title: 'Reopen the ${formatDay(r.statementDate)} reconciliation?',
          message: r.adjustment.isZero
              ? 'Its ticks stay, so you can correct them and finish again.'
              : 'Its ticks stay. The adjustment is taken back out of the '
                    'balance.',
          confirmLabel: 'Reopen',
          cancelLabel: 'Cancel',
        ),
      );
      if ((sure ?? false) && context.mounted) {
        context.read<LedgerBloc>().add(ReopenReconciliation(r.id));
      }
    }

    void reconcile([DateTime? ending]) => context.pushNamed(
      Routes.reconcile.name,
      pathParameters: {'accountId': sheet.ledger.account.id},
      queryParameters: {
        if (ending != null) 'date': ending.toIso8601String().split('T').first,
      },
    );

    Widget tile(StatementMonth m) {
      final s = m.statement;
      final canReopen =
          m.status == MonthStatus.reconciled &&
          !m.isIncluded &&
          s == sheet.last &&
          sheet.open == null;
      return MinimalListTile(
        title: formatMonth(m.month),
        subtitle: [
          switch (m.status) {
            MonthStatus.notDone => 'Not done',
            MonthStatus.inProgress when m.isIncluded => 'In progress',
            MonthStatus.inProgress =>
              'In progress to ${formatDay(s!.statementDate)}',
            MonthStatus.reconciled when m.isIncluded => 'Reconciled',
            MonthStatus.reconciled =>
              'Reconciled to ${formatDay(s!.statementDate)}',
          },
          if (m.isIncluded) 'With the ${formatDay(s!.statementDate)} statement',
          if (!m.isIncluded && s != null && !s.adjustment.isZero)
            'Adjusted by ${context.amount(s.adjustment, signed: true)}',
        ].join(' · '),
        below: canReopen ? const Text('Tap to reopen') : null,
        icon: switch (m.status) {
          MonthStatus.notDone => LucideIcons.circleDashed,
          MonthStatus.inProgress => LucideIcons.circleDot,
          MonthStatus.reconciled => LucideIcons.circleCheck,
        },
        meta: m.isIncluded || s == null
            ? null
            : context.amount(s.endingBalance),
        onTap: switch (m.status) {
          MonthStatus.inProgress => reconcile,
          MonthStatus.notDone when sheet.open == null => () => reconcile(
            m.ending,
          ),
          MonthStatus.reconciled when canReopen => () => reopen(s!),
          _ => null,
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MinimalSectionHeader(
          'Months',
          count: left == 0 ? 'All reconciled' : '$left to do',
        ),
        MinimalListSection(
          children: [
            for (final m in showAll.value ? months : months.take(_recent))
              tile(m),
            if (months.length > _recent)
              MinimalListTile(
                title: showAll.value
                    ? 'Show fewer'
                    : 'Show all ${months.length} months',
                icon: showAll.value
                    ? LucideIcons.chevronUp
                    : LucideIcons.chevronDown,
                onTap: () => showAll.value = !showAll.value,
              ),
          ],
        ),
      ],
    );
  }
}
