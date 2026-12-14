import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/money/money.dart';
import '../format/money_formatter.dart';

typedef BudgetDraft = ({
  String name,
  Money target,
  DateTime start,
  DateTime end,
});

/// Add/edit form for a budget. The currency is chosen once, on creation.
class BudgetForm extends HookWidget {
  const BudgetForm({
    super.key,
    required this.title,
    required this.defaultCurrency,
    required this.onSave,
    this.initial,
  });

  final String title;
  final Currency defaultCurrency;
  final BudgetDraft? initial;
  final void Function(BudgetDraft draft) onSave;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final name = useTextEditingController(text: initial?.name ?? '');
    final target = useTextEditingController(
      text: initial == null
          ? ''
          : initial!.target.amount.toStringAsFixed(
              initial!.target.currency.scale,
            ),
    );
    final currencyCode = useState(
      initial?.target.currency.code ?? defaultCurrency.code,
    );
    final start = useState(initial?.start ?? DateTime(now.year, now.month));
    final end = useState(initial?.end ?? DateTime(now.year, now.month + 1, 0));
    final nameError = useState<String?>(null);
    final targetError = useState<String?>(null);
    final dateError = useState<String?>(null);
    final currency = Currency.of(currencyCode.value);

    void save() {
      nameError.value = name.text.trim().isEmpty ? 'Enter a name' : null;
      targetError.value = validateAmount(target.text, currency);
      dateError.value = end.value.isBefore(start.value)
          ? 'The end date is before the start date'
          : null;
      if (nameError.value != null ||
          targetError.value != null ||
          dateError.value != null) {
        return;
      }
      onSave((
        name: name.text.trim(),
        target: Money.parse(target.text, currency),
        start: start.value,
        end: end.value,
      ));
      context.pop();
    }

    final t = context.minimalTheme;
    return MinimalScaffold(
      topBar: MinimalAppBar(title: title),
      body: MinimalForm(
        onSubmit: save,
        child: MinimalFormSection(
          children: [
            MinimalTextField(
              label: 'Name',
              hint: 'e.g. Groceries',
              controller: name,
              autofocus: initial == null,
              error: nameError.value,
              onChanged: (_) => nameError.value = null,
            ),
            MinimalTextField(
              label: 'Limit (${currency.code})',
              controller: target,
              mono: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              error: targetError.value,
              onChanged: (_) => targetError.value = null,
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
            MinimalDatePicker(
              label: 'Starts',
              value: start.value,
              mode: MinimalDatePickerMode.date,
              onChanged: (v) {
                start.value = v;
                dateError.value = null;
              },
            ),
            MinimalDatePicker(
              label: 'Ends',
              value: end.value,
              mode: MinimalDatePickerMode.date,
              onChanged: (v) {
                end.value = v;
                dateError.value = null;
              },
            ),
            if (dateError.value case final e?)
              Padding(
                padding: MinimalInsets.horizontal12,
                child: Text(
                  e,
                  style: t.text.caption.copyWith(color: t.colors.destructive),
                ),
              ),
          ],
        ),
      ),
      footer: MinimalButton('Save budget', expand: true, onPressed: save),
    );
  }
}
