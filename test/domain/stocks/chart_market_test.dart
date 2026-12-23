import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/models/price_bar.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/domain/stocks/chart_indicator.dart';
import 'package:halia/domain/stocks/chart_market.dart';
import 'package:halia/domain/stocks/market_profile.dart';
import 'package:halia/domain/stocks/weekly_bars.dart';
import 'package:halia/presentation/stock_chart_web/chart_payload.dart';

void main() {
  Decimal d(String v) => Decimal.parse(v);

  /// Monday 7 to Sunday 20 December 2026, a coin near 0.0000085.
  final bars = [
    for (var i = 0; i < 14; i++)
      PriceBar(
        day: DateTime(2026, 12, 7 + i),
        open: d('0.00000850'),
        high: d('0.00000870') + d('0.00000001') * Decimal.fromInt(i),
        low: d('0.00000840'),
        close: d('0.00000853'),
        volume: 100,
      ),
  ];

  test('a coin steps by its fourth digit at any price', () {
    expect(cryptoTickSize(d('97123.45')), d('10'));
    expect(cryptoTickSize(d('3400')), d('1'));
    expect(cryptoTickSize(d('2.5')), d('0.001'));
    expect(cryptoTickSize(d('0.00000853')), d('0.000000001'));
    expect(cryptoTickSize(Decimal.zero) > Decimal.zero, isTrue);
  });

  test('weekend days count in a coin\'s weeks but not in a stock\'s', () {
    final coin = barsOf(bars, BarSize.week, market: ChartMarket.crypto);
    expect([for (final b in coin) b.volume], [700, 700]);
    expect(coin.last.high, d('0.00000883'));
    expect([for (final b in weeklyBars(bars)) b.volume], [500, 500]);
  });

  test('a tiny price still gets a profile of many rows', () {
    final p = MarketProfile.build(
      bars,
      DateTime(2026, 12),
      market: ChartMarket.crypto,
    )!;
    expect(p.rows.length, inInclusiveRange(10, 41));
    expect(p.days, hasLength(14));
  });

  test('the chart gets the price\'s decimals and weekends ahead', () {
    Map<String, Object?> payload(ChartMarket market) => ChartPayload.build(
      history: bars,
      start: 0,
      daily: bars,
      indicators: [
        IndicatorConfig.defaults(IndicatorKind.ichimoku, 1, 0xFF000000),
      ],
      key: 'k',
      market: market,
    );
    expect(payload(ChartMarket.crypto)['decimals'], 8);
    expect(payload(ChartMarket.crypto)['tradesDaily'], isTrue);
    expect(payload(ChartMarket.pse)['decimals'], 4);
    expect(payload(ChartMarket.pse)['tradesDaily'], isFalse);
  });

  test('an oscillator of a tiny price stays within 10 decimals', () {
    final payload = ChartPayload.build(
      history: [
        for (final b in bars)
          PriceBar(
            day: b.day,
            open: b.open,
            high: b.high,
            low: b.low,
            close: d('0.0000085312'),
          ),
      ],
      start: 0,
      daily: bars,
      indicators: [IndicatorConfig.defaults(IndicatorKind.macd, 1, 0xFF000000)],
      key: 'k',
      market: ChartMarket.crypto,
    );
    expect(payload['decimals'], 10);
    expect(((payload['panes'] as List).single as Map)['decimals'], 10);
  });
}
