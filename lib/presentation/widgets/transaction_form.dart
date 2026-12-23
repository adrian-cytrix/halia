import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/attachment.dart';
import '../../domain/models/category.dart';
import '../../domain/money/money.dart';
import '../bloc/assistant/assistant_bloc.dart';
import '../bloc/attachment/attachment_bloc.dart';
import '../bloc/budget/budget_bloc.dart';
import '../bloc/loan/loan_bloc.dart';
import '../bloc/receipt/receipt_scan_cubit.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import '../router/record_preset.dart';
import '../router/routes.dart';
import '../screens/assets_screen.dart' show lifeYearsText, parseLifeYears;
import 'attachments_field.dart';
import 'lookups.dart';
import 'side_sheet.dart';

/// What a [TransactionForm] hands back on save.
typedef TransactionDraft = ({
  Money amount,
  String categoryId,
  String accountId,
  String budgetId,
  String loanId,
  bool paidByLender,
  DateTime date,
  String note,

  /// Expenses only: the useful life, in months, when the purchase is
  /// tracked as a personal asset; 0 when it is not.
  int assetLifeMonths,
});

/// Files to store and stored files to remove, applied when the form saves.
typedef AttachmentChanges = ({
  List<NewAttachment> added,
  List<String> removedIds,
});

/// Stores the files added on the form and removes the ones taken off.
void applyAttachmentChanges(
  BuildContext context,
  String recordId,
  AttachmentChanges files,
) {
  final bloc = context.read<AttachmentBloc>();
  if (files.removedIds.isNotEmpty) {
    bloc.add(DeleteAttachments(files.removedIds));
  }
  if (files.added.isNotEmpty) {
    bloc.add(AddAttachments(recordId, files.added));
  }
}

/// The shared add/edit form for expenses and incomes.
///
/// Controllers and the picked values are ephemeral form state (hooks); the
/// amount is parsed with [Money.parse] in the account's currency on save.
class TransactionForm extends HookWidget {
  const TransactionForm({
    super.key,
    required this.title,
    required this.isExpense,
    required this.categories,
    required this.onSave,
    this.initial,
    this.onDelete,
    this.presetLoanId = '',
    this.preset = const RecordPreset(),
    this.recordId,
  });

  final String title;
  final bool isExpense;
  final List<ExpenseCategory> categories;
  final TransactionDraft? initial;
  final void Function(TransactionDraft draft, AttachmentChanges files) onSave;
  final VoidCallback? onDelete;

  /// For a new expense started from a loan: the lender paid it directly.
  final String presetLoanId;

  /// Fields filled in ahead on a new record.
  final RecordPreset preset;

  /// The expense or income being edited, whose stored files are listed;
  /// null for a new one.
  final String? recordId;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final accounts = watchAccounts(context);
    final budgetState = context.watch<BudgetBloc>().state;
    final budgets = budgetState is BudgetLoaded
        ? budgetState.budgets
        : const [];
    final loanState = context.watch<LoanBloc>().state;
    final loans = loanState is LoanLoaded ? loanState.loans : const [];

    final amount = useTextEditingController(
      text: initial == null
          ? preset.amount
          : initial!.amount.amount.toStringAsFixed(
              initial!.amount.currency.scale,
            ),
    );
    final note = useTextEditingController(text: initial?.note ?? preset.note);
    final categoryId = useState(
      initial?.categoryId ??
          (presetLoanId.isEmpty ? null : loanCategory(categories)?.id) ??
          categories
              .firstWhere((c) => !c.hidden, orElse: () => categories.first)
              .id,
    );
    final accountId = useState<String?>(
      initial?.accountId ??
          (preset.accountId.isEmpty ? null : preset.accountId),
    );
    final budgetId = useState(initial?.budgetId ?? '');
    // The loan whose lender paid this expense directly; empty when the
    // user paid from an account. Repayments are loan entries, not expenses.
    final lender = useState(
      initial?.paidByLender == true ? initial!.loanId : presetLoanId,
    );
    final date = useState(initial?.date ?? preset.date ?? DateTime.now());
    final amountError = useState<String?>(null);
    final accountError = useState<String?>(null);
    final initialLife = initial?.assetLifeMonths ?? 0;
    final trackAsset = useState(initialLife > 0);
    final assetLife = useTextEditingController(
      text: initialLife > 0 ? lifeYearsText(initialLife) : '3',
    );
    final lifeError = useState<String?>(null);
    final stored = context.select<AttachmentBloc, List<Attachment>>((b) {
      final s = b.state;
      return s is AttachmentLoaded && recordId != null
          ? s.of(recordId!)
          : const [];
    });
    final newFiles = useState(const <NewAttachment>[]);
    final removedIds = useState(const <String>{});
    final reading = context.select<ReceiptScanCubit, bool>(
      (c) => c.state is ReceiptScanReading,
    );
    // AI reading is offered once a key is saved under Ask AI.
    final aiName = context.select<AssistantBloc, String?>((b) {
      final s = b.state;
      return s.loaded && s.hasKey ? s.provider.label.split(' (').first : null;
    });

    final lenderPays = isExpense && lender.value.isNotEmpty;
    final loan = loans.where((l) => l.id == lender.value).firstOrNull;
    final account = lenderPays
        ? null
        : accountById(accounts, accountId.value ?? '');
    final currency = lenderPays && loan != null
        ? loan.currency as Currency
        : account?.currency ?? watchDefaultCurrency(context);

    void save() {
      final error = validateAmount(amount.text, currency);
      amountError.value = error;
      accountError.value = account == null && !lenderPays
          ? 'Choose an account'
          : null;
      final tracked = isExpense && trackAsset.value;
      final lifeMonths = tracked ? parseLifeYears(assetLife.text) : 0;
      lifeError.value = lifeMonths == null
          ? 'Enter the years it will last, e.g. 3'
          : null;
      if (error != null ||
          accountError.value != null ||
          lifeError.value != null) {
        return;
      }
      onSave(
        (
          amount: Money.parse(amount.text, currency),
          categoryId: categoryId.value,
          accountId: lenderPays ? '' : account!.id,
          budgetId: isExpense ? budgetId.value : '',
          loanId: lenderPays ? lender.value : '',
          paidByLender: lenderPays,
          date: date.value,
          note: note.text.trim(),
          assetLifeMonths: lifeMonths!,
        ),
        (added: newFiles.value, removedIds: removedIds.value.toList()),
      );
      context.pop();
    }

    if (accounts.isEmpty) {
      return MinimalScaffold(
        topBar: MinimalAppBar(title: title, leading: sideSheetLeading(context)),
        body: MinimalEmptyState(
          icon: LucideIcons.wallet,
          title: 'Add an account first',
          body: isExpense
              ? 'Expenses are paid from an account.'
              : 'Incomes are paid into an account.',
          actionLabel: 'Add account',
          onAction: () => context.pushNamed(Routes.addAccount.name),
        ),
      );
    }

    // Fills the fields from a read receipt; the user checks them and saves.
    void onScan(BuildContext context, ReceiptScanState state) {
      final cubit = context.read<ReceiptScanCubit>();
      switch (state) {
        case ReceiptScanRead(:final reading):
          final filled = <String>[];
          if (reading.total case final total?) {
            final money = Money.rounded(total, currency);
            amount.text = money.amount.toStringAsFixed(currency.scale);
            amountError.value = null;
            filled.add(MoneyFormatter.format(money));
          }
          if (reading.date case final d?) {
            date.value = d;
            filled.add(DateFormat('d MMM yyyy').format(d));
          }
          if (reading.category case final name?) {
            final match = categories.where((c) => c.name == name).firstOrNull;
            if (match != null) {
              categoryId.value = match.id;
              filled.add(match.name);
            }
          }
          if (reading.merchant case final m? when note.text.trim().isEmpty) {
            note.text = m;
            filled.add(m);
          }
          showMinimalSnackBar(
            context,
            filled.isEmpty
                ? "Couldn't find an amount or date. Try a sharper, "
                      'straight-on photo.'
                : 'Filled in ${filled.join(', ')}. Check before saving.',
          );
          cubit.reset();
        case ReceiptScanFailed(:final failure):
          showMinimalSnackBar(context, failure.userMessage);
          cubit.reset();
        case ReceiptScanIdle() || ReceiptScanReading():
          break;
      }
    }

    return BlocListener<ReceiptScanCubit, ReceiptScanState>(
      listener: onScan,
      child: MinimalScaffold(
        topBar: MinimalAppBar(
          title: title,
          leading: sideSheetLeading(context),
          actions: [
            if (onDelete != null)
              MinimalIconButton(
                LucideIcons.trash2,
                label: 'Delete',
                onPressed: () async {
                  final sure =
                      await showMinimalDialog<bool>(
                        context,
                        builder: (_) => MinimalDialog(
                          title: isExpense
                              ? 'Delete this expense?'
                              : 'Delete this income?',
                          message: 'The account balance is adjusted back.',
                          confirmLabel: 'Delete',
                          cancelLabel: 'Keep',
                          destructive: true,
                        ),
                      ) ??
                      false;
                  if (sure && context.mounted) {
                    onDelete!();
                    context.pop();
                  }
                },
              ),
          ],
        ),
        body: MinimalForm(
          onSubmit: save,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MinimalFormSection(
                children: [
                  MinimalTextField(
                    label: 'Amount (${currency.code})',
                    controller: amount,
                    mono: true,
                    autofocus: initial == null,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    error: amountError.value,
                    onChanged: (_) => amountError.value = null,
                  ),
                  if (isExpense &&
                      (loans.isNotEmpty || lender.value.isNotEmpty))
                    MinimalSelect<String>(
                      label: 'Who paid?',
                      value: lender.value,
                      options: [
                        const MinimalSelectOption(
                          '',
                          'I paid it from an account',
                        ),
                        for (final l in loans)
                          if (l.currency == currency || l.id == lender.value)
                            MinimalSelectOption(
                              l.id,
                              '${l.name} paid it directly',
                              subtitle: 'Adds to what you owe ${l.name}',
                            ),
                      ],
                      onChanged: (v) => lender.value = v,
                    ),
                  if (!lenderPays)
                    MinimalSelect<String>(
                      label: isExpense ? 'Pay from' : 'Paid into',
                      value: accountId.value,
                      prompt: 'Choose an account',
                      options: [
                        for (final a in accounts)
                          MinimalSelectOption(
                            a.id,
                            a.name,
                            subtitle: MoneyFormatter.format(a.balance),
                            icon: iconForAccountType(a.type),
                          ),
                      ],
                      onChanged: (v) {
                        accountId.value = v;
                        accountError.value = null;
                      },
                    ),
                  if (accountError.value case final e?)
                    Padding(
                      padding: MinimalInsets.horizontal12,
                      child: Text(
                        e,
                        style: t.text.caption.copyWith(
                          color: t.colors.destructive,
                        ),
                      ),
                    ),
                  MinimalSelect<String>(
                    label: 'Category',
                    value: categoryId.value,
                    options: [
                      for (final c in categories)
                        if (!c.hidden || c.id == categoryId.value)
                          MinimalSelectOption(
                            c.id,
                            c.name,
                            icon: iconForKey(c.iconKey),
                          ),
                    ],
                    onChanged: (v) => categoryId.value = v,
                  ),
                  if (isExpense)
                    MinimalSelect<String>(
                      label: 'Budget (optional)',
                      value: budgetId.value,
                      options: [
                        const MinimalSelectOption('', 'No budget'),
                        for (final b in budgets)
                          MinimalSelectOption(b.id, b.name),
                      ],
                      onChanged: (v) => budgetId.value = v,
                    ),
                  MinimalDatePicker(
                    label: 'Date',
                    value: date.value,
                    mode: MinimalDatePickerMode.date,
                    last: DateTime.now(),
                    onChanged: (v) => date.value = v,
                  ),
                  MinimalTextField(
                    label: 'Note',
                    hint: 'Optional',
                    controller: note,
                  ),
                  if (isExpense)
                    MinimalSwitch(
                      value: trackAsset.value,
                      onChanged: (v) => trackAsset.value = v,
                      label: 'Track as a personal asset',
                      showLabel: true,
                    ),
                  if (isExpense && trackAsset.value)
                    MinimalTextField(
                      key: const ValueKey('asset-life'),
                      label: 'Useful life (years)',
                      helper:
                          'Shows on Personal assets from this date, named after '
                          'the note, and depreciates each month.',
                      controller: assetLife,
                      mono: true,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      error: lifeError.value,
                      onChanged: (_) => lifeError.value = null,
                    ),
                ],
              ),
              const MinimalGap(MinimalSpacing.s16),
              AttachmentsField(
                hint: isExpense ? 'Receipt' : 'Payslip',
                existing: [
                  for (final a in stored)
                    if (!removedIds.value.contains(a.id)) a,
                ],
                pending: newFiles.value,
                onAdd: (files) =>
                    newFiles.value = [...newFiles.value, ...files],
                onRemovePending: (f) => newFiles.value = [
                  for (final p in newFiles.value)
                    if (!identical(p, f)) p,
                ],
                onRemoveExisting: (a) =>
                    removedIds.value = {...removedIds.value, a.id},
                onOpen: (a) =>
                    context.read<AttachmentBloc>().add(OpenAttachment(a)),
                reading: reading,
                aiName: aiName,
                onRead: (f, {required ai}) {
                  final cubit = context.read<ReceiptScanCubit>();
                  if (ai) {
                    cubit.scanWithAi(
                      f.bytes,
                      fileName: f.fileName,
                      categories: [
                        for (final c in categories)
                          if (!c.hidden) c.name,
                      ],
                    );
                  } else {
                    cubit.scan(f.bytes, fileName: f.fileName);
                  }
                },
              ),
            ],
          ),
        ),
        footer: MinimalButton(
          isExpense ? 'Save expense' : 'Save income',
          expand: true,
          onPressed: save,
        ),
      ),
    );
  }
}
