import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/crypto_board.dart';
import '../../domain/money/money.dart';
import '../bloc/stocks/crypto_market_cubit.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import '../router/routes.dart';

/// Coins listed before "Show more".
const _pageSize = 50;

/// Bitget's coins with their USDT prices. Tapping one opens its chart.
class CryptoTab extends HookWidget {
  const CryptoTab({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CryptoMarketCubit>();
    final state = context.watch<CryptoMarketCubit>().state;
    final search = useTextEditingController(text: state.query);
    final limit = useState(_pageSize);
    useEffect(() {
      if (state.board == null) cubit.load();
      return null;
    }, const []);

    final board = state.board;
    final failure = state.failure;
    if (board == null) {
      return failure == null
          ? const MinimalLoadingState(message: 'Loading coin prices…')
          : MinimalErrorState(
              title: "Couldn't load coin prices",
              message: failure.userMessage,
              onRetry: cubit.load,
            );
    }

    final t = context.minimalTheme;
    final quotes = state.quotes;
    final time = TimeOfDay.fromDateTime(board.fetchedAt).format(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: MinimalSearchField(
            hint: 'Search a coin, e.g. BTC or Bitcoin',
            controller: search,
            onChanged: (v) {
              limit.value = _pageSize;
              cubit.search(v);
            },
            clearable: true,
          ),
        ),
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: MinimalSegmentedButton<CryptoSort>(
            value: state.sort,
            expand: true,
            segments: [
              for (final s in CryptoSort.values)
                MinimalButtonSegment(s, s.label),
            ],
            onChanged: (v) {
              limit.value = _pageSize;
              cubit.sort(v);
            },
          ),
        ),
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: Text(
            state.loading
                ? 'Refreshing…'
                : failure != null
                ? "Couldn't refresh. Prices as of $time"
                : 'Prices in USDT, change over 24 hours · as of $time',
            style: t.text.caption.copyWith(color: t.colors.mutedForeground),
          ),
        ),
        if (quotes.isEmpty)
          MinimalEmptyState(
            icon: LucideIcons.chartCandlestick,
            title: 'No coins found',
            body: state.query.trim().isEmpty
                ? 'Nothing to show here right now.'
                : 'Bitget has no USDT pair matching '
                      '"${state.query.trim()}".',
          )
        else
          MinimalListSection(
            children: [for (final q in quotes.take(limit.value)) _CoinTile(q)],
          ),
        if (quotes.length > limit.value)
          Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: MinimalButton(
              'Show more',
              variant: MinimalButtonVariant.secondary,
              onPressed: () => limit.value += _pageSize,
            ),
          ),
        const MinimalGap(MinimalSpacing.s24),
      ],
    );
  }
}

class _CoinTile extends StatelessWidget {
  const _CoinTile(this.quote);

  final CryptoQuote quote;

  @override
  Widget build(BuildContext context) => MinimalListTile(
    title: quote.coin,
    subtitle: [
      if (quote.name.isNotEmpty && quote.name != quote.coin) quote.name,
      '${_compact(quote.turnover)} traded',
    ].join(' · '),
    meta: MoneyFormatter.plainPrice(quote.price),
    trailing: MinimalTag(
      '${quote.changePercent >= 0 ? '+' : ''}'
      '${quote.changePercent.toStringAsFixed(2)}%',
      tone: quote.changePercent >= 0
          ? MinimalTone.success
          : MinimalTone.destructive,
    ),
    onTap: () => context.pushNamed(
      Routes.cryptoChart.name,
      pathParameters: {'symbol': quote.symbol},
    ),
  );

  /// "519.1M".
  static String _compact(Decimal v) {
    for (final (zeros, unit) in [(9, 'B'), (6, 'M'), (3, 'K')]) {
      if (v >= Decimal.one.shift(zeros)) {
        return '${v.shift(-zeros).toStringAsFixed(1)}$unit';
      }
    }
    return v.toStringAsFixed(0);
  }
}
