import 'package:file_picker/file_picker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/ledger/account_ledger.dart';
import '../../domain/ledger/reconcile_sheet.dart';
import '../../domain/ledger/statement_matcher.dart';
import '../../domain/ledger/statement_parser.dart';
import '../../domain/money/money.dart';
import '../bloc/assistant/assistant_bloc.dart';
import '../bloc/ledger/ledger_bloc.dart';
import '../bloc/ledger/statement_import_cubit.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import '../router/record_preset.dart';
import '../router/routes.dart';
import '../widgets/ledger_names.dart';
import '../widgets/lookups.dart';
import '../widgets/private_amounts.dart';

/// Checks a bank account against a statement: enter its ending date and
/// balance, tick the records that are on it (by hand, or matched from the
/// statement's file), and finish when the two agree.
class ReconcileScreen extends HookWidget {
  const ReconcileScreen({super.key, required this.accountId, this.endingDate});

  final String accountId;

  /// The ending date to start with; the oldest unfinished month's if null.
  final DateTime? endingDate;

  @override
  Widget build(BuildContext context) {
    // Which one was open, to tell a finish from a discard once it closes.
    final openId = useRef<String?>(null);
    return MultiBlocListener(
      listeners: [
        BlocListener<LedgerBloc, LedgerState>(listener: _onFailure),
        // Leaves once the open reconciliation was finished or discarded.
        BlocListener<LedgerBloc, LedgerState>(
          listenWhen: (a, b) =>
              a is LedgerLoaded &&
              b is LedgerLoaded &&
              a.sheet.open != null &&
              b.sheet.open == null,
          listener: (context, s) => _onClosed(context, s, openId.value),
        ),
        BlocListener<StatementImportCubit, StatementImportState>(
          listenWhen: (a, b) => a.failureSeq != b.failureSeq,
          listener: (context, s) {
            if (s.failure case final f?) {
              showMinimalSnackBar(context, f.userMessage);
            }
          },
        ),
      ],
      child: BlocBuilder<LedgerBloc, LedgerState>(
        builder: (context, state) {
          if (state is LedgerLoaded && state.sheet.open != null) {
            openId.value = state.sheet.open!.id;
          }
          return switch (state) {
            LedgerLoaded(:final sheet) when sheet.open != null => _Working(
              sheet: sheet,
            ),
            LedgerLoaded(:final sheet) => _Start(
              sheet: sheet,
              endingDate: endingDate,
            ),
            _ => MinimalScaffold(
              topBar: const MinimalAppBar(title: 'Reconcile'),
              body: switch (state) {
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
                _ => const MinimalLoadingState(),
              },
            ),
          };
        },
      ),
    );
  }

  static void _onFailure(BuildContext context, LedgerState s) {
    if (s is LedgerLoaded && s.failure != null) {
      showMinimalSnackBar(context, s.failure!.userMessage);
    }
  }

  static void _onClosed(BuildContext context, LedgerState s, String? openId) {
    final last = (s as LedgerLoaded).sheet.last;
    if (last != null && last.id == openId) {
      showMinimalSnackBar(
        context,
        'Reconciled to ${formatDay(last.statementDate)}',
      );
    }
    if (context.canPop()) context.pop();
  }
}

/// Asks for the statement's ending date and balance; a statement file can
/// fill them in.
class _Start extends HookWidget {
  const _Start({required this.sheet, required this.endingDate});

  final ReconcileSheet sheet;
  final DateTime? endingDate;

  @override
  Widget build(BuildContext context) {
    final account = sheet.ledger.account;
    final last = sheet.last;
    final now = DateTime.now();
    final date = useState(
      endingDate ??
          sheet.nextMonth?.ending ??
          // Up to date, or nothing recorded yet.
          (sheet.months.isEmpty
              ? DateTime(now.year, now.month, 0)
              : DateTime(now.year, now.month, now.day)),
    );
    final balance = useTextEditingController();
    final error = useState<String?>(null);

    void start() {
      error.value = validateAmount(
        balance.text,
        account.currency,
        allowZero: true,
        allowNegative: true,
      );
      if (error.value != null) return;
      context.read<LedgerBloc>().add(
        StartReconciling(
          statementDate: date.value,
          endingBalance: Money.parse(balance.text, account.currency),
        ),
      );
    }

    return BlocListener<StatementImportCubit, StatementImportState>(
      listenWhen: (a, b) => b.statement != null && a.statement != b.statement,
      listener: (context, s) {
        final r = s.statement!;
        if (r.endDate case final d?) date.value = d;
        if (r.endingBalance case final b?) {
          balance.text = b.amount.toStringAsFixed(b.currency.scale);
          error.value = null;
        }
      },
      child: MinimalScaffold(
        topBar: MinimalAppBar(title: 'Reconcile', subtitle: account.name),
        body: MinimalForm(
          onSubmit: start,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MinimalFormSection(
                title: 'From your bank statement',
                footer: last == null
                    ? null
                    : 'Last reconciled to ${formatDay(last.statementDate)}, '
                          'at ${context.amount(last.endingBalance)}.',
                children: [
                  MinimalDatePicker(
                    label: 'Ending date',
                    value: date.value,
                    mode: MinimalDatePickerMode.date,
                    last: now,
                    onChanged: (v) => date.value = v,
                  ),
                  MinimalTextField(
                    label: 'Ending balance (${account.currency.code})',
                    controller: balance,
                    mono: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    error: error.value,
                    onChanged: (_) => error.value = null,
                  ),
                ],
              ),
              const MinimalGap(MinimalSpacing.s16),
              _Import(currency: account.currency),
            ],
          ),
        ),
        footer: MinimalButton(
          'Start reconciling',
          expand: true,
          onPressed: start,
        ),
      ),
    );
  }
}

/// The open reconciliation: ticks on one side, the statement on the other.
class _Working extends HookWidget {
  const _Working({required this.sheet});

  final ReconcileSheet sheet;

  @override
  Widget build(BuildContext context) {
    final open = sheet.open!;
    final account = sheet.ledger.account;
    final bloc = context.read<LedgerBloc>();
    final names = LedgerNames.watch(context);
    final statement = context.select<StatementImportCubit, StatementReading?>(
      (c) => c.state.statement,
    );
    final match = useMemoized(
      () => statement == null
          ? StatementMatch.none
          : StatementMatch.of(statement.lines, sheet.ledger.entries),
      [statement, sheet],
    );
    final difference = sheet.difference!;
    final agrees = difference.isZero;
    final gap = context.amount(difference, signed: true);
    final toTick = {
      for (final e in sheet.candidates)
        if (match.matchedKeys.contains(e.key) &&
            sheet.statusOf(e) == EntryStatus.uncleared)
          e.key,
    };
    final all = {for (final e in sheet.candidates) e.key};
    final allTicked = sheet.ticked.length == all.length;
    final newestFirst = sheet.candidates.reversed.toList();

    Future<bool> ask(
      String title,
      String message,
      String confirm, {
      bool destructive = false,
    }) async =>
        await showMinimalDialog<bool>(
          context,
          builder: (_) => MinimalDialog(
            title: title,
            message: message,
            confirmLabel: confirm,
            cancelLabel: 'Cancel',
            destructive: destructive,
          ),
        ) ??
        false;

    Future<void> adjust() async {
      if (await ask(
        'Finish with an adjustment?',
        'The records are $gap away from the statement. Halia adds that '
            'to the balance of ${account.name} and shows it in the ledger as '
            'a reconciliation adjustment. It does not count as income or '
            'spending.',
        'Adjust and finish',
      )) {
        bloc.add(const FinishReconciling(adjust: true));
      }
    }

    Future<void> discard() async {
      if (await ask(
        'Discard this reconciliation?',
        'The ticks are removed. Your records and balance stay as they are.',
        'Discard',
        destructive: true,
      )) {
        bloc.add(const DiscardReconciling());
      }
    }

    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: 'Reconcile',
        subtitle: '${account.name} · to ${formatDay(open.statementDate)}',
        actions: [
          const HideAmountsButton(),
          MinimalIconButton(
            LucideIcons.trash2,
            label: 'Discard reconciliation',
            onPressed: discard,
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MinimalStatRow.joined(
            children: [
              MinimalStat(
                label: 'Statement',
                value: context.amount(open.endingBalance),
              ),
              MinimalStat(
                label: 'Ticked',
                value: context.amount(sheet.clearedBalance),
              ),
              MinimalStat(
                label: 'Difference',
                value: context.amount(difference),
                tone: agrees ? MinimalTone.success : MinimalTone.warning,
              ),
            ],
          ),
          _StatementEdit(sheet: sheet, statement: statement),
          _Import(currency: account.currency),
          if (toTick.isNotEmpty)
            Padding(
              padding: MinimalInsets.horizontal16Vertical8,
              child: MinimalBanner(
                tone: MinimalTone.primary,
                icon: LucideIcons.listChecks,
                title: toTick.length == 1
                    ? '1 record matches the statement'
                    : '${toTick.length} records match the statement',
                message:
                    'Same amount, within five days. You can untick any of '
                    'them after.',
                actions: [
                  MinimalButton(
                    toTick.length == 1 ? 'Tick it' : 'Tick all matches',
                    size: MinimalButtonSize.small,
                    onPressed: () =>
                        bloc.add(TickEntries(toTick, ticked: true)),
                  ),
                ],
              ),
            ),
          if (match.missing.isNotEmpty)
            _Missing(lines: match.missing, accountId: account.id),
          MinimalSectionHeader(
            'Records in Halia',
            trailing: sheet.candidates.isEmpty
                ? null
                : MinimalButton(
                    allTicked ? 'Untick all' : 'Tick all',
                    size: MinimalButtonSize.small,
                    variant: MinimalButtonVariant.ghost,
                    onPressed: () =>
                        bloc.add(TickEntries(all, ticked: !allTicked)),
                  ),
          ),
          if (sheet.candidates.isEmpty)
            const MinimalEmptyState(
              icon: LucideIcons.receipt,
              title: 'No records to tick',
              body:
                  'Everything up to this date is already reconciled, or not '
                  'recorded yet.',
            )
          else
            MinimalListSection(
              children: [
                for (final e in newestFirst)
                  _EntryTile(
                    entry: e,
                    names: names,
                    ticked: sheet.statusOf(e) == EntryStatus.ticked,
                    // With a statement read, say which records aren't on it.
                    onStatement: statement == null
                        ? null
                        : match.matchedKeys.contains(e.key),
                  ),
              ],
            ),
        ],
      ),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MinimalButton(
            agrees
                ? 'Finish'
                : '${context.amount(difference.abs())} still to explain',
            expand: true,
            onPressed: agrees
                ? () => bloc.add(const FinishReconciling())
                : null,
          ),
          if (!agrees) ...[
            const MinimalGap(MinimalSpacing.s8),
            MinimalButton(
              'Finish with an adjustment',
              expand: true,
              variant: MinimalButtonVariant.ghost,
              onPressed: adjust,
            ),
          ],
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.entry,
    required this.names,
    required this.ticked,
    required this.onStatement,
  });

  final LedgerEntry entry;
  final LedgerNames names;
  final bool ticked;
  final bool? onStatement;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final open = openLedgerEntry(context, entry);
    return MinimalListTile(
      title: names.title(entry),
      subtitle: [
        formatDay(entry.date),
        if (entry.note.isNotEmpty) entry.note,
      ].join(' · '),
      below: switch (onStatement) {
        true => const Text('On the statement'),
        false => const Text('Not on the statement'),
        null => null,
      },
      leading: Icon(
        ticked ? LucideIcons.squareCheck : LucideIcons.square,
        color: ticked ? t.colors.foreground : t.colors.mutedForeground,
        semanticLabel: ticked ? 'Ticked' : 'Not ticked',
      ),
      selected: ticked,
      meta: context.amount(entry.amount, signed: true),
      trailing: open == null
          ? null
          : MinimalIconButton(
              LucideIcons.pencil,
              label: 'Edit record',
              onPressed: open,
            ),
      onTap: () => context.read<LedgerBloc>().add(
        TickEntries({entry.key}, ticked: !ticked),
      ),
    );
  }
}

/// Offers the date and balance printed on the file when they differ from
/// what was typed.
class _StatementEdit extends StatelessWidget {
  const _StatementEdit({required this.sheet, required this.statement});

  final ReconcileSheet sheet;
  final StatementReading? statement;

  @override
  Widget build(BuildContext context) {
    final open = sheet.open!;
    final date = statement?.endDate ?? open.statementDate;
    final balance = statement?.endingBalance ?? open.endingBalance;
    if (date == open.statementDate && balance == open.endingBalance) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: MinimalInsets.horizontal16Vertical8,
      child: MinimalBanner(
        icon: LucideIcons.fileText,
        title:
            'The file ends at ${context.amount(balance)} on ${formatDay(date)}',
        message:
            'You entered ${context.amount(open.endingBalance)} on '
            '${formatDay(open.statementDate)}.',
        actions: [
          MinimalButton(
            "Use the file's",
            size: MinimalButtonSize.small,
            variant: MinimalButtonVariant.secondary,
            onPressed: () => context.read<LedgerBloc>().add(
              UpdateStatement(statementDate: date, endingBalance: balance),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lines on the statement with no record in Halia; tap one to add it.
class _Missing extends StatelessWidget {
  const _Missing({required this.lines, required this.accountId});

  final List<StatementLine> lines;
  final String accountId;

  Future<void> _add(BuildContext context, StatementLine line) async {
    final amount = line.amount.abs();
    final text = amount.amount.toStringAsFixed(amount.currency.scale);
    void push(Routes route, {bool toThis = false}) => context.pushNamed(
      route.name,
      queryParameters: RecordPreset(
        accountId: toThis ? '' : accountId,
        toAccountId: toThis ? accountId : '',
        amount: text,
        date: line.date,
        note: line.description,
      ).toQuery(),
    );
    final mayBeOut = !line.directionKnown || line.amount.isNegative;
    final mayBeIn = !line.directionKnown || !line.amount.isNegative;
    await showMinimalActionSheet(
      context,
      title: 'Add to Halia',
      actions: [
        if (mayBeOut) ...[
          MinimalActionSheetAction(
            'Expense',
            icon: LucideIcons.receipt,
            onPressed: () => push(Routes.addExpense),
          ),
          MinimalActionSheetAction(
            'Transfer to another account',
            icon: LucideIcons.arrowUpRight,
            onPressed: () => push(Routes.transfer),
          ),
        ],
        if (mayBeIn) ...[
          MinimalActionSheetAction(
            'Income',
            icon: LucideIcons.coins,
            onPressed: () => push(Routes.addIncome),
          ),
          MinimalActionSheetAction(
            'Transfer from another account',
            icon: LucideIcons.arrowDownLeft,
            onPressed: () => push(Routes.transfer, toThis: true),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MinimalSectionHeader(
          'On the statement, not in Halia',
          count: '${lines.length}',
        ),
        MinimalListSection(
          children: [
            for (final l in lines)
              MinimalListTile(
                title: l.description.isEmpty ? 'No description' : l.description,
                subtitle: [
                  formatDay(l.date),
                  if (!l.directionKnown) 'In or out not clear',
                ].join(' · '),
                icon: LucideIcons.plus,
                meta: context.amount(l.amount, signed: l.directionKnown),
                onTap: () => _add(context, l),
              ),
          ],
        ),
      ],
    );
  }
}

/// Reads the statement from a file or pasted text.
class _Import extends HookWidget {
  const _Import({required this.currency});

  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<StatementImportCubit>().state;
    final cubit = context.read<StatementImportCubit>();
    final pasting = useState(false);
    final pasted = useTextEditingController();
    final password = useTextEditingController();
    // AI reading is offered once a key is saved under Ask AI.
    final aiName = context.select<AssistantBloc, String?>((b) {
      final s = b.state;
      return s.loaded && s.hasKey ? s.provider.label.split(' (').first : null;
    });

    Future<void> pick({required bool ai}) async {
      try {
        final files = await FilePicker.pickFiles(
          dialogTitle: 'Choose a bank statement',
          type: FileType.custom,
          allowedExtensions: StatementImportCubit.extensions,
        );
        final file = files.firstOrNull;
        if (file == null) return;
        final bytes = await file.xFile.readAsBytes();
        if (ai) {
          await cubit.readWithAi(
            bytes,
            fileName: file.name,
            currency: currency,
          );
        } else {
          await cubit.readFile(bytes, fileName: file.name, currency: currency);
        }
      } catch (_) {
        if (context.mounted) {
          showMinimalSnackBar(context, "Couldn't open that file.");
        }
      }
    }

    void unlock() {
      final text = password.text;
      if (text.isEmpty) return;
      password.clear();
      cubit.unlock(text);
    }

    final read = state.statement;
    final locked = state.locked;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MinimalSectionHeader('Match from the statement (optional)'),
        MinimalListSection(
          children: [
            if (read != null)
              MinimalListTile(
                title: state.fileName.isEmpty ? 'Statement' : state.fileName,
                subtitle:
                    '${read.lines.length} '
                    '${read.lines.length == 1 ? 'transaction' : 'transactions'}'
                    ', ${formatDay(read.lines.first.date)} to '
                    '${formatDay(read.lines.last.date)}',
                icon: LucideIcons.fileCheck,
                trailing: MinimalIconButton(
                  LucideIcons.x,
                  label: 'Remove statement',
                  onPressed: cubit.clear,
                ),
              ),
            MinimalListTile(
              title: state.reading
                  ? 'Reading ${state.fileName}…'
                  : read == null
                  ? 'Choose a file'
                  : 'Choose another file',
              subtitle: 'CSV, PDF or photo. Read on this device.',
              icon: LucideIcons.fileUp,
              enabled: !state.reading,
              onTap: () => pick(ai: false),
            ),
            if (aiName != null)
              MinimalListTile(
                title: 'Read a file with $aiName',
                subtitle: 'Sends the statement to $aiName with your key.',
                icon: LucideIcons.sparkles,
                enabled: !state.reading,
                onTap: () => pick(ai: true),
              ),
            MinimalListTile(
              title: 'Paste text',
              subtitle: 'Copied from a statement or online banking.',
              icon: LucideIcons.clipboardPaste,
              enabled: !state.reading,
              onTap: () => pasting.value = !pasting.value,
            ),
          ],
        ),
        if (locked != null)
          MinimalFormSection(
            footer: 'Used once to open the file. Halia does not keep it.',
            children: [
              MinimalTextField(
                key: const ValueKey('statement-password'),
                label: 'Password for ${locked.fileName}',
                controller: password,
                obscureText: true,
                autofocus: true,
                error: locked.wasTried
                    ? "That password didn't open the file"
                    : null,
                onSubmitted: (_) => unlock(),
              ),
              MinimalButton(
                'Open',
                variant: MinimalButtonVariant.secondary,
                onPressed: unlock,
              ),
            ],
          ),
        if (pasting.value)
          MinimalFormSection(
            children: [
              MinimalTextArea(
                key: const ValueKey('statement-text'),
                label: 'Statement lines',
                hint: '03 Nov 2026  Deposit  8,500.00  10,060.32',
                controller: pasted,
              ),
              MinimalButton(
                'Read this text',
                variant: MinimalButtonVariant.secondary,
                onPressed: () {
                  cubit.readPasted(pasted.text, currency: currency);
                  if (cubit.state.failure == null) {
                    pasted.clear();
                    pasting.value = false;
                  }
                },
              ),
            ],
          ),
      ],
    );
  }
}
