import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/money/money.dart';
import '../format/money_formatter.dart';
import '../format/due_dates.dart';
import '../icons.dart';
import 'lookups.dart';

typedef LoanDraft = ({
  String name,
  Money opening,
  DateTime openingDate,
  Money? monthlyPayment,
  int? dueDay,

  /// First payment, when it isn't the next [dueDay].
  DateTime? firstDueDate,
  String note,

  /// New loans only: the account the borrowed money went into ('' = none).
  String accountId,
});

/// Add/edit form for a loan. The currency is chosen once, on creation.
class LoanForm extends HookWidget {
  const LoanForm({
    super.key,
    required this.title,
    required this.defaultCurrency,
    required this.onSave,
    this.initial,
    this.onLinkRecords,
  });

  final String title;
  final Currency defaultCurrency;
  final LoanDraft? initial;
  final void Function(LoanDraft draft) onSave;

  /// Editing only: opens the picker for past payments and borrowing.
  final VoidCallback? onLinkRecords;

  @override
  Widget build(BuildContext context) {
    String fixed(Money? m) =>
        m == null ? '' : m.amount.toStringAsFixed(m.currency.scale);
    final name = useTextEditingController(text: initial?.name ?? '');
    final opening = useTextEditingController(text: fixed(initial?.opening));
    final monthly = useTextEditingController(
      text: fixed(initial?.monthlyPayment),
    );
    final dueDay = useState(initial?.dueDay ?? 0);
    final firstDue = useState<DateTime?>(initial?.firstDueDate);
    final note = useTextEditingController(text: initial?.note ?? '');
    final currencyCode = useState(
      initial?.opening.currency.code ?? defaultCurrency.code,
    );
    final openingDate = useState(initial?.openingDate ?? DateTime.now());
    final accountId = useState('');
    final accounts = watchAccounts(context);
    final nameError = useState<String?>(null);
    final openingError = useState<String?>(null);
    final monthlyError = useState<String?>(null);
    final currency = Currency.of(currencyCode.value);

    void save() {
      nameError.value = name.text.trim().isEmpty ? 'Enter a name' : null;
      // Required, so a blank field isn't saved as a paid-off loan. Zero is
      // allowed for a loan whose borrowing is linked as incomes instead.
      openingError.value = opening.text.trim().isEmpty
          ? 'Enter how much you owe (0 if you will link the borrowing)'
          : validateAmount(opening.text, currency, allowZero: true);
      monthlyError.value = monthly.text.trim().isEmpty
          ? null
          : validateAmount(monthly.text, currency);
      if (nameError.value != null ||
          openingError.value != null ||
          monthlyError.value != null) {
        return;
      }
      onSave((
        name: name.text.trim(),
        opening: Money.parse(opening.text, currency),
        openingDate: openingDate.value,
        monthlyPayment: monthly.text.trim().isEmpty
            ? null
            : Money.parse(monthly.text, currency),
        dueDay: dueDay.value == 0 ? null : dueDay.value,
        firstDueDate: dueDay.value == 0 ? null : firstDue.value,
        note: note.text.trim(),
        accountId: accountId.value,
      ));
      context.pop();
    }

    return MinimalScaffold(
      topBar: MinimalAppBar(title: title),
      body: MinimalForm(
        onSubmit: save,
        child: MinimalFormSection(
          children: [
            MinimalTextField(
              label: 'Who or what',
              hint: 'e.g. Loan from Gemma',
              controller: name,
              autofocus: initial == null,
              error: nameError.value,
              onChanged: (_) => nameError.value = null,
            ),
            MinimalTextField(
              label: 'Amount owed (${currency.code})',
              hint: 'e.g. 10000',
              helper:
                  'The full amount you still owe on the date below, not the '
                  'monthly payment. Covers months before the app has records.',
              controller: opening,
              mono: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              error: openingError.value,
              onChanged: (_) => openingError.value = null,
            ),
            if (initial == null)
              MinimalSelect<String>(
                label: 'Money received into (optional)',
                value: accountId.value,
                options: [
                  const MinimalSelectOption(
                    '',
                    'Not now',
                    subtitle: 'An older loan, or cash already counted',
                  ),
                  for (final a in accounts)
                    if (a.currency == currency)
                      MinimalSelectOption(
                        a.id,
                        a.name,
                        subtitle: 'Adds the amount to this account',
                        icon: iconForAccountType(a.type),
                      ),
                ],
                onChanged: (v) => accountId.value = v,
              ),
            MinimalDatePicker(
              label: accountId.value.isEmpty ? 'Owed as of' : 'Received on',
              value: openingDate.value,
              mode: MinimalDatePickerMode.date,
              last: DateTime.now(),
              onChanged: (v) => openingDate.value = v,
            ),
            if (initial == null)
              MinimalSelect<String>(
                label: 'Currency',
                value: currencyCode.value,
                options: [
                  const MinimalSelectOption('PHP', 'PHP'),
                  for (final c in Currency.values.keys)
                    if (c != 'PHP') MinimalSelectOption(c, c),
                ],
                onChanged: (v) => currencyCode.value = v,
              ),
            MinimalTextField(
              label: 'Monthly payment (optional)',
              controller: monthly,
              mono: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              error: monthlyError.value,
              onChanged: (_) => monthlyError.value = null,
            ),
            MinimalSelect<int>(
              label: 'Payment due every month on (optional)',
              value: dueDay.value,
              options: [
                const MinimalSelectOption(0, 'No due date'),
                for (var d = 1; d <= 31; d++)
                  MinimalSelectOption(
                    d,
                    'The ${ordinal(d)}',
                    subtitle:
                        'Next: ${formatDay(nextDueDate(d, DateTime.now()))}',
                  ),
              ],
              onChanged: (v) {
                dueDay.value = v;
                // A first payment on another day no longer fits.
                if (firstDue.value case final f? when f.day != v) {
                  firstDue.value = null;
                }
              },
            ),
            if (dueDay.value != 0)
              MinimalDatePicker(
                label: 'First payment on (optional)',
                value:
                    firstDue.value ??
                    nextDueDate(dueDay.value, openingDate.value),
                mode: MinimalDatePickerMode.date,
                first: DateTime.now().subtract(const Duration(days: 365)),
                last: DateTime.now().add(const Duration(days: 365 * 5)),
                onChanged: (v) {
                  firstDue.value = v;
                  dueDay.value = v.day;
                },
              ),
            MinimalTextField(label: 'Note', hint: 'Optional', controller: note),
            if (onLinkRecords != null)
              MinimalButton(
                'Link past payments and borrowing',
                icon: LucideIcons.link,
                variant: MinimalButtonVariant.secondary,
                expand: true,
                onPressed: onLinkRecords,
              ),
          ],
        ),
      ),
      footer: MinimalButton('Save loan', expand: true, onPressed: save),
    );
  }
}
