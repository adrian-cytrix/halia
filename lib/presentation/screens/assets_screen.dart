import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/expense.dart';
import '../../domain/models/personal_asset.dart';
import '../../domain/money/money.dart';
import '../bloc/asset/asset_bloc.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import '../router/routes.dart';
import '../widgets/lookups.dart';
import '../widgets/private_amounts.dart';
import 'asset_sale_screen.dart';

/// "3 years", "2 years 6 months", "18 months".
String formatLife(int months) {
  if (months < 12) {
    return months == 1 ? '1 month' : '$months months';
  }
  final y = months ~/ 12, m = months % 12;
  final years = y == 1 ? '1 year' : '$y years';
  if (m == 0) return years;
  return '$years ${m == 1 ? '1 month' : '$m months'}';
}

/// Useful life typed in years ("3", "2.5") as whole months; null if invalid.
int? parseLifeYears(String input) {
  final y = Decimal.tryParse(input.trim());
  if (y == null || y <= Decimal.zero) return null;
  final months = (y * Decimal.fromInt(12)).round().toBigInt().toInt();
  return months < 1 ? null : months;
}

/// Years as typed back into a field: 36 → "3", 30 → "2.5".
String lifeYearsText(int months) {
  final y = (Decimal.fromInt(months) / Decimal.fromInt(12)).toDecimal(
    scaleOnInfinitePrecision: 2,
  );
  return y.toString();
}

/// Keeps the asset bought with [expense] in step with it: saved when the
/// expense is tracked ([lifeMonths] > 0), removed when it no longer is.
/// The asset keeps any name the user gave it; a new one is named after the
/// expense's note, or its category.
void syncExpenseAsset(
  BuildContext context,
  Expense expense, {
  required int lifeMonths,
  required String categoryName,
}) {
  final bloc = context.read<AssetBloc>();
  final id = assetIdForExpense(expense.id);
  final s = bloc.state;
  final existing = s is AssetLoaded ? s.byId(id) : null;
  if (lifeMonths <= 0) {
    if (existing != null) bloc.add(DeleteAsset(id));
    return;
  }
  bloc.add(
    SaveAsset(
      PersonalAsset(
        id: id,
        name:
            existing?.name ??
            (expense.note.isNotEmpty ? expense.note : categoryName),
        cost: expense.amount,
        acquiredOn: expense.date,
        usefulLifeMonths: lifeMonths,
        expenseId: expense.id,
        note: existing?.note ?? '',
        soldOn: existing?.soldOn,
        saleProceeds: existing?.saleProceeds,
        saleIncomeId: existing?.saleIncomeId ?? '',
      ),
    ),
  );
}

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

const _columns = [
  MinimalColumn('Cost', numeric: true),
  MinimalColumn('Accum. depr.', numeric: true),
  MinimalColumn('Net', numeric: true),
];

class AssetsScreen extends StatelessWidget {
  const AssetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AssetBloc>().state;
    void add() => context.pushNamed(Routes.addAsset.name);
    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: 'Personal assets',
        actions: [
          const HideAmountsButton(),
          MinimalIconButton(
            LucideIcons.plus,
            label: 'New asset',
            onPressed: add,
          ),
        ],
      ),
      body: switch (state) {
        AssetLoading() => const MinimalLoadingState(),
        AssetError(:final failure) => MinimalErrorState(
          title: "Couldn't load assets",
          message: failure.userMessage,
          onRetry: () => context.read<AssetBloc>().add(const LoadAssets()),
        ),
        AssetLoaded(:final assets) when assets.isEmpty => MinimalEmptyState(
          icon: LucideIcons.laptop,
          title: 'No assets yet',
          body:
              'Add things you own, like a laptop or a fridge, to see what '
              'they are worth after depreciation. When you buy one, turn on '
              '"Track as a personal asset" on the expense.',
          actionLabel: 'New asset',
          onAction: add,
        ),
        AssetLoaded(:final assets) => _AssetList(assets),
      },
    );
  }
}

class _AssetList extends StatelessWidget {
  const _AssetList(this.assets);

  final List<PersonalAsset> assets;

  @override
  Widget build(BuildContext context) {
    final today = _today();
    final owned = [
      for (final a in assets)
        if (!a.soldBy(today)) a,
    ];
    final sold = [
      for (final a in assets)
        if (a.soldBy(today)) a,
    ];
    // Totals per currency, so mixed currencies are never added together.
    final totals = <String, (Money, Money, Money)>{};
    for (final a in owned) {
      final acc = a.accumulatedOn(today);
      totals.update(
        a.cost.currency.code,
        (t) => (t.$1 + a.cost, t.$2 + acc, t.$3 + (a.cost - acc)),
        ifAbsent: () => (a.cost, acc, a.cost - acc),
      );
    }
    void open(PersonalAsset a) =>
        context.pushNamed(Routes.asset.name, pathParameters: {'assetId': a.id});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in totals.values)
          MinimalStatRow(
            children: [
              MinimalStat(label: 'Cost', value: context.amount(t.$1)),
              MinimalStat(label: 'Depreciation', value: context.amount(t.$2)),
              MinimalStat(label: 'Net value', value: context.amount(t.$3)),
            ],
          ),
        if (owned.isNotEmpty) ...[
          MinimalSectionHeader(
            'As of ${formatDay(today)}',
            count: '${owned.length}',
          ),
          MinimalTable(
            columns: const [MinimalColumn('Asset'), ..._columns],
            rows: [
              for (final a in owned)
                MinimalTableRow(
                  [
                    MinimalCell(a.name, strong: true),
                    MinimalCell(context.amount(a.cost)),
                    MinimalCell(context.amount(a.accumulatedOn(today))),
                    MinimalCell(context.amount(a.netOn(today))),
                  ],
                  faded: a.fullyDepreciatedOn(today),
                  onPressed: () => open(a),
                ),
            ],
          ),
        ],
        if (sold.isNotEmpty) ...[
          MinimalSectionHeader('Sold or disposed', count: '${sold.length}'),
          MinimalTable(
            columns: const [
              MinimalColumn('Asset'),
              MinimalColumn('Book value', numeric: true),
              MinimalColumn('Sold for', numeric: true),
              MinimalColumn('Gain/loss', numeric: true),
            ],
            rows: [
              for (final a in sold)
                MinimalTableRow(
                  [
                    MinimalCell(a.name, strong: true),
                    MinimalCell(context.amount(a.netAtSale!)),
                    MinimalCell(
                      context.amount(
                        a.saleProceeds ?? Money.zero(a.cost.currency),
                      ),
                    ),
                    MinimalCell(
                      a.gainOnSale!.isNegative
                          ? '-${context.amount(a.gainOnSale!.abs())}'
                          : context.amount(a.gainOnSale!),
                      tone: a.gainOnSale!.isNegative
                          ? MinimalTone.warning
                          : null,
                    ),
                  ],
                  faded: true,
                  onPressed: () => open(a),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

Widget _missing(AssetState state) => MinimalScaffold(
  topBar: const MinimalAppBar(title: 'Asset'),
  body: state is AssetLoaded
      ? const MinimalEmptyState(
          icon: LucideIcons.laptop,
          title: 'This asset no longer exists',
        )
      : const MinimalLoadingState(),
);

class AssetDetailsScreen extends StatelessWidget {
  const AssetDetailsScreen({super.key, required this.assetId});

  final String assetId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AssetBloc>().state;
    final asset = state is AssetLoaded ? state.byId(assetId) : null;
    if (asset == null) return _missing(state);
    final today = _today();
    final rows = asset.scheduleUntil(today).reversed.toList();
    final linked = asset.expenseId.isNotEmpty;
    final sold = asset.isSold;
    final gain = asset.gainOnSale;

    Future<void> undoSale() async {
      final sure =
          await showMinimalDialog<bool>(
            context,
            builder: (_) => MinimalDialog(
              title: 'Undo the sale?',
              message: asset.saleIncomeId.isEmpty
                  ? '${asset.name} goes back to your assets and keeps '
                        'depreciating.'
                  : '${asset.name} goes back to your assets and keeps '
                        'depreciating. The money from the sale is taken back '
                        'out of the account.',
              confirmLabel: 'Undo sale',
              cancelLabel: 'Keep',
            ),
          ) ??
          false;
      if (sure && context.mounted) undoAssetSale(context, asset);
    }

    return MinimalScaffold(
      footer: sold
          ? null
          : MinimalButton(
              'Sell or dispose',
              icon: LucideIcons.handCoins,
              variant: MinimalButtonVariant.secondary,
              expand: true,
              onPressed: () => context.pushNamed(
                Routes.sellAsset.name,
                pathParameters: {'assetId': asset.id},
              ),
            ),
      topBar: MinimalAppBar(
        title: asset.name,
        subtitle:
            'Bought ${formatDay(asset.acquiredOn)} · '
            '${formatLife(asset.usefulLifeMonths)}',
        actions: [
          const HideAmountsButton(),
          MinimalIconButton(
            LucideIcons.pencil,
            label: 'Edit asset',
            onPressed: () => context.pushNamed(
              Routes.editAsset.name,
              pathParameters: {'assetId': asset.id},
            ),
          ),
          MinimalIconButton(
            LucideIcons.trash2,
            label: 'Delete asset',
            onPressed: () async {
              final sure =
                  await showMinimalDialog<bool>(
                    context,
                    builder: (_) => MinimalDialog(
                      title: 'Delete this asset?',
                      message: linked
                          ? 'It stops being tracked here. The expense that '
                                'paid for it stays, and no balance changes.'
                          : 'No account balance changes.',
                      confirmLabel: 'Delete',
                      cancelLabel: 'Keep',
                      destructive: true,
                    ),
                  ) ??
                  false;
              if (sure && context.mounted) {
                context.read<AssetBloc>().add(DeleteAsset(asset.id));
                context.pop();
              }
            },
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MinimalStatRow(
            children: [
              MinimalStat(label: 'Cost', value: context.amount(asset.cost)),
              MinimalStat(
                label: 'Depreciation',
                value: context.amount(asset.accumulatedOn(today)),
              ),
              MinimalStat(
                label: sold ? 'Book value at sale' : 'Net value',
                value: context.amount(asset.netOn(today)),
              ),
            ],
          ),
          if (sold)
            MinimalListSection(
              children: [
                MinimalListTile(
                  title:
                      'Sold ${formatDay(asset.soldOn!)} for '
                      '${context.amount(asset.saleProceeds ?? Money.zero(asset.cost.currency))}',
                  subtitle: '${gainLabel(context, gain!)} · tap to undo',
                  icon: LucideIcons.handCoins,
                  onTap: undoSale,
                ),
              ],
            )
          else
            Padding(
              padding: MinimalInsets.horizontal16Vertical12,
              child: MinimalMeter(
                label: asset.fullyDepreciatedOn(today)
                    ? 'Fully depreciated'
                    : 'Fully depreciated on ${formatDay(asset.endsOn)}',
                value: asset.usefulLifeMonths == 0
                    ? 1
                    : asset.monthsUsed(today) / asset.usefulLifeMonths,
                valueLabel:
                    '${asset.monthsUsed(today)} of '
                    '${asset.usefulLifeMonths} months',
              ),
            ),
          if (linked)
            MinimalListSection(
              children: [
                MinimalListTile(
                  title: 'Bought with an expense',
                  subtitle: 'Cost and date follow that expense',
                  icon: LucideIcons.receipt,
                  onTap: () => context.pushNamed(
                    Routes.editExpense.name,
                    pathParameters: {'expenseId': asset.expenseId},
                  ),
                ),
              ],
            ),
          if (asset.note.isNotEmpty)
            Padding(
              padding: MinimalInsets.horizontal16,
              child: Text(asset.note, style: context.minimalTheme.text.caption),
            ),
          MinimalSectionHeader('Depreciation history', count: '${rows.length}'),
          MinimalTable(
            columns: const [
              MinimalColumn('Month'),
              MinimalColumn('Accum. depr.', numeric: true),
              MinimalColumn('Net', numeric: true),
            ],
            emptyLabel:
                'The first month of depreciation is recorded on '
                '${formatDay(asset.scheduleUntil(asset.endsOn).firstOrNull?.date ?? asset.endsOn)}.',
            rows: [
              for (final r in rows)
                MinimalTableRow([
                  MinimalCell(formatDay(r.date)),
                  MinimalCell(context.amount(r.accumulated)),
                  MinimalCell(context.amount(r.net)),
                ]),
              MinimalTableRow([
                MinimalCell('${formatDay(asset.acquiredOn)} (bought)'),
                MinimalCell(context.amount(Money.zero(asset.cost.currency))),
                MinimalCell(context.amount(asset.cost)),
              ], faded: true),
            ],
          ),
          if (rows.isNotEmpty)
            Padding(
              padding: MinimalInsets.horizontal16Vertical12,
              child: Text(
                'Straight line: ${context.amount(rows.last.depreciation)} '
                'a month, recorded on the ${ordinalDay(asset.acquiredOn.day)} '
                'of each month.',
                style: context.minimalTheme.text.caption,
              ),
            ),
        ],
      ),
    );
  }
}

String ordinalDay(int d) {
  if (d >= 11 && d <= 13) return '${d}th';
  return switch (d % 10) {
    1 => '${d}st',
    2 => '${d}nd',
    3 => '${d}rd',
    _ => '${d}th',
  };
}

/// Add or edit an asset. A new asset here is something already owned: it
/// moves no cash. An asset bought with an expense takes its cost and date
/// from that expense.
class AssetFormScreen extends HookWidget {
  const AssetFormScreen({super.key, this.assetId});

  /// Null for a new asset.
  final String? assetId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AssetBloc>().state;
    final existing = assetId == null
        ? null
        : (state is AssetLoaded ? state.byId(assetId!) : null);
    final defaultCurrency = watchDefaultCurrency(context);
    final currency = existing?.cost.currency ?? defaultCurrency;
    final linked = existing != null && existing.expenseId.isNotEmpty;

    final name = useTextEditingController(text: existing?.name ?? '');
    final cost = useTextEditingController(
      text: existing == null
          ? ''
          : existing.cost.amount.toStringAsFixed(currency.scale),
    );
    final life = useTextEditingController(
      text: existing == null ? '' : lifeYearsText(existing.usefulLifeMonths),
    );
    final note = useTextEditingController(text: existing?.note ?? '');
    final date = useState(existing?.acquiredOn ?? _today());
    final nameError = useState<String?>(null);
    final costError = useState<String?>(null);
    final lifeError = useState<String?>(null);

    if (assetId != null && existing == null) return _missing(state);

    void save() {
      nameError.value = name.text.trim().isEmpty ? 'Enter a name' : null;
      costError.value = linked ? null : validateAmount(cost.text, currency);
      final months = parseLifeYears(life.text);
      lifeError.value = months == null
          ? 'Enter the years it will last, e.g. 3'
          : null;
      if (nameError.value != null ||
          costError.value != null ||
          lifeError.value != null) {
        return;
      }
      final asset = PersonalAsset(
        id: existing?.id ?? const Uuid().v4(),
        name: name.text.trim(),
        cost: linked ? existing.cost : Money.parse(cost.text, currency),
        acquiredOn: linked ? existing.acquiredOn : date.value,
        usefulLifeMonths: months!,
        expenseId: existing?.expenseId ?? '',
        note: note.text.trim(),
        soldOn: existing?.soldOn,
        saleProceeds: existing?.saleProceeds,
        saleIncomeId: existing?.saleIncomeId ?? '',
      );
      context.read<AssetBloc>().add(SaveAsset(asset));
      context.pop();
    }

    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: existing == null ? 'New asset' : 'Edit asset',
      ),
      body: MinimalForm(
        onSubmit: save,
        child: MinimalFormSection(
          children: [
            MinimalTextField(
              label: 'What is it',
              hint: 'e.g. Laptop',
              controller: name,
              autofocus: existing == null,
              error: nameError.value,
              onChanged: (_) => nameError.value = null,
            ),
            if (linked)
              MinimalListTile(
                title: context.amount(existing.cost),
                subtitle:
                    'Bought ${formatDay(existing.acquiredOn)}. Edit the '
                    'expense to change the cost or date.',
                icon: LucideIcons.receipt,
                onTap: () => context.pushNamed(
                  Routes.editExpense.name,
                  pathParameters: {'expenseId': existing.expenseId},
                ),
              )
            else ...[
              MinimalTextField(
                label: 'Cost (${currency.code})',
                hint: 'e.g. 22290',
                helper:
                    'Already owned: no account balance changes. To pay for '
                    'something new, add an expense and turn on "Track as a '
                    'personal asset".',
                controller: cost,
                mono: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                error: costError.value,
                onChanged: (_) => costError.value = null,
              ),
              MinimalDatePicker(
                label: 'Bought on',
                value: date.value,
                mode: MinimalDatePickerMode.date,
                last: DateTime.now(),
                onChanged: (v) => date.value = v,
              ),
            ],
            MinimalTextField(
              label: 'Useful life (years)',
              hint: 'e.g. 3',
              helper: 'Depreciates evenly each month down to zero.',
              controller: life,
              mono: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              error: lifeError.value,
              onChanged: (_) => lifeError.value = null,
            ),
            MinimalTextField(label: 'Note', hint: 'Optional', controller: note),
          ],
        ),
      ),
      footer: MinimalButton('Save asset', expand: true, onPressed: save),
    );
  }
}
