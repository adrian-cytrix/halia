import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/stock_transaction.dart';
import '../../domain/money/money.dart';
import '../../domain/stocks/pse_fees.dart';
import '../bloc/stocks/stocks_bloc.dart';
import '../bloc/stocks/stocks_event.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import '../router/routes.dart';
import '../widgets/lookups.dart';
import '../widgets/side_sheet.dart';

/// Records a PSE buy or sell, or edits a saved one when [editingTradeId] is
/// set. Trades are in PHP.
class StockTradeScreen extends HookWidget {
  const StockTradeScreen({
    super.key,
    this.initialSymbol,
    this.initialPrice,
    this.initialIsBuy = true,
    this.editingTradeId,
  });

  final String? initialSymbol;
  final Decimal? initialPrice;
  final bool initialIsBuy;
  final String? editingTradeId;

  @override
  Widget build(BuildContext context) {
    final stocks = context.watch<StocksBloc>().state;
    final StockTransaction? editing = editingTradeId == null
        ? null
        : stocks.portfolioTransactions
              .where((x) => x.id == editingTradeId)
              .firstOrNull;
    if (editingTradeId != null && editing == null) {
      return MinimalScaffold(
        topBar: MinimalAppBar(
          title: 'Edit trade',
          leading: sideSheetLeading(context),
        ),
        body: const MinimalEmptyState(
          icon: LucideIcons.chartCandlestick,
          title: 'Trade not found',
          body: 'It may have been deleted.',
        ),
      );
    }
    return _TradeForm(
      key: ValueKey(editing?.id),
      editing: editing,
      initialSymbol: editing?.symbol ?? initialSymbol,
      initialPrice: editing?.price ?? initialPrice,
      initialIsBuy: editing?.isBuy ?? initialIsBuy,
    );
  }
}

class _TradeForm extends HookWidget {
  const _TradeForm({
    super.key,
    required this.editing,
    required this.initialSymbol,
    required this.initialPrice,
    required this.initialIsBuy,
  });

  final StockTransaction? editing;
  final String? initialSymbol;
  final Decimal? initialPrice;
  final bool initialIsBuy;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final editing = this.editing;
    final symbolCtl = useTextEditingController(text: initialSymbol ?? '');
    final priceCtl = useTextEditingController(
      text: initialPrice?.toString() ?? '',
    );
    final sharesCtl = useTextEditingController(
      text: editing == null ? '' : '${editing.shares}',
    );
    // Prefilled only when the saved total was typed in, i.e. differs from
    // what Halia would compute from the saved price.
    final totalCtl = useTextEditingController(
      text: editing == null || editing.totalWithFees == _computedTotal(editing)
          ? ''
          : editing.totalWithFees.amount.toStringAsFixed(2),
    );
    useListenable(totalCtl);
    useListenable(symbolCtl);
    useListenable(priceCtl);
    useListenable(sharesCtl);
    final isBuy = useState(initialIsBuy);
    final date = useState(editing?.date ?? DateTime.now());
    final accountId = useState<String?>(
      editing != null && _isStockDividend(editing)
          ? _kStockDividend
          : editing?.accountId,
    );
    final showErrors = useState(false);

    final stocks = context.watch<StocksBloc>().state;
    final accounts = [
      for (final a in watchAccounts(context))
        if (a.currency == Currency.php) a,
    ];

    final symbol = symbolCtl.text.trim().toUpperCase();
    // When editing, the trade being changed doesn't count against itself.
    final held =
        (stocks.portfolioHoldings[symbol] ?? 0) +
        (editing != null && editing.symbol == symbol
            ? (editing.isBuy ? -editing.shares : editing.shares)
            : 0);
    final avgCost = stocks.averageCostBasis[symbol];
    final price = parsePrice(priceCtl.text);
    final shares = int.tryParse(sharesCtl.text.trim()) ?? 0;

    final symbolError = symbol.isEmpty ? 'Enter a symbol' : null;
    // Free shares (stock dividend): no price, no cost, no cash moves.
    final dividend = isBuy.value && accountId.value == _kStockDividend;
    final priceError = price == null && !dividend
        ? 'Enter a price with up to 12 decimals'
        : null;
    final sharesError = shares <= 0
        ? 'Enter a whole number of shares'
        : !isBuy.value && shares > held
        ? 'You hold $held shares'
        : null;
    // '' = shares already owned before the app: no cash moves.
    final existing = isBuy.value && accountId.value == '';
    final accountError =
        accountId.value == null ||
            !isBuy.value && (existing || accountId.value == _kStockDividend)
        ? 'Choose an account'
        : null;

    final totalText = totalCtl.text.trim();
    final typedTotal = totalText.isEmpty
        ? null
        : Money.tryParse(totalText, Currency.php);
    final totalError =
        !dividend &&
            totalText.isNotEmpty &&
            (typedTotal == null || !typedTotal.isPositive)
        ? 'Enter an amount like 2,808.26, or leave it empty'
        : null;

    final fees = !existing && !dividend && price != null && shares > 0
        ? TradeFees.compute(shares: shares, price: price, isBuy: isBuy.value)
        : null;
    final effectiveTotal = typedTotal ?? fees?.total;
    final pnl = !isBuy.value && avgCost != null && effectiveTotal != null
        ? effectiveTotal -
              Money.rounded(avgCost * Decimal.fromInt(shares), Currency.php)
        : null;

    void submit() {
      showErrors.value = true;
      if (symbolError != null ||
          priceError != null ||
          sharesError != null ||
          totalError != null ||
          accountError != null) {
        return;
      }
      context.read<StocksBloc>().add(
        ExecuteStockTrade(
          id: editing?.id ?? const Uuid().v4(),
          replacesExisting: editing != null,
          symbol: symbol,
          shares: shares,
          price: dividend ? Decimal.zero : price!,
          isBuy: isBuy.value,
          accountId: dividend ? '' : accountId.value!,
          date: date.value,
          existingHolding: existing,
          stockDividend: dividend,
          total: dividend ? null : typedTotal,
        ),
      );
      showMinimalSnackBar(
        context,
        dividend
            ? 'Added $shares free $symbol shares'
            : editing != null
            ? 'Saved $shares $symbol at ${MoneyFormatter.price(price!)}'
            : existing
            ? 'Added $shares $symbol at ${MoneyFormatter.price(price!)}'
            : '${isBuy.value ? 'Bought' : 'Sold'} $shares $symbol at '
                  '${MoneyFormatter.price(price!)}',
        icon: LucideIcons.check,
      );
      context.pop();
    }

    String? shown(String? e) => showErrors.value ? e : null;

    Future<void> delete() async {
      final sure =
          await showMinimalDialog<bool>(
            context,
            builder: (_) => const MinimalDialog(
              title: 'Delete this trade?',
              message:
                  'Its cost goes back to the account it was paid from (or its '
                  'proceeds come back out).',
              confirmLabel: 'Delete',
              cancelLabel: 'Keep',
              destructive: true,
            ),
          ) ??
          false;
      if (sure && context.mounted) {
        context.read<StocksBloc>().add(DeleteStockTrade(editing!.id));
        showMinimalSnackBar(
          context,
          'Deleted the ${editing.symbol} trade',
          icon: LucideIcons.check,
        );
        context.pop();
      }
    }

    final topBar = MinimalAppBar(
      leading: sideSheetLeading(context),
      title: editing == null ? 'Trade' : 'Edit trade',
      actions: [
        if (editing != null)
          MinimalIconButton(
            LucideIcons.trash2,
            label: 'Delete trade',
            onPressed: delete,
          ),
      ],
    );

    if (accounts.isEmpty && editing == null) {
      return MinimalScaffold(
        topBar: MinimalAppBar(
          title: 'Trade',
          leading: sideSheetLeading(context),
        ),
        body: MinimalEmptyState(
          icon: LucideIcons.wallet,
          title: 'Add a PHP account first',
          body: 'Trades are paid from or into a PHP account.',
          actionLabel: 'Add account',
          onAction: () => context.pushNamed(Routes.addAccount.name),
        ),
      );
    }

    return MinimalScaffold(
      topBar: topBar,
      body: MinimalForm(
        onSubmit: submit,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MinimalFormSection(
              children: [
                MinimalSegmentedButton<bool>(
                  value: isBuy.value,
                  expand: true,
                  segments: const [
                    MinimalButtonSegment(true, 'Buy'),
                    MinimalButtonSegment(false, 'Sell'),
                  ],
                  onChanged: (v) => isBuy.value = v,
                ),
                MinimalTextField(
                  label: 'Symbol',
                  hint: 'e.g. JFC',
                  key: const ValueKey('symbol'),
                  controller: symbolCtl,
                  autofocus: initialSymbol == null,
                  error: shown(symbolError),
                ),
                // Hidden, not removed, so the fields below keep their text.
                Visibility(
                  visible: !dividend,
                  maintainState: true,
                  child: MinimalTextField(
                    label: existing
                        ? 'Average cost per share (PHP)'
                        : 'Price per share (PHP)',
                    key: const ValueKey('price'),
                    controller: priceCtl,
                    mono: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    error: shown(priceError),
                  ),
                ),
                MinimalTextField(
                  label: dividend
                      ? 'Free shares received'
                      : isBuy.value
                      ? 'Shares'
                      : 'Shares (you hold $held)',
                  key: const ValueKey('shares'),
                  controller: sharesCtl,
                  mono: true,
                  keyboardType: TextInputType.number,
                  error: shown(sharesError),
                ),
                MinimalSelect<String>(
                  label: isBuy.value ? 'Pay from' : 'Receive into',
                  value: accountId.value,
                  prompt: 'Choose an account',
                  options: [
                    if (isBuy.value)
                      const MinimalSelectOption(
                        '',
                        'Shares I already own',
                        subtitle:
                            'No cash moves. Enter your average cost as the '
                            'price, fees included.',
                        icon: LucideIcons.briefcase,
                      ),
                    if (isBuy.value)
                      const MinimalSelectOption(
                        _kStockDividend,
                        'Stock dividend (free shares)',
                        subtitle:
                            'Adds shares at no cost, so your average cost '
                            'per share goes down.',
                        icon: LucideIcons.gift,
                      ),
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
                // Hidden, not removed, so the fields below keep their text.
                Visibility(
                  visible: !dividend,
                  maintainState: true,
                  child: MinimalTextField(
                    label: isBuy.value
                        ? 'Total paid, fees included (optional)'
                        : 'Net received after fees (optional)',
                    hint: 'Exact amount from your broker',
                    key: const ValueKey('total'),
                    controller: totalCtl,
                    mono: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    error: shown(totalError),
                  ),
                ),
                MinimalDatePicker(
                  label: 'Date',
                  value: date.value,
                  mode: MinimalDatePickerMode.date,
                  last: DateTime.now(),
                  onChanged: (v) => date.value = v,
                ),
              ],
            ),
            if (fees != null)
              MinimalFormSection(
                title: 'Breakdown',
                children: [
                  MinimalListSection(
                    children: [
                      MinimalListTile(
                        title: 'Gross',
                        meta: MoneyFormatter.format(fees.grossTrade),
                        dense: true,
                      ),
                      MinimalListTile(
                        title: 'Commission with VAT',
                        meta: MoneyFormatter.format(fees.commissionWithVat),
                        dense: true,
                      ),
                      MinimalListTile(
                        title: 'PSE and SCCP fees',
                        meta: MoneyFormatter.format(fees.otherFees),
                        dense: true,
                      ),
                      if (!fees.isBuy)
                        MinimalListTile(
                          title: 'Sales tax',
                          meta: MoneyFormatter.format(fees.salesTax),
                          dense: true,
                        ),
                      MinimalListTile(
                        title: fees.isBuy ? 'Total cost' : 'Net proceeds',
                        subtitle: typedTotal == null
                            ? null
                            : 'As you entered it (Halia estimated '
                                  '${MoneyFormatter.format(fees.total)})',
                        meta: MoneyFormatter.format(effectiveTotal!),
                      ),
                      if (pnl != null)
                        MinimalListTile(
                          title: 'Profit or loss',
                          subtitle:
                              'Against your average cost of ${MoneyFormatter.price(avgCost!)}',
                          meta: MoneyFormatter.format(pnl, signed: true),
                        ),
                    ],
                  ),
                ],
              ),
          ],
        ),
      ),
      footer: MinimalButton(
        editing != null
            ? 'Save changes'
            : dividend
            ? 'Add free shares'
            : existing
            ? 'Add holding'
            : isBuy.value
            ? 'Record buy'
            : 'Record sell',
        expand: true,
        onPressed: submit,
      ),
    );
  }
}

/// The total Halia computes for [t] from its price: fees on top for a trade
/// through an account, average cost times shares for shares already owned.
Money _computedTotal(StockTransaction t) => t.accountId.isEmpty
    ? Money.rounded(t.price * Decimal.fromInt(t.shares), Currency.php)
    : TradeFees.compute(shares: t.shares, price: t.price, isBuy: t.isBuy).total;

/// Select value for free shares from a stock dividend.
const _kStockDividend = 'stock-dividend';

/// A buy of free shares: no account, no price, no cost.
bool _isStockDividend(StockTransaction t) =>
    t.isBuy && t.accountId.isEmpty && t.totalWithFees.isZero;
