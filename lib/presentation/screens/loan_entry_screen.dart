import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/expense.dart';
import '../../domain/models/loan.dart';
import '../../domain/models/loan_entry.dart';
import '../../domain/money/money.dart';
import '../bloc/expense/expense_bloc.dart';
import '../bloc/loan/loan_bloc.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import '../router/routes.dart';
import '../widgets/lookups.dart';

/// Records a repayment out of, or borrowing into, an account for one loan.
class AddLoanEntryScreen extends StatelessWidget {
  const AddLoanEntryScreen({
    super.key,
    required this.loanId,
    required this.kind,
  });

  final String loanId;
  final LoanEntryKind kind;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<LoanBloc>().state;
    final loan = state is LoanLoaded
        ? state.loans.where((l) => l.id == loanId).firstOrNull
        : null;
    if (loan == null) return _missing(state);
    return _LoanEntryForm(loan: loan, kind: kind);
  }
}

class EditLoanEntryScreen extends StatelessWidget {
  const EditLoanEntryScreen({super.key, required this.entryId});

  final String entryId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<LoanBloc>().state;
    final entry = state is LoanLoaded
        ? state.entries.where((e) => e.id == entryId).firstOrNull
        : null;
    final loan = state is LoanLoaded && entry != null
        ? state.loans.where((l) => l.id == entry.loanId).firstOrNull
        : null;
    if (entry == null || loan == null) return _missing(state);
    return _LoanEntryForm(
      key: ValueKey(entry.id),
      loan: loan,
      kind: entry.kind,
      initial: entry,
    );
  }
}

Widget _missing(LoanState state) => MinimalScaffold(
  topBar: const MinimalAppBar(title: 'Loan'),
  body: state is LoanLoaded
      ? const MinimalEmptyState(
          icon: LucideIcons.handCoins,
          title: 'This no longer exists',
        )
      : const MinimalLoadingState(),
);

class _LoanEntryForm extends HookWidget {
  const _LoanEntryForm({
    super.key,
    required this.loan,
    required this.kind,
    this.initial,
  });

  final Loan loan;
  final LoanEntryKind kind;
  final LoanEntry? initial;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final repay = kind == LoanEntryKind.repay;
    final currency = loan.currency;
    final accounts = [
      for (final a in watchAccounts(context))
        if (a.currency == currency) a,
    ];
    final expenseCats = watchExpenseCategories(context);
    String fixed(Money? m) =>
        m == null ? '' : m.amount.toStringAsFixed(m.currency.scale);

    final amount = useTextEditingController(
      text: fixed(
        initial?.amount ??
            (repay && initial == null ? loan.monthlyPayment : null),
      ),
    );
    final interest = useTextEditingController();
    final note = useTextEditingController(text: initial?.note ?? '');
    final accountId = useState<String?>(initial?.accountId);
    final date = useState(initial?.date ?? DateTime.now());
    final amountError = useState<String?>(null);
    final interestError = useState<String?>(null);
    final accountError = useState<String?>(null);

    void save() {
      amountError.value = validateAmount(amount.text, currency);
      interestError.value = interest.text.trim().isEmpty
          ? null
          : validateAmount(interest.text, currency);
      accountError.value = accountById(accounts, accountId.value ?? '') == null
          ? 'Choose an account'
          : null;
      if (amountError.value != null ||
          interestError.value != null ||
          accountError.value != null) {
        return;
      }
      final entry = LoanEntry(
        id: initial?.id ?? const Uuid().v4(),
        loanId: loan.id,
        kind: kind,
        accountId: accountId.value!,
        amount: Money.parse(amount.text, currency),
        date: date.value,
        note: note.text.trim(),
      );
      final bloc = context.read<LoanBloc>();
      bloc.add(initial == null ? AddLoanEntry(entry) : UpdateLoanEntry(entry));
      // Interest and fees are a real cost, so they are an expense.
      if (repay && interest.text.trim().isNotEmpty) {
        context.read<ExpenseBloc>().add(
          AddExpense(
            Expense(
              id: const Uuid().v4(),
              amount: Money.parse(interest.text, currency),
              categoryId:
                  (loanCategory(expenseCats) ??
                          expenseCats.firstWhere(
                            (c) => c.id == 'c4',
                            orElse: () => expenseCats.last,
                          ))
                      .id,
              date: date.value,
              note: 'Interest and fees - ${loan.name}',
              budgetId: '',
              accountId: accountId.value!,
            ),
          ),
        );
      }
      context.pop();
    }

    final title = repay ? 'Pay ${loan.name}' : 'Borrow from ${loan.name}';
    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: initial == null
            ? title
            : 'Edit ${repay ? 'payment' : 'borrowing'}',
        subtitle: '${MoneyFormatter.format(loan.remaining)} left',
        actions: [
          if (initial != null)
            MinimalIconButton(
              LucideIcons.trash2,
              label: 'Delete',
              onPressed: () async {
                final sure =
                    await showMinimalDialog<bool>(
                      context,
                      builder: (_) => MinimalDialog(
                        title: repay
                            ? 'Delete this payment?'
                            : 'Delete this borrowing?',
                        message: 'The account balance is adjusted back.',
                        confirmLabel: 'Delete',
                        cancelLabel: 'Keep',
                        destructive: true,
                      ),
                    ) ??
                    false;
                if (sure && context.mounted) {
                  context.read<LoanBloc>().add(DeleteLoanEntry(initial!.id));
                  context.pop();
                }
              },
            ),
        ],
      ),
      body: accounts.isEmpty
          ? MinimalEmptyState(
              icon: LucideIcons.wallet,
              title: 'Add a ${currency.code} account first',
              actionLabel: 'Add account',
              onAction: () => context.pushNamed(Routes.addAccount.name),
            )
          : MinimalForm(
              onSubmit: save,
              child: MinimalFormSection(
                children: [
                  MinimalTextField(
                    label: repay
                        ? 'Paid off the loan (${currency.code})'
                        : 'Amount borrowed (${currency.code})',
                    controller: amount,
                    mono: true,
                    autofocus: initial == null,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    error: amountError.value,
                    onChanged: (_) => amountError.value = null,
                  ),
                  MinimalSelect<String>(
                    label: repay ? 'Paid from' : 'Received into',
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
                  if (repay && initial == null)
                    MinimalTextField(
                      label: 'Interest or fees on top (optional)',
                      helper:
                          'Recorded as an expense from the same account. '
                          'It does not reduce what you owe.',
                      controller: interest,
                      mono: true,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      error: interestError.value,
                      onChanged: (_) => interestError.value = null,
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
                ],
              ),
            ),
      footer: accounts.isEmpty
          ? null
          : MinimalButton(
              repay ? 'Save payment' : 'Save borrowing',
              expand: true,
              onPressed: save,
            ),
    );
  }
}
