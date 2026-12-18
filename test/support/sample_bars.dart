import 'dart:math' as math;

import 'package:halia/domain/models/price_bar.dart';
import 'package:halia/domain/money/money.dart';

/// [days] weekday bars ending on [end], a seeded random walk from [start]
/// on a 0.01 tick: the same every run.
List<PriceBar> sampleBars({
  int days = 180,
  double start = 4.6,
  DateTime? end,
  int seed = 7,
}) {
  final rnd = math.Random(seed);
  final last = end ?? DateTime(2026, 12, 17);
  final dates = <DateTime>[];
  for (
    var d = last;
    dates.length < days;
    d = d.subtract(const Duration(days: 1))
  ) {
    if (d.weekday <= DateTime.friday) {
      dates.add(DateTime(d.year, d.month, d.day));
    }
  }
  Decimal p(double v) => Decimal.parse((v.clamp(0.01, 1e9)).toStringAsFixed(2));
  var close = start;
  return [
    for (final day in dates.reversed)
      () {
        final open = close + (rnd.nextDouble() - 0.5) * 0.06;
        close = open + (rnd.nextDouble() - 0.5) * 0.16;
        final high = math.max(open, close) + rnd.nextDouble() * 0.06;
        final low = math.min(open, close) - rnd.nextDouble() * 0.06;
        return PriceBar(
          day: day,
          open: p(open),
          high: p(high),
          low: p(low),
          close: p(close),
          volume: 10000 + rnd.nextInt(90000),
        );
      }(),
  ];
}
