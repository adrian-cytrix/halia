import '../models/price_bar.dart';
import 'chart_market.dart';

/// How much time one candle covers: the chart's timeframe.
enum BarSize {
  day('1 day', 'Daily', 'days'),
  week('1 week', 'Weekly', 'weeks'),
  month('1 month', 'Monthly', 'months'),
  quarter('3 months', 'Quarterly', 'quarters');

  const BarSize(this.label, this.adjective, this.plural);

  /// "1 week", as in the timeframe picker.
  final String label;

  /// "Weekly", as in "Weekly candles".
  final String adjective;

  /// "weeks", as in "52 weeks".
  final String plural;

  /// The first day of the period [day] falls in (itself for daily bars).
  DateTime startOf(DateTime day) => switch (this) {
    BarSize.day => DateTime(day.year, day.month, day.day),
    BarSize.week => DateTime(day.year, day.month, day.day - (day.weekday - 1)),
    BarSize.month => DateTime(day.year, day.month),
    BarSize.quarter => DateTime(day.year, day.month - (day.month - 1) % 3),
  };

  /// The start of the period after the one that starts on [start].
  DateTime next(DateTime start) => switch (this) {
    BarSize.day => DateTime(start.year, start.month, start.day + 1),
    BarSize.week => DateTime(start.year, start.month, start.day + 7),
    BarSize.month => DateTime(start.year, start.month + 1),
    BarSize.quarter => DateTime(start.year, start.month + 3),
  };

  /// Daily [bars] (oldest first) at this size; see [barsOf].
  List<PriceBar> of(
    List<PriceBar> bars, {
    ChartMarket market = ChartMarket.pse,
  }) => this == BarSize.day ? bars : barsOf(bars, this, market: market);
}

/// Folds daily [bars] (oldest first) into weekly bars, Monday to Friday.
List<PriceBar> weeklyBars(List<PriceBar> bars) => barsOf(bars, BarSize.week);

/// Folds daily [bars] (oldest first) into one bar per [size] period.
///
/// Only days the market traded count: weekends are dropped (except in a
/// [market] that trades daily), and so are
/// days with no shares traded (PSE holidays) when the series carries
/// volumes. Each bar opens at its first trading day's open, closes at its
/// last trading day's close, and is dated on its first trading day.
List<PriceBar> barsOf(
  List<PriceBar> bars,
  BarSize size, {
  ChartMarket market = ChartMarket.pse,
}) {
  final hasVolume = bars.any((b) => b.volume > 0);
  final periods = <DateTime, List<PriceBar>>{};
  for (final b in bars) {
    if (!market.tradesDaily && b.day.weekday > DateTime.friday) continue;
    if (hasVolume && b.volume == 0) continue;
    (periods[size.startOf(b.day)] ??= []).add(b);
  }
  final keys = periods.keys.toList()..sort();
  return [
    for (final k in keys)
      () {
        final days = periods[k]!..sort((a, b) => a.day.compareTo(b.day));
        var high = days.first.high;
        var low = days.first.low;
        var volume = 0;
        for (final d in days) {
          if (d.high > high) high = d.high;
          if (d.low < low) low = d.low;
          volume += d.volume;
        }
        return PriceBar(
          day: days.first.day,
          open: days.first.open,
          high: high,
          low: low,
          close: days.last.close,
          volume: volume,
        );
      }(),
  ];
}
