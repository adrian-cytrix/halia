import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/stock_transaction.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/repositories/stock_repository.dart';
import 'package:halia/injection.dart';
import 'package:halia/presentation/bloc/stocks/stock_chart_cubit.dart';
import 'package:halia/presentation/bloc/stocks/stocks_state.dart';
import 'package:halia/presentation/icons.dart';
import 'package:halia/presentation/widgets/stock_charts.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/sample_bars.dart';
import 'harness.dart';

class _MockStockRepository extends Mock implements StockRepository {}

void main() {
  setUpAll(Harness.registerFallbacks);
  late _MockStockRepository repo;

  setUp(() {
    repo = _MockStockRepository();
    getIt.registerFactory<StockChartCubit>(() => StockChartCubit(repo));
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

    // The month's TPO is drawn over the candles until switched off.
    CandlestickPanel panel() =>
        tester.widget<CandlestickPanel>(find.byType(CandlestickPanel));
    expect(panel().overlay?.month, DateTime(2026, 12));
    await tester.tap(find.text('TPO').first);
    await tester.pumpAndSettle();
    expect(panel().overlay, isNull);
    for (final name in ['MA', 'EMA', 'BB', 'Ichimoku', 'Vol']) {
      await tester.tap(find.text(name).first);
      await tester.pumpAndSettle();
    }
    expect(panel().indicators, {
      ChartIndicator.ma,
      ChartIndicator.ema,
      ChartIndicator.bb,
      ChartIndicator.ichimoku,
      ChartIndicator.volume,
    });
    expect(find.text('Kijun 26'), findsOneWidget);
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
}
