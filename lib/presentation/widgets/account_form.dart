import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../data/core/categories_data.dart';
import '../../domain/models/account.dart';
import '../../domain/money/money.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import '../theme/halia_theme.dart';
import 'color_swatches.dart';

typedef AccountDraft = ({
  String name,
  AccountType type,
  Money balance,
  String iconKey,
  int colorHex,
});

/// Add/edit form for an account. The currency is fixed per account.
class AccountForm extends HookWidget {
  const AccountForm({
    super.key,
    required this.title,
    required this.currency,
    required this.onSave,
    this.initial,
    this.onDelete,
  });

  final String title;
  final Currency currency;
  final AccountDraft? initial;
  final void Function(AccountDraft draft) onSave;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final name = useTextEditingController(text: initial?.name ?? '');
    final balance = useTextEditingController(
      text: initial?.balance.amount.toStringAsFixed(currency.scale) ?? '',
    );
    final type = useState(initial?.type ?? AccountType.bank);
    final iconKey = useState(
      initial?.iconKey ?? CategoriesData.availableIcons.first['key']!,
    );
    final color = useState(initial?.colorHex ?? HaliaTheme.userColors.first);
    final nameError = useState<String?>(null);
    final balanceError = useState<String?>(null);

    void save() {
      nameError.value = name.text.trim().isEmpty ? 'Enter a name' : null;
      final text = balance.text.trim().isEmpty ? '0' : balance.text;
      balanceError.value = validateAmount(
        text,
        currency,
        allowZero: true,
        allowNegative: true,
      );
      if (nameError.value != null || balanceError.value != null) return;
      onSave((
        name: name.text.trim(),
        type: type.value,
        balance: Money.parse(text, currency),
        iconKey: iconKey.value,
        colorHex: color.value,
      ));
      context.pop();
    }

    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: title,
        actions: [
          if (onDelete != null)
            MinimalIconButton(
              LucideIcons.trash2,
              label: 'Delete account',
              onPressed: () async {
                final sure =
                    await showMinimalDialog<bool>(
                      context,
                      builder: (_) => const MinimalDialog(
                        title: 'Delete this account?',
                        message:
                            'Its expenses and incomes stay in History, '
                            'but no longer move a balance.',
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
        child: MinimalFormSection(
          children: [
            MinimalTextField(
              label: 'Name',
              hint: 'e.g. BDO Savings',
              controller: name,
              autofocus: initial == null,
              error: nameError.value,
              onChanged: (_) => nameError.value = null,
            ),
            MinimalSelect<AccountType>(
              label: 'Type',
              value: type.value,
              options: [
                for (final t in AccountType.values)
                  MinimalSelectOption(
                    t,
                    accountTypeLabel(t),
                    icon: iconForAccountType(t),
                  ),
              ],
              onChanged: (v) => type.value = v,
            ),
            MinimalTextField(
              label: initial == null
                  ? 'Starting balance (${currency.code})'
                  : 'Balance (${currency.code})',
              controller: balance,
              mono: true,
              hint: '0.00',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              error: balanceError.value,
              onChanged: (_) => balanceError.value = null,
            ),
            MinimalSelect<String>(
              label: 'Icon',
              value: iconKey.value,
              options: [
                for (final e in CategoriesData.availableIcons)
                  MinimalSelectOption(
                    e['key']!,
                    e['label']!,
                    icon: iconForKey(e['key']!),
                  ),
              ],
              onChanged: (v) => iconKey.value = v,
            ),
            ColorSwatchesField(
              value: color.value,
              onChanged: (c) => color.value = c,
            ),
          ],
        ),
      ),
      footer: MinimalButton('Save account', expand: true, onPressed: save),
    );
  }
}

/// [ColorSwatches] labelled "Colour".
class ColorSwatchesField extends StatelessWidget {
  const ColorSwatchesField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) =>
      ColorSwatches(label: 'Colour', value: value, onChanged: onChanged);
}
