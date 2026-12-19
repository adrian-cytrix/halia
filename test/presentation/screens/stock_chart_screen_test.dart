import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/stock_transaction.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/repositories/settings_repository.dart';
import 'package:halia/domain/repositories/stock_repository.dart';
import 'package:halia/domain/stocks/chart_indicator.dart';
import 'package:halia/injection.dart';
import 'package:halia/presentation/bloc/stocks/chart_drawings_cubit.dart';
import 'package:halia/presentation/bloc/stocks/chart_indicators_cubit.dart';
import 'package:halia/presentation/bloc/stocks/stock_chart_cubit.dart';
import 'package:halia/presentation/bloc/stocks/stocks_state.dart';
import 'package:halia/presentation/icons.dart';
import 'package:halia/presentation/widgets/stock_charts.dart';
import 'package:minimal_ui/minimal_ui.dart' show MinimalTextField;
import 'package:mocktail/mocktail.dart';

import 'package:halia/domain/stocks/indicators.dart';
import 'package:halia/presentation/widgets/indicator_sheets.dart';

import '../../support/sample_bars.dart';
import 'harness.dart';

class _MockStockRepository extends Mock implements StockRepository {}

class _MockSettings extends Mock implements SettingsRepository {}

void main() {
  setUpAll(Harness.registerFallbacks);
  late _MockStockRepository repo;

  late _MockSettings settings;
  final saved = <List<IndicatorConfig>>[];

  setUpAll(() {
    registerFallbackValue(<IndicatorConfig>[]);
    registerFallbackValue(<IndicatorKind>{});
  });
  setUp(() {
    repo = _MockStockRepository();
    settings = _MockSettings();
    saved.clear();
    when(() => settings.getChartIndicators())
        .thenAnswer((_) async => IndicatorConfig.starter);
    when(() => settings.getChartFavourites())
        .thenAnswer((_) async => <IndicatorKind>{});
    when(() => settings.saveChartFavourites(any())).thenAnswer((_) async {});
    when(() => settings.saveChartIndicators(any())).thenAnswer((i) async {
      saved.add(i.positionalArguments.first as List<IndicatorConfig>);
    });
    getIt
      ..registerFactory<StockChartCubit>(() => StockChartCubit(repo))
      ..registerFactory<ChartIndicatorsCubit>(
        () => ChartIndicatorsCubit(settings),
      )
      ..registerFactory<ChartDrawingsCubit>(() => ChartDrawingsCubit(settings));
    when(() => settings.getChartDrawings(any()))
        .thenAnswer((_) async => const []);
  });
  tearDown(() => getIt.reset());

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
    expect(tester.takeException(), isNull);

    await tester.tap(find.bySemanticsLabel('3Y, weekly bars'));
    await tester.pumpAndSettle();
    expect(panel().weekly, isTrue);
    expect(find.text('WEEKLY CANDLES'), findsOneWidget);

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
}
