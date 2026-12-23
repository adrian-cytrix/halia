import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/money/money.dart';
import '../bloc/account/account_bloc.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import '../router/record_preset.dart';
import '../router/routes.dart';
import '../widgets/lookups.dart';

class TransferScreen extends HookWidget {
  const TransferScreen({super.key, this.preset = const RecordPreset()});

  /// Fields filled in ahead, e.g. from a bank statement line.
  final RecordPreset preset;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AccountBloc>().state;
    final accounts = watchAccounts(context);
    String? given(String id) => id.isEmpty ? null : id;
    final amount = useTextEditingController(text: preset.amount);
    final fromId = useState<String?>(given(preset.accountId));
    final toId = useState<String?>(given(preset.toAccountId));
    final amountError = useState<String?>(null);
    final pickError = useState<String?>(null);
    final note = useTextEditingController(text: preset.note);
    final date = useState(preset.date ?? DateTime.now());

    if (state is AccountLoading) {
      return const MinimalScaffold(
        topBar: MinimalAppBar(title: 'Transfer'),
        body: MinimalLoadingState(),
      );
    }
    if (accounts.length < 2) {
      return MinimalScaffold(
        topBar: const MinimalAppBar(title: 'Transfer'),
        body: MinimalEmptyState(
          icon: LucideIcons.arrowLeftRight,
          title: 'You need two accounts',
          body: 'Transfers move money between your own accounts.',
          actionLabel: 'Add account',
          onAction: () => context.pushNamed(Routes.addAccount.name),
        ),
      );
    }

    final from = accountById(accounts, fromId.value ?? '');
    final to = accountById(accounts, toId.value ?? '');
    // Only accounts in the same currency can receive.
    final targets = [
      for (final a in accounts)
        if (a.id != from?.id && (from == null || a.currency == from.currency))
          a,
    ];
    final currency = from?.currency ?? watchDefaultCurrency(context);

    void submit() {
      pickError.value = from == null || to == null
          ? 'Choose both accounts'
          : null;
      var error = validateAmount(amount.text, currency);
      if (error == null &&
          from != null &&
          Money.parse(amount.text, currency) > from.balance) {
        error = 'Not enough in ${from.name}';
      }
      amountError.value = error;
      if (pickError.value != null || error != null) return;
      context.read<AccountBloc>().add(
        TransferFunds(
          fromAccountId: from!.id,
          toAccountId: to!.id,
          amount: Money.parse(amount.text, currency),
          date: date.value,
          note: note.text.trim(),
        ),
      );
      showMinimalSnackBar(context, 'Moved to ${to.name}');
      context.pop();
    }

    final t = context.minimalTheme;
    return MinimalScaffold(
      topBar: const MinimalAppBar(title: 'Transfer'),
      body: MinimalForm(
        onSubmit: submit,
        child: MinimalFormSection(
          children: [
            MinimalSelect<String>(
              label: 'From',
              value: fromId.value,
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
                fromId.value = v;
                final picked = accountById(accounts, v);
                if (to != null &&
                    (to.id == v || to.currency != picked?.currency)) {
                  toId.value = null;
                }
                pickError.value = null;
              },
            ),
            MinimalSelect<String>(
              key: ValueKey(fromId.value),
              label: 'To',
              value: targets.any((a) => a.id == toId.value) ? toId.value : null,
              prompt: targets.isEmpty
                  ? 'No other ${currency.code} account'
                  : 'Choose an account',
              options: [
                for (final a in targets)
                  MinimalSelectOption(
                    a.id,
                    a.name,
                    subtitle: MoneyFormatter.format(a.balance),
                    icon: iconForAccountType(a.type),
                  ),
              ],
              onChanged: (v) {
                toId.value = v;
                pickError.value = null;
              },
            ),
            if (pickError.value case final e?)
              Padding(
                padding: MinimalInsets.horizontal12,
                child: Text(
                  e,
                  style: t.text.caption.copyWith(color: t.colors.destructive),
                ),
              ),
            MinimalTextField(
              label: 'Amount (${currency.code})',
              controller: amount,
              mono: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              error: amountError.value,
              onChanged: (_) => amountError.value = null,
            ),
            MinimalDatePicker(
              label: 'Date',
              value: date.value,
              mode: MinimalDatePickerMode.date,
              last: DateTime.now(),
              onChanged: (v) => date.value = v,
            ),
            MinimalTextField(label: 'Note', hint: 'Optional', controller: note),
          ],
        ),
      ),
      footer: MinimalButton('Transfer', expand: true, onPressed: submit),
    );
  }
}
