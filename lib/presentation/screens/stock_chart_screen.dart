import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/money/money.dart';
import '../../domain/models/crypto_board.dart';
import '../../domain/models/price_bar.dart';
import '../../domain/stocks/chart_market.dart';
import '../../domain/stocks/market_profile.dart';
import '../../domain/stocks/order_flow.dart';
import '../../domain/stocks/weekly_bars.dart';
import '../../domain/stocks/chart_indicator.dart';
import '../bloc/stocks/chart_drawings_cubit.dart';
import '../bloc/stocks/chart_indicators_cubit.dart';
import '../bloc/stocks/stock_chart_cubit.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import '../widgets/charts.dart';
import '../widgets/indicator_sheets.dart';
import '../widgets/interval_picker.dart';
import '../stock_chart_web/chart_payload.dart';
import '../stock_chart_web/chart_readout.dart';
import '../stock_chart_web/tradingview_chart.dart';
import '../widgets/stock_charts.dart';
import '../widgets/toggle_rows.dart';
import 'stocks_screen.dart' show openTrade;

/// How far back the candlestick chart opens, in hours (null for all of
/// it), and the timeframe picking it switches to.
typedef _Range = (String label, int? hours, BarSize size);

const _ranges = <_Range>[
  ('1M', 31 * 24, BarSize.day),
  ('3M', 92 * 24, BarSize.day),
  ('6M', 183 * 24, BarSize.day),
  ('1Y', 366 * 24, BarSize.day),
  ('3Y', 1096 * 24, BarSize.week),
  ('5Y', 1827 * 24, BarSize.week),
  ('All', null, BarSize.month),
];

/// Where markets have candles shorter than a day.
const _shortRanges = <_Range>[
  ('6H', 6, BarSize.minute),
  ('1D', 24, BarSize.fiveMinutes),
  ('1W', 7 * 24, BarSize.hour),
];

List<_Range> _rangesOf(ChartMarket market) => [
  if (market.intraday) ..._shortRanges,
  ..._ranges,
];

/// The range picking [size] leaves the chart on: [now], or a wider one
/// when that would show only a handful of bars. Candles shorter than a day
/// open close up, whatever the range was.
_Range _rangeFor(BarSize size, _Range now) {
  if (size.seconds case final seconds?) {
    return seconds < 5 * 60
        ? _shortRanges[0]
        : seconds < 30 * 60
        ? _shortRanges[1]
        : seconds <= 60 * 60
        ? _shortRanges[2]
        : _ranges[0];
  }
  final min = switch (size) {
    BarSize.threeDays || BarSize.week => _ranges[2],
    BarSize.month => _ranges[4],
    BarSize.quarter => _ranges[5],
    _ => _ranges[0],
  };
  final hours = now.$2;
  return hours != null && hours < min.$2! ? min : now;
}

/// The timeframe picking [range] leaves the chart on: its own, unless the
/// candles on the chart are shorter than a day, go back that far and
/// wouldn't be only a handful.
BarSize _sizeFor(_Range range, BarSize now) {
  final hours = range.$2;
  final length = now.seconds;
  if (hours == null || length == null || now == BarSize.second) {
    return range.$3;
  }
  // About 3,000 of the bars it is made from are here; three quarters of
  // that leaves room for studies to settle.
  final reach = 2250 * now.source.seconds! ~/ 3600;
  return hours <= reach && hours * 3600 ~/ length >= 24 ? now : range.$3;
}

/// Short names of the timeframes in a stock's picker.
String _short(BarSize size) => switch (size) {
  BarSize.day => 'D',
  BarSize.week => 'W',
  BarSize.month => 'M',
  _ => intervalLabel(size),
};

/// [value] as [market] quotes it: "₱4.35", or "97,123.45" in USDT.
String _price(ChartMarket market, Decimal value) => switch (market) {
  ChartMarket.pse => MoneyFormatter.price(value),
  ChartMarket.crypto => MoneyFormatter.plainPrice(value),
};

/// One stock's or coin's chart page: daily candlesticks and its monthly TPO
/// profile. Opened from the chart icon beside each stock on Invest,
/// and from its Crypto tab.
class StockChartScreen extends HookWidget {
  const StockChartScreen({
    super.key,
    required this.symbol,
    this.market = ChartMarket.pse,
  });

  final String symbol;
  final ChartMarket market;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<StockChartCubit>().state;
    // Kept here so reloading the prices keeps them.
    final range = useState<_Range>(_ranges[1]);
    final size = useState(_ranges[1].$3);
    final crypto = market == ChartMarket.crypto;
    final name = crypto ? CryptoQuote.coinOf(symbol) : symbol;
    final live = switch (state) {
      StockChartLoaded(live: LivePrices.on) => ' · Live',
      StockChartLoaded(live: LivePrices.reconnecting) => ' · Reconnecting…',
      _ => '',
    };
    void load() => context.read<StockChartCubit>().load(symbol, market: market);
    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: name,
        subtitle: crypto
            ? 'Prices in ${CryptoQuote.quoteCoin} · ${market.source}$live'
            : 'Daily prices · ${market.source}',
        actions: [
          MinimalIconButton(
            LucideIcons.refreshCw,
            label: 'Reload prices',
            onPressed: load,
          ),
          // Trades are PSE shares paid in pesos.
          if (!crypto)
            MinimalIconButton(
              LucideIcons.plus,
              label: 'New trade',
              onPressed: () => openTrade(
                context,
                symbol: symbol,
                price: state is StockChartLoaded ? state.bars.last.close : null,
              ),
            ),
        ],
      ),
      body: switch (state) {
        StockChartLoading() => const MinimalLoadingState(
          message: 'Fetching price history…',
        ),
        StockChartFailed(:final failure) => MinimalErrorState(
          title: "Couldn't load $name's prices",
          message: failure.userMessage,
          onRetry: load,
        ),
        StockChartEmpty() => MinimalEmptyState(
          icon: LucideIcons.chartCandlestick,
          title: 'No price history',
          body: crypto
              ? '${market.source} has no trading days for $name.'
              : 'DragonFi has no trading days for $name.',
        ),
        final StockChartLoaded s => _Charts(
          symbol: symbol,
          state: s,
          range: range,
          size: size,
        ),
      },
    );
  }
}

class _Charts extends HookWidget {
  const _Charts({
    required this.symbol,
    required this.state,
    required this.range,
    required this.size,
  });

  final String symbol;
  final StockChartLoaded state;

  /// The range the chart opens on, and what one candle covers.
  final ValueNotifier<_Range> range;
  final ValueNotifier<BarSize> size;

  @override
  Widget build(BuildContext context) {
    final indicatorState = context.watch<ChartIndicatorsCubit>().state;
    final drawingState = context.watch<ChartDrawingsCubit>().state;
    final bars = state.bars;
    final market = state.market;
    final (rangeLabel, hours, _) = range.value;
    final barSize = size.value;
    void pick(_Range r, BarSize s) {
      range.value = r;
      size.value = s;
      context.read<StockChartCubit>().selectSize(
        s,
        lower: lowerSizesFor(
          indicatorState.visible.where((i) => i.shownOn(s)),
          s,
          market,
        ),
      );
    }

    // Candles shorter than a day come on their own; until they are here
    // the chart's place says so.
    final intraday = state.intraday[barSize.source];
    // Hourly candles are shown on the user's clock.
    final utcOffset = market.intraday
        ? bars.last.day.timeZoneOffset
        : Duration.zero;
    // Indicators read the whole series, so they are settled at the left
    // edge of the range.
    final history = useMemoized(
      () => !barSize.intraday
          ? barSize.fold(bars, market: market)
          : intraday is IntradayLoaded
          ? barSize.fold(intraday.bars, market: market)
          : const <PriceBar>[],
      [bars, barSize, market, intraday],
    );
    final last = barSize.intraday ? history.lastOrNull?.day : bars.last.day;
    final from = hours == null || last == null
        ? bars.first.day
        : last.subtract(Duration(hours: hours));
    final start = math.max(0, history.indexWhere((b) => !b.day.isBefore(from)));
    final shown = history.sublist(start);
    // The indicators on: the ones set to show at this timeframe, as in
    // each indicator's Visibility tab. Keyed on the stored list: `visible`
    // is a new one every time, which would redo every study on every price.
    final onChart = useMemoized(
      () => [
        for (final i in indicatorState.visible)
          if (i.shownOn(barSize)) i,
      ],
      [indicatorState.items, barSize],
    );
    // One TPO profile per month (or week) for the latest periods, each
    // built from that period's daily bars, or the chart's own candles when
    // they are shorter than a day.
    final tpo = onChart.where((i) => i.kind == IndicatorKind.tpo).firstOrNull;
    final profiles = useMemoized(
      () => tpo == null
          ? const <MarketProfile>[]
          : ChartPayload.profilesFor(
              bars,
              tpo,
              candles: barSize.intraday ? history : const [],
              market: market,
            ),
      [bars, tpo, barSize.intraday ? history : null, market],
    );
    // The shorter candles the footprint and cumulative delta are read from.
    final lowerSizes = lowerSizesFor(onChart, barSize, market);
    useEffect(() {
      context.read<StockChartCubit>().selectLower(lowerSizes);
      return null;
    }, [lowerSizes.map((s) => s.name).join(' ')]);
    final lower = useMemoized(
      () => {for (final s in lowerSizes) s: ?state.barsOf(s)},
      [
        for (final s in lowerSizes) ...[s, state.barsOf(s)],
      ],
    );
    final notes = {
      for (final c in onChart)
        if (c.kind.usesLower) c.id: _flowNote(c, state, barSize, lower),
    };
    // What the TradingView chart draws: the whole history, opened on the
    // range.
    final payload = useMemoized(
      () => ChartPayload.build(
        history: history,
        start: start,
        size: barSize,
        profiles: profiles,
        indicators: onChart,
        key: '$symbol-$rangeLabel-${barSize.name}',
        title: '$symbol · ${barSize.adjective}',
        market: market,
        utcOffset: utcOffset,
        lower: lower,
      ),
      [
        lower,
        market,
        history,
        start,
        barSize,
        profiles,
        onChart,
        rangeLabel,
        utcOffset,
      ],
    );
    // The legend's values: the bar under the crosshair, else the latest.
    final readout = useMemoized(
      () => ChartReadout.build(
        history,
        onChart,
        size: barSize,
        utcOffset: utcOffset,
        market: market,
        lower: lower,
      ),
      [history, onChart, barSize, utcOffset, market, lower],
    );
    // The candle still trading, between the bars' own updates.
    final tail = history.isEmpty ? const <PriceBar>[] : state.tailOf(barSize);
    final pageTick = useMemoized(
      () => tail.isEmpty ? null : ChartPayload.tick(tail, barSize, utcOffset),
      [...tail, barSize, utcOffset],
    );
    final latest = readout.withTail(tail);
    final hover = useValueNotifier<String?>(null);
    final decimals = payload['decimals'] as int? ?? 2;
    final screen = MediaQuery.sizeOf(context);
    // Full screen draws the candles over the whole window, above the
    // page's readable column and the sidebar, through an overlay portal so
    // it shares this page's state.
    final full = useMemoized(OverlayPortalController.new);
    final isFull = useState(false);
    // The legend's indicator lines folded away, as with TradingView's arrow.
    final legendFolded = useState(false);
    void setFull(bool on) {
      on ? full.show() : full.hide();
      isFull.value = on;
    }

    Widget controls({required bool inFull}) => Wrap(
      spacing: MinimalSpacing.s16,
      runSpacing: MinimalSpacing.s8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // The timeframe: what one candle covers.
        if (market.intraday)
          IntervalPicker(
            selected: barSize,
            onSelected: (v) => pick(_rangeFor(v, range.value), v),
          )
        else
          MinimalToggleGroup<BarSize>(
            small: true,
            selected: {barSize},
            items: [
              for (final b in BarSize.of(market))
                MinimalToggleItem(
                  b,
                  label: _short(b),
                  semanticLabel: '${b.adjective} timeframe',
                ),
            ],
            onChanged: (v) {
              if (v.isEmpty) return;
              pick(_rangeFor(v.first, range.value), v.first);
            },
          ),
        // The range the chart opens on.
        ToggleRows<_Range>(
          selected: range.value,
          items: [
            for (final r in _rangesOf(market))
              MinimalToggleItem(
                r,
                label: r.$1,
                semanticLabel: r.$1 == 'All' ? 'All years' : 'Last ${r.$1}',
              ),
          ],
          onSelected: (r) => pick(r, _sizeFor(r, barSize)),
        ),
        MinimalButton(
          'Indicators',
          icon: LucideIcons.chartSpline,
          size: MinimalButtonSize.small,
          variant: MinimalButtonVariant.secondary,
          onPressed: () => openIndicatorsSheet(context),
        ),
        MinimalIconButton(
          inFull ? LucideIcons.minimize2 : LucideIcons.maximize2,
          label: inFull ? 'Exit full screen' : 'Full screen',
          onPressed: () => setFull(!inFull),
        ),
      ],
    );

    final active = onChart;
    // The line is drawn from 1-minute candles.
    final candlesName =
        '${(barSize == BarSize.line ? BarSize.minute : barSize).adjective} '
        'candles';
    Widget panel({bool square = false}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (drawingState.failure case final f?) ...[
          Text(
            "Couldn't save the drawings: ${f.userMessage}",
            style: context.minimalTheme.text.caption.copyWith(
              color: context.minimalTheme.destructive,
            ),
          ),
          const MinimalGap(MinimalSpacing.s4),
        ],
        if (indicatorState.failure case final f?) ...[
          Text(
            "Couldn't save the indicators: ${f.userMessage}",
            style: context.minimalTheme.text.caption.copyWith(
              color: context.minimalTheme.destructive,
            ),
          ),
          const MinimalGap(MinimalSpacing.s4),
        ],
        if (barSize.intraday && history.isEmpty)
          Expanded(
            child: switch (intraday) {
              IntradayFailed(:final failure) => MinimalErrorState(
                title: "Couldn't load the $candlesName",
                message: failure.userMessage,
                onRetry: () =>
                    context.read<StockChartCubit>().selectSize(barSize),
              ),
              IntradayLoaded() => MinimalEmptyState(
                icon: LucideIcons.chartCandlestick,
                title: 'No $candlesName',
                body: '${market.source} has none for this coin.',
              ),
              _ => MinimalLoadingState(message: 'Fetching $candlesName…'),
            },
          )
        else
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: TradingViewChart(
                    payload: payload,
                    tick: pageTick,
                    drawings: drawingState.loaded ? drawingState.items : null,
                    onDrawingsChanged: context
                        .read<ChartDrawingsCubit>()
                        .replace,
                    magnet: drawingState.magnet,
                    symbol: symbol,
                    onMagnetChanged: context
                        .read<ChartDrawingsCubit>()
                        .setMagnet,
                    onEscape: () => setFull(false),
                    onHover: (t) => hover.value = t,
                    square: square,
                    covered: isFull.value && !square,
                    fallback: (_) => CandlestickPanel(
                      bars: shown,
                      history: history,
                      from: start,
                      size: barSize,
                      indicators: active,
                      profiles: profiles,
                      square: square,
                    ),
                  ),
                ),
                // The bar's prices, then what's on the chart, each with its
                // values and hide, settings and remove.
                Positioned(
                  // Right of the TradingView chart's drawing toolbar.
                  left: TradingViewChart.supported
                      ? 38 + MinimalSpacing.s8
                      : MinimalSpacing.s8,
                  top: MinimalSpacing.s4,
                  child: ValueListenableBuilder<String?>(
                    valueListenable: hover,
                    builder: (context, t, _) => ChartIndicatorLegend(
                      items: indicatorState.items,
                      readout: latest,
                      notes: notes,
                      index: latest.indexAt(t),
                      decimals: decimals,
                      collapsed: legendFolded.value,
                      onCollapsedChanged: (v) => legendFolded.value = v,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    final what = barSize == BarSize.line ? 'line' : 'candles';
    final title = '${barSize.adjective} $what';

    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900;
        // On a desktop window both charts fit on one screen.
        final chartHeight = wide
            ? (screen.height - 410).clamp(260.0, 640.0)
            : 380.0;

        final candles = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MinimalSectionHeader(
              title,
              count: '${shown.length} ${barSize.plural}',
            ),
            Padding(
              padding: MinimalInsets.horizontal16Vertical8,
              child: controls(inFull: false),
            ),
            Padding(
              padding: MinimalInsets.horizontal16Vertical8,
              child: SizedBox(height: chartHeight, child: panel()),
            ),
          ],
        );
        final tpo = _TpoSection(
          state: state,
          height: wide ? chartHeight : null,
        );

        final page = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(padding: MinimalInsets.screen, child: _Summary(state)),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: candles),
                  Expanded(flex: 2, child: tpo),
                ],
              )
            else ...[
              candles,
              tpo,
            ],
            const MinimalGap(MinimalSpacing.s24),
          ],
        );
        return PopScope(
          // Back leaves full screen before it leaves the page.
          canPop: !isFull.value,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) setFull(false);
          },
          child: OverlayPortal(
            controller: full,
            overlayChildBuilder: (context) => _FullScreen(
              title: '$symbol · $title',
              controls: controls(inFull: true),
              onClose: () => setFull(false),
              child: panel(square: true),
            ),
            child: page,
          ),
        );
      },
    );
  }
}

/// Beside the footprint or cumulative delta [c] in the legend: which candles
/// it is made from, or why there is nothing to see.
String _flowNote(
  IndicatorConfig c,
  StockChartLoaded state,
  BarSize size,
  Map<BarSize, List<PriceBar>> lower,
) {
  if (c.kind == IndicatorKind.footprint && size == BarSize.line) {
    return 'needs candles, not the Time line';
  }
  final from = lowerSizeFor(size, state.market, c.lower);
  if (from == null) {
    return state.market.intraday
        ? 'needs a longer timeframe'
        : 'needs weekly or longer candles';
  }
  final candles = '${from.adjective.toLowerCase()} candles';
  if (lower.containsKey(from)) return 'from $candles';
  return state.intraday[from] is IntradayFailed
      ? "couldn't load the $candles"
      : 'loading $candles…';
}

/// The candle chart filling the window; Escape closes it.
class _FullScreen extends StatelessWidget {
  const _FullScreen({
    required this.title,
    required this.controls,
    required this.onClose,
    required this.child,
  });

  final String title;
  final Widget controls;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    return Positioned.fill(
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
        child: Focus(
          autofocus: true,
          child: ColoredBox(
            color: t.background,
            child: SafeArea(
              child: Padding(
                padding: MinimalInsets.screen,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: MinimalSpacing.s16,
                      runSpacing: MinimalSpacing.s8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(title, style: t.text.label),
                        controls,
                      ],
                    ),
                    const MinimalGap(MinimalSpacing.s12),
                    Expanded(child: child),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.state);

  final StockChartLoaded state;

  @override
  Widget build(BuildContext context) {
    final StockChartLoaded(:bars, :profile, :market, lastDay: last) = state;
    final prev = bars.length > 1 ? bars[bars.length - 2] : null;
    final change = prev == null ? null : last.close - prev.close;
    String? pct;
    if (change != null && prev!.close > Decimal.zero) {
      // Display-only ratio.
      final p = change.toDouble() / prev.close.toDouble() * 100;
      pct = '${p >= 0 ? '+' : ''}${p.toStringAsFixed(2)}%';
    }
    return MinimalStatRow(
      children: [
        MinimalStat(
          label: market == ChartMarket.crypto
              // Today's bar is still trading.
              ? 'Last price'
              : 'Close ${chartDay(last.day)}',
          value: _price(market, last.close),
        ),
        MinimalStat(
          label: 'Day change',
          value: change == null
              ? '—'
              : '${change >= Decimal.zero ? '+' : ''}${_price(market, change)}',
          delta: pct,
          deltaUp: change == null || change >= Decimal.zero,
        ),
        if (profile case final p?)
          MinimalStat(
            label: 'POC ${chartMonth(p.month)}',
            value: _price(market, p.pocPrice),
          ),
      ],
    );
  }
}

class _TpoSection extends HookWidget {
  const _TpoSection({required this.state, this.height});

  final StockChartLoaded state;

  /// Fixed chart height on wide windows; null lets rows set it.
  final double? height;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final months = state.months;
    final at = months.indexOf(state.month);
    final profile = state.profile;
    final cubit = context.read<StockChartCubit>();
    // The same widget until the profile changes, so a live price doesn't
    // draw its hundreds of letters again.
    final panel = useMemoized(
      () => profile == null ? null : TpoPanel(profile: profile),
      [profile],
    );
    final note = profile == null
        ? null
        : 'POC ${_price(state.market, profile.pocPrice)} · value area '
              '${_price(state.market, profile.valueAreaLowPrice)}–'
              '${_price(state.market, profile.valueAreaHighPrice)} · '
              '${profile.days.length} trading days, '
              'A = ${chartDay(profile.days.first.day)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MinimalSectionHeader('Monthly TPO'),
        Padding(
          padding: MinimalInsets.horizontal16Vertical8,
          child: Row(
            children: [
              MinimalIconButton(
                LucideIcons.chevronLeft,
                label: 'Earlier month',
                onPressed: at < months.length - 1
                    ? () => cubit.selectMonth(months[at + 1])
                    : null,
              ),
              Expanded(
                child: Text(
                  chartMonth(state.month),
                  textAlign: TextAlign.center,
                  style: t.text.label,
                ),
              ),
              MinimalIconButton(
                LucideIcons.chevronRight,
                label: 'Later month',
                onPressed: at > 0
                    ? () => cubit.selectMonth(months[at - 1])
                    : null,
              ),
            ],
          ),
        ),
        if (profile == null)
          const MinimalEmptyState(
            icon: LucideIcons.chartColumn,
            title: 'No trading days this month',
          )
        else ...[
          Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: SizedBox(
              height: height == null ? null : math.max(0, height! - 40),
              child: panel,
            ),
          ),
          Padding(
            padding: MinimalInsets.horizontal16Vertical8,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ChartLegend([
                  ('Point of control', t.foreground),
                  ('Value area (70%)', t.muted),
                ]),
                if (note != null) ...[
                  const MinimalGap(MinimalSpacing.s4),
                  Text(
                    note,
                    style: t.text.caption.copyWith(color: t.mutedForeground),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
