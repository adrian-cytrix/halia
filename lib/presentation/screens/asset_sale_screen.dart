import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/income.dart';
import '../../domain/models/personal_asset.dart';
import '../../domain/money/money.dart';
import '../bloc/attachment/attachment_bloc.dart';
import '../bloc/asset/asset_bloc.dart';
import '../bloc/income/income_bloc.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import '../widgets/lookups.dart';
import '../widgets/private_amounts.dart';

/// The income id used for the money an asset sold for.
String saleIncomeIdFor(String assetId) => 'asset-sale-$assetId';

/// "Gain of ₱1,000.00" / "Loss of ₱500.00" / "No gain or loss".
String gainLabel(BuildContext context, Money gain) => gain.isZero
    ? 'No gain or loss'
    : gain.isNegative
    ? 'Loss of ${context.amount(gain.abs())}'
    : 'Gain of ${context.amount(gain)}';

/// Takes an asset off the books: the day it was sold (or given away or
/// thrown out) and what it sold for. Depreciation stops that day, the
/// proceeds go into an account as income, and the gain or loss against
/// its net book value is shown on the asset.
class AssetSaleScreen extends HookWidget {
  const AssetSaleScreen({super.key, required this.assetId});

  final String assetId;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final state = context.watch<AssetBloc>().state;
    final asset = state is AssetLoaded ? state.byId(assetId) : null;
    final amountCtl = useTextEditingController();
    final noteCtl = useTextEditingController();
    useListenable(amountCtl);
    final accountId = useState<String?>(null);
    final date = useState(DateTime.now());
    final showErrors = useState(false);

    if (asset == null) {
      return MinimalScaffold(
        topBar: const MinimalAppBar(title: 'Sell or dispose'),
        body: state is AssetLoaded
            ? const MinimalEmptyState(
                icon: LucideIcons.laptop,
                title: 'This asset no longer exists',
              )
            : const MinimalLoadingState(),
      );
    }

    final currency = asset.cost.currency;
    final accounts = [
      for (final a in watchAccounts(context))
        if (a.currency == currency) a,
    ];
    final categories = watchIncomeCategories(context);
    final categoryId =
        categories.where((c) => c.name == 'Other Income').firstOrNull?.id ??
        categories.where((c) => c.id == 'inc_c8').firstOrNull?.id ??
        categories.firstOrNull?.id ??
        'inc_c8';

    final day = DateTime(date.value.year, date.value.month, date.value.day);
    final blank = amountCtl.text.trim().isEmpty;
    final proceeds = blank
        ? Money.zero(currency)
        : Money.tryParse(amountCtl.text, currency);
    final amountError = blank
        ? null
        : validateAmount(amountCtl.text, currency, allowZero: true);
    final needsAccount = proceeds != null && proceeds.isPositive;
    final accountError = needsAccount && accountId.value == null
        ? 'Choose where the money went'
        : null;
    final dateError = day.isBefore(asset.acquiredOn)
        ? 'It was bought on ${formatDay(asset.acquiredOn)}'
        : null;
    String? shown(String? e) => showErrors.value ? e : null;

    final net = asset.netOn(day);
    final gain = proceeds == null ? null : proceeds - net;
    // Worked out here: amounts can't be read from a tap handler.
    final gainText = gain == null ? '' : gainLabel(context, gain);

    void submit() {
      showErrors.value = true;
      if (amountError != null || accountError != null || dateError != null) {
        return;
      }
      final note = noteCtl.text.trim();
      final incomeId = needsAccount ? saleIncomeIdFor(asset.id) : '';
      if (needsAccount) {
        context.read<IncomeBloc>().add(
          AddIncome(
            Income(
              id: incomeId,
              amount: proceeds,
              categoryId: categoryId,
              date: date.value,
              note: note.isEmpty ? 'Sold ${asset.name}' : note,
              accountId: accountId.value!,
            ),
          ),
        );
      }
      context.read<AssetBloc>().add(
        SaveAsset(
          asset.copyWith(
            soldOn: () => day,
            saleProceeds: () => proceeds,
            saleIncomeId: incomeId,
          ),
        ),
      );
      showMinimalSnackBar(
        context,
        '${asset.name} taken off · $gainText',
        icon: LucideIcons.check,
      );
      context.pop();
    }

    return MinimalScaffold(
      topBar: MinimalAppBar(title: 'Sell ${asset.name}'),
      body: MinimalForm(
        onSubmit: submit,
        child: MinimalFormSection(
          children: [
            MinimalDatePicker(
              label: 'Sold or disposed on',
              value: date.value,
              mode: MinimalDatePickerMode.date,
              first: asset.acquiredOn,
              last: DateTime.now(),
              onChanged: (v) => date.value = v,
            ),
            if (shown(dateError) case final e?)
              Text(
                e,
                style: t.text.caption.copyWith(color: t.colors.destructive),
              ),
            MinimalTextField(
              label: 'Sold for (${currency.code})',
              hint: '0 if given away or thrown out',
              controller: amountCtl,
              mono: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              error: shown(amountError),
            ),
            if (needsAccount)
              MinimalSelect<String>(
                label: 'Money received into',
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
            MinimalTextField(label: 'Note (optional)', controller: noteCtl),
            MinimalStatRow(
              children: [
                MinimalStat(
                  label: 'Net book value',
                  value: context.amount(net),
                ),
                if (gain != null)
                  MinimalStat(
                    label: gain.isNegative ? 'Loss' : 'Gain',
                    value: context.amount(gain.abs()),
                    tone: gain.isNegative ? MinimalTone.warning : null,
                  ),
              ],
            ),
            Text(
              'Depreciation stops on this date and the asset moves to Sold. '
              'The money received is added to the account as Other Income. '
              'You can undo this from the asset.',
              style: t.text.caption.copyWith(color: t.colors.mutedForeground),
            ),
          ],
        ),
      ),
      footer: MinimalButton(
        'Take off my assets',
        expand: true,
        onPressed: submit,
      ),
    );
  }
}

/// Puts a sold asset back: removes the sale income (refunding the account)
/// and clears the sale, so depreciation runs again.
void undoAssetSale(BuildContext context, PersonalAsset asset) {
  if (asset.saleIncomeId.isNotEmpty) {
    context.read<IncomeBloc>().add(DeleteIncome(asset.saleIncomeId));
    context.read<AttachmentBloc>().add(DeleteAttachmentsOf(asset.saleIncomeId));
  }
  context.read<AssetBloc>().add(
    SaveAsset(
      asset.copyWith(
        soldOn: () => null,
        saleProceeds: () => null,
        saleIncomeId: '',
      ),
    ),
  );
}
