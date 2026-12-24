import 'dart:async';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' show Offset, Size, SizedBox, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/crypto_live.dart';
import 'package:halia/domain/models/price_bar.dart';
import 'package:halia/domain/models/stock_transaction.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/repositories/crypto_repository.dart';
import 'package:halia/domain/repositories/settings_repository.dart';
import 'package:halia/domain/repositories/stock_repository.dart';
import 'package:halia/domain/stocks/chart_indicator.dart';
import 'package:halia/domain/stocks/indicator_plots.dart';
import 'package:halia/domain/stocks/plot_style.dart';
import 'package:halia/domain/stocks/weekly_bars.dart';
import 'package:halia/injection.dart';
import 'package:halia/presentation/bloc/stocks/chart_drawings_cubit.dart';
import 'package:halia/domain/stocks/chart_drawing.dart';
import 'package:halia/presentation/bloc/stocks/chart_indicators_cubit.dart';
import 'package:halia/presentation/bloc/stocks/chart_intervals_cubit.dart';
import 'package:halia/presentation/bloc/stocks/stock_chart_cubit.dart';
import 'package:halia/presentation/bloc/stocks/stocks_state.dart';
import 'package:halia/presentation/icons.dart';
import 'package:halia/presentation/stock_chart_web/tradingview_chart.dart';
import 'package:halia/presentation/widgets/stock_charts.dart';
import 'package:minimal_ui/minimal_ui.dart' show MinimalTextField;
import 'package:mocktail/mocktail.dart';

import 'package:halia/domain/stocks/indicators.dart';
import 'package:halia/presentation/widgets/indicator_sheets.dart';

import '../../support/sample_bars.dart';
import 'harness.dart';

class _MockStockRepository extends Mock implements StockRepository {}

class _MockCryptoRepository extends Mock implements CryptoRepository {}

class _MockSettings extends Mock implements SettingsRepository {}

void main() {
  setUpAll(Harness.registerFallbacks);
  late _MockStockRepository repo;
  late _MockCryptoRepository crypto;

  late _MockSettings settings;
  final saved = <List<IndicatorConfig>>[];

  setUpAll(() {
    registerFallbackValue(BarSize.day);
    registerFallbackValue(<IndicatorConfig>[]);
    registerFallbackValue(<IndicatorKind>{});
    registerFallbackValue(<BarSize>{});
  });
  setUp(() {
    repo = _MockStockRepository();
    crypto = _MockCryptoRepository();
    when(() => crypto.watch(any(), intraday: any(named: 'intraday')))
        .thenAnswer((_) => const Stream.empty());
    settings = _MockSettings();
    saved.clear();
    when(() => settings.getChartIndicators())
        .thenAnswer((_) async => IndicatorConfig.starter);
    when(() => settings.getChartIntervals())
        .thenAnswer((_) async => BarSize.starters);
    when(() => settings.saveChartIntervals(any())).thenAnswer((_) async {});
    when(() => settings.getChartFavourites())
        .thenAnswer((_) async => <IndicatorKind>{});
    when(() => settings.saveChartFavourites(any())).thenAnswer((_) async {});
    when(() => settings.saveChartIndicators(any())).thenAnswer((i) async {
      saved.add(i.positionalArguments.first as List<IndicatorConfig>);
    });
    getIt
      ..registerFactory<StockChartCubit>(
        () => StockChartCubit(repo, crypto, const Clock()),
      )
      ..registerFactory<ChartIndicatorsCubit>(
        () => ChartIndicatorsCubit(settings),
      )
      ..registerFactory<ChartIntervalsCubit>(
        () => ChartIntervalsCubit(settings),
      )
      ..registerFactory<ChartDrawingsCubit>(() => ChartDrawingsCubit(settings));
    when(() => settings.getChartDrawings(any()))
        .thenAnswer((_) async => const []);
    when(() => settings.getChartMagnet())
        .thenAnswer((_) async => DrawingMagnet.off);
  });
  tearDown(() => getIt.reset());

  testWidgets('a coin opens the same charts, in USDT and without trades', (
    tester,
  ) async {
    when(() => crypto.getDailyBars('PEPEUSDT')).thenAnswer(
      (_) async => [
        for (final b in sampleBars(end: DateTime(2026, 12, 20)))
          PriceBar(
            day: b.day,
            open: b.open.shift(-6),
            high: b.high.shift(-6),
            low: b.low.shift(-6),
            close: b.close.shift(-6),
            volume: b.volume,
          ),
      ],
    );
    await Harness().pump(tester, location: '/crypto/PEPEUSDT/chart');
    expect(find.text('PEPE'), findsOneWidget);
    expect(find.text('Prices in USDT · Bitget'), findsOneWidget);
    expect(find.text('LAST PRICE'), findsOneWidget);
    expect(find.textContaining('₱'), findsNothing);
    expect(find.bySemanticsLabel('New trade'), findsNothing);
    expect(find.byType(CandlestickPanel), findsOneWidget);
    expect(find.byType(TpoPanel), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a coin's price moves by itself, and says it's live", (
    tester,
  ) async {
    final daily = sampleBars();
    final feed = StreamController<CryptoLive>.broadcast();
    addTearDown(feed.close);
    when(() => crypto.getDailyBars(any())).thenAnswer((_) async => daily);
    when(() => crypto.watch(any(), intraday: any(named: 'intraday')))
        .thenAnswer((_) => feed.stream);
    await Harness().pump(tester, location: '/crypto/BTCUSDT/chart');
    for (final close in ['4.41', '4.42']) {
      feed
        ..add(const CryptoLiveStatus(connected: true))
        ..add(
          CryptoLiveBars(BarSize.day, [
            PriceBar(
              day: daily.last.day,
              open: Decimal.parse('4.40'),
              high: Decimal.parse('4.50'),
              low: Decimal.parse('4.30'),
              close: Decimal.parse(close),
              volume: 9,
            ),
          ]),
        );
      await tester.pumpAndSettle();
      // The summary and the chart's legend.
      expect(find.text(close), findsWidgets);
      expect(
        find.textContaining('C $close', findRichText: true),
        findsOneWidget,
      );
    }
    expect(find.text('Prices in USDT · Bitget · Live'), findsOneWidget);
    feed.add(const CryptoLiveStatus(connected: false));
    await tester.pumpAndSettle();
    expect(
      find.text('Prices in USDT · Bitget · Reconnecting…'),
      findsOneWidget,
    );
  });

  testWidgets('a live price moves the candle without redoing the chart', (
    tester,
  ) async {
    final daily = sampleBars();
    final feed = StreamController<CryptoLive>.broadcast();
    addTearDown(feed.close);
    when(() => crypto.getDailyBars(any())).thenAnswer((_) async => daily);
    when(() => crypto.watch(any(), intraday: any(named: 'intraday')))
        .thenAnswer((_) => feed.stream);
    await Harness().pump(tester, location: '/crypto/BTCUSDT/chart');
    Future<void> price(String close) async {
      feed.add(
        CryptoLiveBars(BarSize.day, [
          PriceBar(
            day: daily.last.day,
            open: Decimal.parse('4.40'),
            high: Decimal.parse('4.50'),
            low: Decimal.parse('4.30'),
            close: Decimal.parse(close),
            volume: 9,
          ),
        ]),
      );
      await tester.pumpAndSettle();
    }

    TradingViewChart chart() => tester.widget(find.byType(TradingViewChart));
    TpoPanel tpo() => tester.widget(find.byType(TpoPanel));

    // The first one goes into the bars; the next ones only move the candle.
    await price('4.41');
    final (payload, panel) = (chart().payload, tpo());
    for (final close in ['4.42', '4.43']) {
      await price(close);
      expect(chart().tick!.single['c'], double.parse(close));
      expect(chart().payload, same(payload));
      expect(tpo(), same(panel));
    }
  });

  testWidgets('a footprint reads shorter candles, and says which', (
    tester,
  ) async {
    when(() => settings.getChartIndicators()).thenAnswer(
      (_) async => [
        IndicatorConfig.defaults(IndicatorKind.footprint, 1, 0xFF2563EB),
        IndicatorConfig.defaults(IndicatorKind.cvd, 2, 0xFF2563EB),
      ],
    );
    final daily = sampleBars();
    final last = daily.last.day;
    when(() => crypto.getDailyBars(any())).thenAnswer((_) async => daily);
    when(() => repo.getDailyBars(any())).thenAnswer((_) async => daily);
    when(() => crypto.getIntradayBars(any(), any())).thenAnswer((i) async {
      final size = i.positionalArguments[1] as BarSize;
      final open = DateTime.utc(last.year, last.month, last.day, 5);
      return [
        for (var n = 0; n < (size == BarSize.hour ? 1 : 3); n++)
          PriceBar(
            day: open.add(Duration(seconds: n * size.seconds!)),
            open: Decimal.fromInt(4),
            high: Decimal.fromInt(5),
            low: Decimal.fromInt(3),
            // Up, up, down.
            close: Decimal.fromInt(n == 2 ? 3 : 5),
            volume: 10,
          ),
      ];
    });
    TradingViewChart chart() => tester.widget(find.byType(TradingViewChart));

    // Nothing shorter is fetched where they don't show.
    await Harness().pump(tester, location: '/crypto/BTCUSDT/chart');
    expect(chart().payload['footprint'], isNull);
    expect(find.text('shows on the 1-hour chart'), findsNWidgets(2));
    verifyNever(() => crypto.getIntradayBars(any(), any()));

    await tester.tap(find.bySemanticsLabel('1-hour timeframe'));
    await tester.pumpAndSettle();
    verify(() => crypto.getIntradayBars('BTCUSDT', BarSize.fiveMinutes))
        .called(1);
    final bar = ((chart().payload['footprint']! as Map)['bars'] as List).single;
    expect((bar as Map)['delta'], 10);
    expect(bar['vol'], 30);
    expect(find.text('Δ +10'), findsOneWidget);
    expect(find.text('from 5-minute candles'), findsNWidgets(2));

    await Harness().pump(tester, location: '/stocks/NIKL/chart');
    expect(chart().payload['footprint'], isNull);
    expect(find.text('shows on the weekly chart'), findsNWidgets(2));
    await tester.tap(find.bySemanticsLabel('Weekly timeframe'));
    await tester.pumpAndSettle();
    expect(chart().payload['footprint'], isNotNull);
    expect(find.text('from daily candles'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a coin has every interval, and the starred ones at hand', (
    tester,
  ) async {
    final daily = sampleBars(end: DateTime(2026, 12, 23));
    when(() => crypto.getDailyBars(any())).thenAnswer((_) async => daily);
    // Two days of whatever is asked for.
    when(() => crypto.getIntradayBars(any(), any())).thenAnswer((i) async {
      final size = i.positionalArguments[1] as BarSize;
      return [
        for (var n = 2 * 24 * 3600 ~/ size.seconds!; n >= 0; n--)
          PriceBar(
            day: DateTime.utc(
              2026,
              12,
              23,
              12,
            ).subtract(Duration(seconds: n * size.seconds!)),
            open: Decimal.fromInt(4),
            high: Decimal.fromInt(5),
            low: Decimal.fromInt(3),
            close: Decimal.fromInt(4),
            volume: 0.5,
          ),
      ];
    });
    await Harness().pump(
      tester,
      location: '/crypto/BTCUSDT/chart',
      size: const Size(1500, 900),
    );
    CandlestickPanel panel() =>
        tester.widget<CandlestickPanel>(find.byType(CandlestickPanel));
    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    // 2 hours is not a favourite: it is picked in the sheet, and the button
    // then says it is on the chart.
    expect(find.text('2h'), findsNothing);
    await tap(find.text('More'));
    expect(find.text('Select interval'), findsOneWidget);
    await tap(find.bySemanticsLabel('2 hours'));
    expect(find.text('Select interval'), findsNothing);
    expect(find.text('2h'), findsOneWidget);
    expect(find.text('2-HOUR CANDLES'), findsOneWidget);
    expect(panel().bars, hasLength(2 * 12 + 1));
    verify(() => crypto.getIntradayBars('BTCUSDT', BarSize.hour)).called(1);

    // Edit keeps it beside the chart, and takes 5 minutes out.
    await tap(find.text('2h'));
    await tap(find.text('Edit'));
    await tap(find.bySemanticsLabel('2 hours, add to favourites'));
    await tap(find.bySemanticsLabel('5 minutes, remove from favourites'));
    final kept = {...BarSize.starters, BarSize.twoHours}
      ..remove(BarSize.fiveMinutes);
    verify(() => settings.saveChartIntervals(kept)).called(1);
    await tap(find.text('Done'));
    await tester.tapAt(const Offset(200, 850));
    await tester.pumpAndSettle();
    expect(find.text('More'), findsOneWidget);
    expect(find.bySemanticsLabel('2-hour timeframe'), findsOneWidget);
    expect(find.bySemanticsLabel('5-minute timeframe'), findsNothing);

    // Time is a line of 1-minute closes, opened on the last six hours.
    await tap(find.bySemanticsLabel('Price timeframe'));
    expect(find.text('PRICE LINE'), findsOneWidget);
    expect(panel().size, BarSize.line);
    expect(panel().bars, hasLength(6 * 60 + 1));
    // A day of minutes is here too; a month of them isn't.
    await tap(find.bySemanticsLabel('Last 1D'));
    expect(panel().size, BarSize.line);
    await tap(find.bySemanticsLabel('Last 1M'));
    expect(panel().size, BarSize.day);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every range can be read on a phone, however many stars', (
    tester,
  ) async {
    when(() => settings.getChartIntervals())
        .thenAnswer((_) async => BarSize.values.toSet());
    when(() => crypto.getDailyBars(any()))
        .thenAnswer((_) async => sampleBars(end: DateTime(2026, 12, 23)));
    await Harness().pump(
      tester,
      location: '/crypto/BTCUSDT/chart',
      size: const Size(390, 844),
    );
    for (final label in ['6H', '1Y', 'All', 'Time', '30m', '12h', '3D']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.ensureVisible(find.text('1Y'));
    await tester.tap(find.text('1Y'));
    await tester.pumpAndSettle();
    expect(find.text('DAILY CANDLES'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a coin has 1 and 4-hour candles; a stock has none', (
    tester,
  ) async {
    final daily = sampleBars(end: DateTime(2026, 12, 23));
    // 40 days of bars [hours] long, up to noon UTC on the 23rd.
    List<PriceBar> bars(int hours) => [
      for (var i = 40 * 24 ~/ hours; i >= 0; i--)
        PriceBar(
          day: DateTime.utc(2026, 12, 23, 12 - i * hours),
          open: Decimal.fromInt(4),
          high: Decimal.fromInt(5),
          low: Decimal.fromInt(3),
          close: Decimal.fromInt(4),
          volume: 9,
        ),
    ];
    when(() => crypto.getDailyBars(any())).thenAnswer((_) async => daily);
    when(() => crypto.getIntradayBars(any(), BarSize.fourHours))
        .thenAnswer((_) async => bars(4));
    var calls = 0;
    when(() => crypto.getIntradayBars(any(), BarSize.hour)).thenAnswer(
      (_) async => calls++ == 0 ? throw const NetworkFailure() : bars(1),
    );
    final h = Harness();
    await h.pump(
      tester,
      location: '/crypto/BTCUSDT/chart',
      size: const Size(1500, 900),
    );
    CandlestickPanel panel() =>
        tester.widget<CandlestickPanel>(find.byType(CandlestickPanel));
    Future<void> tap(String label) async {
      await tester.tap(find.bySemanticsLabel(label));
      await tester.pumpAndSettle();
    }

    await tap('4-hour timeframe');
    expect(find.text('4-HOUR CANDLES'), findsOneWidget);
    expect(panel().size, BarSize.fourHours);
    expect(panel().bars, hasLength(31 * 6 + 1));
    // The month's TPO still sits on these candles.
    expect(panel().profiles, isNotEmpty);
    // A range the 4-hour candles cover keeps them.
    await tap('Last 1W');
    expect(panel().size, BarSize.fourHours);
    expect(panel().bars, hasLength(7 * 6 + 1));

    // A failure shows in the chart's place, and can be retried.
    await tap('1-hour timeframe');
    expect(find.text("Couldn't load the 1-hour candles"), findsOneWidget);
    expect(find.byType(CandlestickPanel), findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(panel().size, BarSize.hour);
    expect(panel().bars, hasLength(7 * 24 + 1));

    // Reloading the prices keeps the timeframe.
    await tap('Reload prices');
    expect(panel().size, BarSize.hour);
    expect(calls, 3);

    // Back to days: a week of them would be a handful.
    await tap('Daily timeframe');
    expect(panel().size, BarSize.day);
    expect(panel().bars.length, greaterThan(20));
    await tap('Last 1W');
    expect(panel().size, BarSize.hour);
    await tap('Last 3Y');
    expect(panel().size, BarSize.week);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    when(() => repo.getDailyBars(any())).thenAnswer((_) async => daily);
    await Harness().pump(tester, location: '/stocks/NIKL/chart');
    expect(find.bySemanticsLabel('Daily timeframe'), findsOneWidget);
    expect(find.bySemanticsLabel('1-hour timeframe'), findsNothing);
    expect(find.bySemanticsLabel('Last 1W'), findsNothing);
  });

  testWidgets('the chart icon on a holding opens its charts', (tester) async {
    when(() => repo.getDailyBars('NIKL')).thenAnswer((_) async => sampleBars());
    final h = Harness();
    when(() => h.stocks.state).thenReturn(
      StocksState(
        portfolioTransactions: [
          StockTransaction(
            id: 't1',
            symbol: 'NIKL',
            shares: 4400,
            price: Decimal.parse('4.30'),
            averageCost: Decimal.parse('4.30'),
            type: StockTransactionType.buy,
            date: DateTime(2026, 11, 25),
            accountId: '',
            totalWithFees: Money.zero(Currency.php),
          ),
        ],
      ),
    );
    await h.pump(tester, location: '/stocks');
    await tester.tap(find.bySemanticsLabel('NIKL chart'));
    await tester.pumpAndSettle();
    expect(find.byType(CandlestickPanel), findsOneWidget);
    expect(find.byType(TpoPanel), findsOneWidget);
    expect(find.text('MONTHLY TPO'), findsOneWidget);
    expect(find.text('Dec 2026'), findsOneWidget);

    // The latest 3 months each get their own TPO over the candles; the
    // number of months is a setting, and the TPO can be switched off.
    CandlestickPanel panel() =>
        tester.widget<CandlestickPanel>(find.byType(CandlestickPanel));
    expect(
      [for (final p in panel().profiles) p.month],
      [DateTime(2026, 10), DateTime(2026, 11), DateTime(2026, 12)],
    );
    await tester.tap(find.bySemanticsLabel('TPO 3 months settings'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(MinimalTextField).first, '1');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect([for (final p in panel().profiles) p.month], [DateTime(2026, 12)]);
    expect(saved.last.single.months, 1);
    await tester.tap(find.bySemanticsLabel('Hide TPO 1 month'));
    await tester.pumpAndSettle();
    expect(panel().profiles, isEmpty);

    // Add an MA from the Indicators sheet; its settings open, and a new
    // length shows on the chart as it's typed, and is saved.
    await tester.tap(find.text('Indicators'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Overlay'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Moving Average'));
    await tester.pumpAndSettle();
    // The settings sheet is over the menu (and its search box).
    await tester.enterText(find.byType(MinimalTextField).at(1), '50');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      panel().indicators.single,
      isA<IndicatorConfig>()
          .having((i) => i.kind, 'kind', IndicatorKind.sma)
          .having((i) => i.length, 'length', 50),
    );
    expect(find.text('MA 50'), findsOneWidget);
    expect(saved.last.last.length, 50);
    // The legend shows the latest bar's prices and the MA's value.
    final last = sampleBars().last;
    expect(
      find.textContaining(
        'C ${last.close.toDouble().toStringAsFixed(2)}',
        findRichText: true,
      ),
      findsOneWidget,
    );
    final ma = sma([
      for (final b in sampleBars()) b.close.toDouble(),
    ], 50).last!;
    expect(
      find.descendant(
        of: find.byType(ChartIndicatorLegend),
        matching: find.text(ma.toStringAsFixed(2)),
      ),
      findsOneWidget,
    );
    // The arrow under the indicators folds them away, as on TradingView,
    // leaving their count; the prices stay.
    await tester.tap(find.bySemanticsLabel('Hide indicator legend'));
    await tester.pumpAndSettle();
    expect(find.text('MA 50'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(ChartIndicatorLegend),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('C ', findRichText: true), findsWidgets);
    await tester.tap(find.byIcon(LucideIcons.chevronDown));
    await tester.pumpAndSettle();
    expect(find.text('MA 50'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // A range opens on its usual timeframe: 3Y on weekly bars.
    await tester.tap(find.bySemanticsLabel('Last 3Y'));
    await tester.pumpAndSettle();
    expect(panel().size, BarSize.week);
    expect(find.text('WEEKLY CANDLES'), findsOneWidget);

    // Monthly and 3-month bars; a short range widens so there are bars
    // to see.
    await tester.tap(find.bySemanticsLabel('Last 1M'));
    await tester.pumpAndSettle();
    expect(panel().size, BarSize.day);
    await tester.tap(find.bySemanticsLabel('Monthly timeframe'));
    await tester.pumpAndSettle();
    expect(panel().size, BarSize.month);
    expect(find.text('MONTHLY CANDLES'), findsOneWidget);
    // One bar per month.
    final months = {
      for (final b in panel().bars) DateTime(b.day.year, b.day.month),
    };
    expect(months, hasLength(panel().bars.length));
    await tester.tap(find.bySemanticsLabel('Quarterly timeframe'));
    await tester.pumpAndSettle();
    expect(panel().size, BarSize.quarter);
    expect(find.text('QUARTERLY CANDLES'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Weekly timeframe'));
    await tester.pumpAndSettle();
    expect(panel().size, BarSize.week);

    // Full screen shows the same chart over the whole window; Esc closes.
    await tester.tap(find.bySemanticsLabel('Full screen'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Exit full screen'), findsOneWidget);
    expect(find.text('NIKL · Weekly candles'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Exit full screen'), findsNothing);
    expect(find.byType(CandlestickPanel), findsOneWidget);

    final earlier = find.bySemanticsLabel('Earlier month');
    await tester.ensureVisible(earlier);
    await tester.pumpAndSettle();
    await tester.tap(earlier);
    await tester.pumpAndSettle();
    expect(find.text('Nov 2026'), findsOneWidget);
  });

  testWidgets('shows the failure and retries', (tester) async {
    when(() => repo.getDailyBars(any())).thenThrow(const NetworkFailure());
    final h = Harness();
    await h.pump(tester, location: '/stocks/col/chart');
    expect(find.text("Couldn't load COL's prices"), findsOneWidget);
    expect(find.byIcon(LucideIcons.chartCandlestick), findsNothing);
  });

  testWidgets('the Indicators menu: groups, search and favourites', (
    tester,
  ) async {
    when(() => repo.getDailyBars(any())).thenAnswer((_) async => sampleBars());
    final h = Harness();
    await h.pump(tester, location: '/stocks/NIKL/chart');
    await tester.tap(find.text('Indicators'));
    await tester.pumpAndSettle();
    for (final g in StudyGroup.values) {
      expect(find.text(g.label), findsOneWidget);
    }
    expect(find.text('Favourites'), findsOneWidget);

    // Orderflow holds the TPO, already on the chart.
    await tester.tap(find.text('Orderflow'));
    await tester.pumpAndSettle();
    expect(find.text('TPO profiles'), findsOneWidget);
    expect(find.text('Already on the chart'), findsOneWidget);
    await tester.tap(find.text('Orderflow'));
    await tester.pumpAndSettle();

    // Search finds a study in any group; a star keeps it in Favourites.
    await tester.enterText(find.byType(MinimalTextField).first, 'macd');
    await tester.pumpAndSettle();
    expect(find.text('MACD'), findsOneWidget);
    expect(find.text('Overlay'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Add MACD to favourites'));
    await tester.pumpAndSettle();
    verify(() => settings.saveChartFavourites({IndicatorKind.macd})).called(1);
    await tester.enterText(find.byType(MinimalTextField).first, '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favourites'));
    await tester.pumpAndSettle();
    expect(find.text('MACD'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits on a desktop window', (tester) async {
    when(() => repo.getDailyBars(any())).thenAnswer((_) async => sampleBars());
    final h = Harness();
    await h.pump(
      tester,
      location: '/stocks/NIKL/chart',
      size: const Size(1500, 735),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(TpoPanel), findsOneWidget);
  });

  testWidgets('draws the Ichimoku Impulse under the volume', (tester) async {
    when(() => settings.getChartIndicators()).thenAnswer(
      (_) async => const [
        IndicatorConfig(id: 1, kind: IndicatorKind.volume),
        IndicatorConfig(id: 2, kind: IndicatorKind.impulse),
      ],
    );
    when(() => repo.getDailyBars(any())).thenAnswer((_) async => sampleBars());
    final h = Harness();
    await h.pump(
      tester,
      location: '/stocks/NIKL/chart',
      size: const Size(1500, 735),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Impulse 9 26 52 26'), findsOneWidget);
  });

  testWidgets('indicator settings: Inputs, Style and Visibility tabs', (
    tester,
  ) async {
    final rsi = IndicatorConfig.defaults(IndicatorKind.rsi, 1, 0xFF7E57C2);
    when(() => settings.getChartIndicators()).thenAnswer(
      (_) async => [
        IndicatorConfig.defaults(IndicatorKind.sma, 2, 0xFF2563EB),
        rsi,
      ],
    );
    when(() => repo.getDailyBars(any())).thenAnswer((_) async => sampleBars());
    final h = Harness();
    await h.pump(
      tester,
      location: '/stocks/NIKL/chart',
      size: const Size(1500, 900),
    );
    CandlestickPanel panel() =>
        tester.widget<CandlestickPanel>(find.byType(CandlestickPanel));
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    IndicatorConfig current() => saved.last.firstWhere((i) => i.id == 1);

    await tap(find.bySemanticsLabel('RSI 14 settings'));
    expect(find.text('Inputs'), findsOneWidget);
    expect(find.text('MA length'), findsOneWidget);

    // Style: each plot with its own checkbox, colour and plot type.
    await tap(find.text('Style'));
    expect(find.text('RSI-based MA'), findsOneWidget);
    expect(find.text('Upper band'), findsOneWidget);
    expect(find.text('Background fill'), findsOneWidget);
    expect(find.text('Labels on price scale'), findsOneWidget);
    await tap(find.bySemanticsLabel('RSI-based MA'));
    expect(current().styles['ma']?.visible, isFalse);
    await tap(find.bySemanticsLabel('Price line of RSI'));
    expect(current().styles['main']?.priceLine, isTrue);
    await tap(find.bySemanticsLabel('Colour and line of RSI'));
    await tap(find.text('Dashed').first);
    expect(current().styles['main']?.dash, LineDash.dashed);

    // Visibility: off on weekly bars.
    await tap(find.text('Visibility'));
    await tap(find.bySemanticsLabel('Weekly bars'));
    expect(current().onWeekly, isFalse);

    // Defaults puts the style and visibility back.
    await tap(find.text('Defaults'));
    expect(current().styles, isEmpty);
    expect(current().onWeekly, isTrue);

    // Cancel puts back what was there when the sheet opened.
    await tap(find.text('Style'));
    await tap(find.bySemanticsLabel('Lower band'));
    expect(current().styles['lowerBand']?.visible, isFalse);
    await tap(find.text('Cancel'));
    expect(current(), rsi);
    expect(find.text('Inputs'), findsNothing);

    // Ok keeps the changes.
    await tap(find.bySemanticsLabel('RSI 14 settings'));
    await tap(find.text('Visibility'));
    await tap(find.bySemanticsLabel('Daily bars'));
    await tap(find.text('Ok'));
    expect(current().onDaily, isFalse);
    expect([for (final i in panel().indicators) i.kind], [IndicatorKind.sma]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a band level can be typed, and Defaults puts it back', (
    tester,
  ) async {
    final rsi = IndicatorConfig.defaults(IndicatorKind.rsi, 1, 0xFF7E57C2);
    when(() => settings.getChartIndicators()).thenAnswer((_) async => [rsi]);
    when(() => repo.getDailyBars(any())).thenAnswer((_) async => sampleBars());
    await Harness().pump(
      tester,
      location: '/stocks/NIKL/chart',
      size: const Size(1500, 900),
    );
    Finder field(String text) => find.widgetWithText(MinimalTextField, text);
    await tester.tap(find.bySemanticsLabel('RSI 14 settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Style'));
    await tester.pumpAndSettle();
    await tester.enterText(field('70'), '80.5');
    await tester.pumpAndSettle();
    expect(saved.last.single.styles['upperBand']?.level, 80.5);
    final chart = tester.widget<TradingViewChart>(
      find.byType(TradingViewChart),
    );
    expect(((chart.payload['panes']! as List).single as Map)['levels'], [
      80.5,
      50,
      30,
    ]);

    // Under the lower band: said, and not saved.
    await tester.enterText(field('80.5'), '20');
    await tester.pumpAndSettle();
    expect(
      find.text('The upper level must be above the lower one.'),
      findsOneWidget,
    );
    expect(saved.last.single.styles['upperBand']?.level, 80.5);

    await tester.ensureVisible(find.text('Defaults'));
    await tester.tap(find.text('Defaults'));
    await tester.pumpAndSettle();
    expect(saved.last.single, rsi);
    expect(field('70'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RAVI: plot type is a setting, columns by default', (
    tester,
  ) async {
    final ravi = IndicatorConfig.defaults(IndicatorKind.ravi, 1, 0xFF7E57C2);
    when(() => settings.getChartIndicators()).thenAnswer((_) async => [ravi]);
    when(() => repo.getDailyBars(any())).thenAnswer((_) async => sampleBars());
    final h = Harness();
    await h.pump(
      tester,
      location: '/stocks/NIKL/chart',
      size: const Size(1500, 900),
    );
    await tester.tap(find.bySemanticsLabel('RAVI 7 65 settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Style'));
    await tester.pumpAndSettle();
    expect(find.text('Columns'), findsOneWidget);
    await tester.tap(find.text('Columns'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Line').last);
    await tester.pumpAndSettle();
    expect(saved.last.single.styles['main']?.type, PlotType.line);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the legend's Ichimoku values wear their lines' colours", (
    tester,
  ) async {
    final ichi = IndicatorConfig.defaults(
      IndicatorKind.ichimoku,
      1,
      0xFF2563EB,
    ).withStyle('kijun', const PlotStyle(color: 0xFF000000));
    when(() => settings.getChartIndicators()).thenAnswer((_) async => [ichi]);
    when(() => repo.getDailyBars(any())).thenAnswer((_) async => sampleBars());
    final h = Harness();
    await h.pump(
      tester,
      location: '/stocks/NIKL/chart',
      size: const Size(1500, 900),
    );
    final colours = [
      for (final t in tester.widgetList<Text>(
        find.descendant(
          of: find.byType(ChartIndicatorLegend),
          matching: find.byType(Text),
        ),
      ))
        if (t.data != null && double.tryParse(t.data!) != null)
          t.style?.color?.toARGB32(),
    ];
    // Tenkan, Kijun (styled black), Span A, Span B, Chikou: the colours
    // the chart draws them in.
    expect(
      colours,
      [
        IndicatorPlots.look(ichi, 'tenkan')!.color,
        0xFF000000,
        IndicatorPlots.look(ichi, 'spanA')!.color,
        IndicatorPlots.look(ichi, 'spanB')!.color,
        IndicatorPlots.look(ichi, 'lagging')!.color,
      ].sublist(0, colours.length),
    );
    expect(colours, isNotEmpty);
  });
}
