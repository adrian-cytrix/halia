import '../models/price_bar.dart';

/// Folds daily [bars] (oldest first) into weekly bars, Monday to Friday.
///
/// Only days the market traded count: weekends are dropped, and so are
/// days with no shares traded (PSE holidays) when the series carries
/// volumes. Each week opens at its first trading day's open, closes at its
/// last trading day's close, and is dated on its first trading day.
List<PriceBar> weeklyBars(List<PriceBar> bars) {
  final hasVolume = bars.any((b) => b.volume > 0);
  final weeks = <DateTime, List<PriceBar>>{};
  for (final b in bars) {
    if (b.day.weekday > DateTime.friday) continue;
    if (hasVolume && b.volume == 0) continue;
    final monday = DateTime(
      b.day.year,
      b.day.month,
      b.day.day - (b.day.weekday - 1),
    );
    (weeks[monday] ??= []).add(b);
  }
  final keys = weeks.keys.toList()..sort();
  return [
    for (final k in keys)
      () {
        final days = weeks[k]!..sort((a, b) => a.day.compareTo(b.day));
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
