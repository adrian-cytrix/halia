import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/income.dart';
import '../../domain/models/market_board.dart';
import '../../domain/models/market_mover.dart';
import '../../domain/money/money.dart';
import '../bloc/income/income_bloc.dart';
import '../bloc/stocks/crypto_market_cubit.dart';
import '../bloc/stocks/market_heatmap_cubit.dart';
import '../bloc/stocks/stocks_bloc.dart';
import '../bloc/stocks/stocks_event.dart';
import '../bloc/stocks/stocks_state.dart';
import '../format/money_formatter.dart';
import '../widgets/private_amounts.dart';
import '../icons.dart';
import '../router/routes.dart';
import '../widgets/adaptive.dart';
import '../widgets/crypto_tab.dart';
import '../widgets/lookups.dart';
import '../widgets/market_heatmap.dart';

/// Opens the trade form, optionally pre-filled.
void openTrade(
  BuildContext context, {
  String? symbol,
  Decimal? price,
  bool isBuy = true,
}) => context.pushNamed(
  Routes.trade.name,
  queryParameters: {
    'symbol': ?symbol,
    if (price != null) 'price': price.toString(),
    'side': isBuy ? 'buy' : 'sell',
  },
);

/// Opens [symbol]'s candlestick and monthly TPO charts.
void openChart(BuildContext context, String symbol) => context.pushNamed(
  Routes.stockChart.name,
  pathParameters: {'symbol': symbol},
);

/// A chart icon that opens [symbol]'s chart page.
class ChartButton extends StatelessWidget {
  const ChartButton(this.symbol, {super.key});

  final String symbol;

  @override
  Widget build(BuildContext context) => MinimalIconButton(
    LucideIcons.chartCandlestick,
    label: '$symbol chart',
    onPressed: () => openChart(context, symbol),
  );
}

/// PSE portfolio, market movers and the market heatmap, in PHP, and
/// crypto prices in USDT.
class StocksScreen extends HookWidget {
  const StocksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tab = useState(0);
    final crypto = tab.value == 3;
    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: 'Invest',
        subtitle: crypto ? 'Crypto on Bitget' : 'Philippine Stock Exchange',
        actions: [
          const HideAmountsButton(),
          MinimalIconButton(
            LucideIcons.refreshCw,
            label: 'Refresh prices',
            onPressed: () {
              if (crypto) {
                context.read<CryptoMarketCubit>().load();
                return;
              }
              context.read<StocksBloc>()
                ..add(const RefreshPortfolioPrices())
                ..add(const LoadMarketMovers());
              if (tab.value == 2) context.read<MarketHeatmapCubit>().load();
            },
          ),
          // Trades are PSE shares paid in pesos.
          if (!crypto)
            MinimalIconButton(
              LucideIcons.plus,
              label: 'New trade',
              onPressed: () => openTrade(context),
            ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MinimalTabBar(
            tabs: const ['Portfolio', 'Market', 'Heatmap', 'Crypto'],
            selectedIndex: tab.value,
            onChanged: (i) => tab.value = i,
          ),
          switch (tab.value) {
            0 => const _PortfolioTab(),
            1 => const _MarketTab(),
            2 => const _HeatmapTab(),
            _ => const CryptoTab(),
          },
        ],
      ),
    );
  }
}

class _PortfolioTab extends HookWidget {
  const _PortfolioTab();

  @override
  Widget build(BuildContext context) {
    final search = useTextEditingController();
    final state = context.watch<StocksBloc>().state;
    final holdings = state.portfolioHoldings;
    final quote = state.currentStock;

    void lookUp(String value) {
      final sym = value.trim().toUpperCase();
      if (sym.isNotEmpty) context.read<StocksBloc>().add(GetStockPrice(sym));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: MinimalInsets.screen,
          child: MinimalStatRow(
            children: [
              MinimalStat(
                label: 'Invested',
                value: context.amount(state.totalInvested),
              ),
              _pnlStat(context, 'Unrealized', state.unrealizedGainLossYTD),
              _pnlStat(
                context,
                'Realized this year',
                state.realizedGainLossYTD,
              ),
            ],
          ),
        ),
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: MinimalSearchField(
            hint: 'Look up a symbol, e.g. JFC',
            controller: search,
            onSubmitted: lookUp,
            clearable: true,
          ),
        ),
        if (state.isLoading && quote == null)
          const MinimalLoadingState(message: 'Fetching price…')
        else if (state.error case final e?)
          MinimalErrorState(
            title: "Couldn't fetch the price",
            message: e,
            onRetry: () => lookUp(search.text),
          )
        else if (quote != null)
          MinimalListSection(
            children: [
              MinimalListTile(
                title: quote.symbol,
                subtitle: quote.isLastClose ? 'Last close' : 'Latest price',
                icon: LucideIcons.chartLine,
                meta: MoneyFormatter.price(quote.latestPrice),
                trailing: ChartButton(quote.symbol),
                below: Row(
                  children: [
                    MinimalButton(
                      'Buy',
                      size: MinimalButtonSize.small,
                      onPressed: () => openTrade(
                        context,
                        symbol: quote.symbol,
                        price: quote.latestPrice,
                      ),
                    ),
                    const MinimalGap(MinimalSpacing.s8),
                    MinimalButton(
                      'Sell',
                      size: MinimalButtonSize.small,
                      variant: MinimalButtonVariant.secondary,
                      onPressed: (holdings[quote.symbol] ?? 0) > 0
                          ? () => openTrade(
                              context,
                              symbol: quote.symbol,
                              price: quote.latestPrice,
                              isBuy: false,
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        MinimalSectionHeader('Holdings', count: '${holdings.length}'),
        if (holdings.isEmpty)
          MinimalEmptyState(
            icon: LucideIcons.briefcase,
            title: 'No holdings yet',
            body: 'Record a buy to start tracking your portfolio.',
            actionLabel: 'New trade',
            onAction: () => openTrade(context),
          )
        else
          MinimalListSection(
            children: [
              for (final MapEntry(key: sym, value: shares) in holdings.entries)
                _HoldingTile(
                  state: state,
                  symbol: sym,
                  shares: shares,
                  onTap: () {
                    search.text = sym;
                    lookUp(sym);
                  },
                ),
            ],
          ),
        const _DividendsSection(),
        if (state.portfolioTransactions.isNotEmpty) ...[
          MinimalSectionHeader(
            'Trades',
            count: '${state.portfolioTransactions.length}',
          ),
          MinimalListSection(
            children: [
              for (final tr in state.portfolioTransactions)
                MinimalListTile(
                  title: '${tr.isBuy ? 'Buy' : 'Sell'} ${tr.symbol}',
                  subtitle: [
                    context.amountsHidden
                        ? '$kHiddenAmount at ₱$kHiddenAmount'
                        : tr.isBuy && tr.totalWithFees.isZero
                        ? '${tr.shares} free shares (stock dividend)'
                        : '${tr.shares} at ${MoneyFormatter.price(tr.price)}',
                    formatDay(tr.date),
                    if (tr.accountId.isEmpty) 'already owned',
                  ].join(' · '),
                  icon: tr.isBuy
                      ? LucideIcons.arrowDownLeft
                      : LucideIcons.arrowUpRight,
                  meta: context.amount(tr.totalWithFees),
                  onTap: () => context.pushNamed(
                    Routes.editTrade.name,
                    pathParameters: {'tradeId': tr.id},
                  ),
                ),
            ],
          ),
        ],
        const MinimalGap(MinimalSpacing.s24),
      ],
    );
  }

  static MinimalStat _pnlStat(
    BuildContext context,
    String label,
    Money value,
  ) => MinimalStat(
    label: label,
    value: context.amount(value, signed: true),
    tone: context.amountsHidden
        ? MinimalTone.neutral
        : value.isNegative
        ? MinimalTone.destructive
        : value.isZero
        ? MinimalTone.neutral
        : MinimalTone.success,
  );
}

class _HoldingTile extends StatelessWidget {
  const _HoldingTile({
    required this.state,
    required this.symbol,
    required this.shares,
    required this.onTap,
  });

  final StocksState state;
  final String symbol;
  final int shares;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final price = state.latestPrices[symbol];
    final avg = state.averageCostBasis[symbol];
    // Net of estimated sell fees, computed in the domain.
    final pnl = price == null
        ? null
        : state.portfolio.unrealizedGainLoss({symbol: price});
    return MinimalListTile(
      title: symbol,
      subtitle: [
        if (context.amountsHidden) ...[
          '$kHiddenAmount shares',
          if (avg != null) 'avg ₱$kHiddenAmount',
        ] else ...[
          '$shares shares',
          if (avg != null) 'avg ${MoneyFormatter.price(avg)}',
        ],
        if (price != null) 'now ${MoneyFormatter.price(price)}',
      ].join(' · '),
      icon: LucideIcons.briefcase,
      meta: pnl == null ? '—' : context.amount(pnl, signed: true),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pnl != null)
            MinimalTag(
              pnl.isNegative ? 'Loss' : 'Gain',
              tone: pnl.isNegative
                  ? MinimalTone.destructive
                  : MinimalTone.success,
            ),
          ChartButton(symbol),
        ],
      ),
      onTap: onTap,
    );
  }
}

class _MarketTab extends HookWidget {
  const _MarketTab();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<StocksBloc>().state;
    final showGainers = useState(true);
    useEffect(() {
      if (state.marketMovers == null && !state.marketMoversLoading) {
        context.read<StocksBloc>().add(const LoadMarketMovers());
      }
      return null;
    }, const []);

    final movers = state.marketMovers;
    if (state.marketMoversLoading && movers == null) {
      return const MinimalLoadingState(message: 'Loading market movers…');
    }
    if (state.marketMoversError case final e? when movers == null) {
      return MinimalErrorState(
        title: "Couldn't load the market",
        message: e,
        onRetry: () => context.read<StocksBloc>().add(const LoadMarketMovers()),
      );
    }
    if (movers == null ||
        movers.topGainers.isEmpty && movers.topLosers.isEmpty) {
      return const MinimalEmptyState(
        icon: LucideIcons.chartLine,
        title: 'No market data',
        body: 'Pull to refresh later.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: Row(
            children: [
              MinimalTag(
                movers.isMarketOpen ? 'Market open' : 'Market closed',
                tone: movers.isMarketOpen
                    ? MinimalTone.success
                    : MinimalTone.neutral,
              ),
            ],
          ),
        ),
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: MinimalSegmentedButton<bool>(
            value: showGainers.value,
            expand: true,
            segments: [
              MinimalButtonSegment(
                true,
                'Top gainers (${movers.topGainers.length})',
              ),
              MinimalButtonSegment(
                false,
                'Top losers (${movers.topLosers.length})',
              ),
            ],
            onChanged: (v) => showGainers.value = v,
          ),
        ),
        _MoverList(showGainers.value ? movers.topGainers : movers.topLosers),
        const MinimalGap(MinimalSpacing.s24),
      ],
    );
  }
}

/// The whole market on one map, with its advance/decline counts. Both
/// follow the chosen sector.
class _HeatmapTab extends HookWidget {
  const _HeatmapTab();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<MarketHeatmapCubit>();
    final state = context.watch<MarketHeatmapCubit>().state;
    useEffect(() {
      if (state.board == null) cubit.load();
      return null;
    }, const []);

    final board = state.board;
    final failure = state.failure;
    if (board == null) {
      return failure == null
          ? const MinimalLoadingState(message: "Loading today's prices…")
          : MinimalErrorState(
              title: "Couldn't load the market",
              message: failure.userMessage,
              onRetry: cubit.load,
            );
    }
    if (board.quotes.isEmpty) {
      return const MinimalEmptyState(
        icon: LucideIcons.chartLine,
        title: 'No market data',
        body: 'Try again once the market opens.',
      );
    }

    final t = context.minimalTheme;
    final quiet = t.text.caption.copyWith(color: t.colors.mutedForeground);
    final quotes = state.quotes;
    final breadth = MarketBreadth.of(quotes);
    final turnover = quotes.fold(Decimal.zero, (s, q) => s + q.turnover);
    final size = MediaQuery.sizeOf(context);
    final height = size.width >= Breakpoints.rail
        ? (size.height - 352).clamp(360.0, 720.0)
        : (size.width * 1.35).clamp(360.0, 560.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: MinimalChipRow(
            children: [
              for (final f in [
                const MarketFilter.all(),
                const MarketFilter.index(),
                for (final s in MarketSector.values) MarketFilter.sector(s),
              ])
                MinimalChip(
                  f.label,
                  selected: state.filter == f,
                  onPressed: () => cubit.filter(f),
                ),
            ],
          ),
        ),
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: MinimalStatRow.joined(
            children: [
              MinimalStat(
                label: 'Advances',
                value: '${breadth.advances}',
                tone: MinimalTone.success,
              ),
              MinimalStat(label: 'Unchanged', value: '${breadth.unchanged}'),
              MinimalStat(
                label: 'Declines',
                value: '${breadth.declines}',
                tone: MinimalTone.destructive,
              ),
            ],
          ),
        ),
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BreadthBar(breadth),
              const MinimalGap(MinimalSpacing.s8),
              Text(
                [
                  if (breadth.ratio case final r?)
                    'Advance/decline ratio ${r.toStringAsFixed(2)}',
                  '${formatTurnover(turnover)} traded',
                  '${breadth.untraded} with no trades',
                ].join(' · '),
                style: quiet,
              ),
            ],
          ),
        ),
        if (breadth.traded == 0)
          const MinimalEmptyState(
            icon: LucideIcons.chartLine,
            title: 'No trades yet',
            body: 'Nothing here has traded today.',
          )
        else
          Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: MarketHeatmap(
              quotes: quotes,
              height: height,
              onStock: (q) => openChart(context, q.symbol),
              onSector: (s) => cubit.filter(MarketFilter.sector(s)),
            ),
          ),
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: Wrap(
            spacing: MinimalSpacing.s16,
            runSpacing: MinimalSpacing.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const HeatmapLegend(),
              Text('Size: pesos traded today', style: quiet),
              Text(
                state.loading
                    ? 'Refreshing…'
                    : failure != null
                    ? "Couldn't refresh. Prices as of ${_time(context, board)}"
                    : '${board.statusLabel} · as of ${_time(context, board)}',
                style: quiet,
              ),
            ],
          ),
        ),
        const MinimalGap(MinimalSpacing.s24),
      ],
    );
  }

  static String _time(BuildContext context, MarketBoard board) =>
      TimeOfDay.fromDateTime(board.fetchedAt).format(context);
}

class _MoverList extends StatelessWidget {
  const _MoverList(this.movers);

  final List<MarketMover> movers;

  @override
  Widget build(BuildContext context) => MinimalListSection(
    children: [
      for (final m in movers)
        MinimalListTile(
          title: m.symbol,
          subtitle: m.name,
          meta: MoneyFormatter.price(m.currentPrice),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MinimalTag(
                '${m.changePercent >= 0 ? '+' : ''}${m.changePercent.toStringAsFixed(2)}%',
                tone: m.changePercent >= 0
                    ? MinimalTone.success
                    : MinimalTone.destructive,
              ),
              ChartButton(m.symbol),
            ],
          ),
          onTap: () =>
              openTrade(context, symbol: m.symbol, price: m.currentPrice),
        ),
    ],
  );
}

/// Cash dividends received (incomes tagged with a stock), newest first.
class _DividendsSection extends StatelessWidget {
  const _DividendsSection();

  @override
  Widget build(BuildContext context) {
    final incomes = switch (context.watch<IncomeBloc>().state) {
      IncomeLoaded(:final incomes) => incomes,
      _ => const <Income>[],
    };
    final dividends = [
      for (final i in incomes)
        if (i.isDividend) i,
    ]..sort((a, b) => b.date.compareTo(a.date));
    final year = DateTime.now().year;
    final thisYear = dividends
        .where((d) => d.date.year == year && d.amount.currency == Currency.php)
        .map((d) => d.amount)
        .sum(Currency.php);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MinimalSectionHeader(
          'Cash dividends',
          trailing: MinimalButton(
            'Add',
            variant: MinimalButtonVariant.ghost,
            size: MinimalButtonSize.small,
            onPressed: () => context.pushNamed(Routes.cashDividend.name),
          ),
        ),
        if (dividends.isNotEmpty)
          MinimalListSection(
            children: [
              MinimalListTile(
                title: 'Received this year',
                meta: context.amount(thisYear),
                dense: true,
              ),
              for (final d in dividends)
                MinimalListTile(
                  title: '${d.stockSymbol} dividend',
                  subtitle: formatDay(d.date),
                  icon: LucideIcons.coins,
                  meta: context.amount(d.amount, signed: true),
                  onTap: () => context.pushNamed(
                    Routes.editIncome.name,
                    pathParameters: {'incomeId': d.id},
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
