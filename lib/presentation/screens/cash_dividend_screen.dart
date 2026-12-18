import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/income.dart';
import '../../domain/money/money.dart';
import '../bloc/income/income_bloc.dart';
import '../bloc/stocks/stocks_bloc.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import '../widgets/lookups.dart';
import '../widgets/side_sheet.dart';

/// Records a cash dividend: money received into an account, counted as
/// investment income and tagged with the stock. Shares and average cost
/// don't change.
class CashDividendScreen extends HookWidget {
  const CashDividendScreen({super.key, this.initialSymbol});

  final String? initialSymbol;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final held = context.watch<StocksBloc>().state.portfolioHoldings.keys;
    final symbolCtl = useTextEditingController(
      text: initialSymbol ?? (held.length == 1 ? held.first : ''),
    );
    final amountCtl = useTextEditingController();
    final noteCtl = useTextEditingController();
    useListenable(symbolCtl);
    useListenable(amountCtl);
    final accountId = useState<String?>(null);
    final date = useState(DateTime.now());
    final showErrors = useState(false);

    final accounts = [
      for (final a in watchAccounts(context))
        if (a.currency == Currency.php) a,
    ];
    final categories = watchIncomeCategories(context);
    // "Investment" when it exists, so dividends sit with investment income.
    final categoryId =
        categories.where((c) => c.name == 'Investment').firstOrNull?.id ??
        categories.where((c) => c.id == 'inc_c5').firstOrNull?.id ??
        categories.firstOrNull?.id ??
        'inc_c5';

    final symbol = symbolCtl.text.trim().toUpperCase();
    final amount = Money.tryParse(amountCtl.text, Currency.php);
    final symbolError = symbol.isEmpty ? 'Enter the stock, e.g. COL' : null;
    final amountError = validateAmount(amountCtl.text, Currency.php);
    final accountError = accountId.value == null ? 'Choose an account' : null;
    String? shown(String? e) => showErrors.value ? e : null;

    void submit() {
      showErrors.value = true;
      if (symbolError != null || amountError != null || accountError != null) {
        return;
      }
      final note = noteCtl.text.trim();
      context.read<IncomeBloc>().add(
        AddIncome(
          Income(
            id: const Uuid().v4(),
            amount: amount!,
            categoryId: categoryId,
            date: date.value,
            note: note.isEmpty ? 'Cash dividend · $symbol' : note,
            accountId: accountId.value!,
            stockSymbol: symbol,
          ),
        ),
      );
      showMinimalSnackBar(
        context,
        'Recorded a ${MoneyFormatter.format(amount)} $symbol dividend',
        icon: LucideIcons.check,
      );
      context.pop();
    }

    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: 'Cash dividend',
        leading: sideSheetLeading(context),
      ),
      body: MinimalForm(
        onSubmit: submit,
        child: MinimalFormSection(
          children: [
            MinimalTextField(
              label: 'Stock',
              hint: 'e.g. COL',
              controller: symbolCtl,
              error: shown(symbolError),
            ),
            if (held.isNotEmpty)
              Wrap(
                spacing: MinimalSpacing.s8,
                runSpacing: MinimalSpacing.s8,
                children: [
                  for (final s in held)
                    MinimalButton(
                      s,
                      size: MinimalButtonSize.small,
                      variant: s == symbol
                          ? MinimalButtonVariant.primary
                          : MinimalButtonVariant.secondary,
                      onPressed: () => symbolCtl.text = s,
                    ),
                ],
              ),
            MinimalTextField(
              label: 'Amount received (PHP, after tax)',
              controller: amountCtl,
              mono: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              error: shown(amountError),
            ),
            MinimalSelect<String>(
              label: 'Received into',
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
              onChanged: (v) => accountId.value = v,
            ),
            if (shown(accountError) case final e?)
              Text(
                e,
                style: t.text.caption.copyWith(color: t.colors.destructive),
              ),
            MinimalDatePicker(
              label: 'Date',
              value: date.value,
              mode: MinimalDatePickerMode.date,
              last: DateTime.now(),
              onChanged: (v) => date.value = v,
            ),
            MinimalTextField(label: 'Note (optional)', controller: noteCtl),
            Text(
              'Counted as investment income. Your shares and average cost '
              "don't change.",
              style: t.text.caption.copyWith(color: t.colors.mutedForeground),
            ),
          ],
        ),
      ),
      footer: MinimalButton('Record dividend', expand: true, onPressed: submit),
    );
  }
}
