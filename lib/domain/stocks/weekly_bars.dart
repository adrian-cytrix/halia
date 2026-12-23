import '../models/price_bar.dart';
import 'chart_market.dart';

/// How much time one candle covers: the chart's timeframe.
enum BarSize {
  /// The price as a line, a point a minute.
  line('Time', 'Price', 'minutes', seconds: 60),
  second('1 second', '1-second', 'seconds', seconds: 1),
  minute('1 minute', '1-minute', 'minutes', seconds: 60),
  twoMinutes('2 minutes', '2-minute', 'bars', seconds: 2 * 60),
  threeMinutes('3 minutes', '3-minute', 'bars', seconds: 3 * 60),
  fiveMinutes('5 minutes', '5-minute', 'bars', seconds: 5 * 60),
  fifteenMinutes('15 minutes', '15-minute', 'bars', seconds: 15 * 60),
  thirtyMinutes('30 minutes', '30-minute', 'bars', seconds: 30 * 60),
  hour('1 hour', '1-hour', 'hours', seconds: _hour),
  twoHours('2 hours', '2-hour', 'bars', seconds: 2 * _hour),
  fourHours('4 hours', '4-hour', 'bars', seconds: 4 * _hour),
  sixHours('6 hours', '6-hour', 'bars', seconds: 6 * _hour),
  eightHours('8 hours', '8-hour', 'bars', seconds: 8 * _hour),
  twelveHours('12 hours', '12-hour', 'bars', seconds: 12 * _hour),
  day('1 day', 'Daily', 'days'),
  threeDays('3 days', '3-day', 'bars'),
  week('1 week', 'Weekly', 'weeks'),
  month('1 month', 'Monthly', 'months'),
  quarter('3 months', 'Quarterly', 'quarters');

  const BarSize(this.label, this.adjective, this.plural, {this.seconds});

  static const _hour = 60 * 60;

  /// The intervals starred on a coin's chart until the user picks others.
  static const starters = {
    line,
    second,
    fiveMinutes,
    fifteenMinutes,
    hour,
    fourHours,
    day,
  };

  /// Seconds one candle covers; null for a day or longer.
  final int? seconds;

  /// Shorter than a day: these bars come from the market, not folded from
  /// daily ones, and are dated on the moment they open in UTC.
  bool get intraday => seconds != null;

  /// The bars this size is made from. Bitget has no 2-minute, 2-hour or
  /// 8-hour ones, so those are put together from shorter ones, as the ones
  /// longer than a day are from days.
  BarSize get source => switch (this) {
    line || twoMinutes => minute,
    twoHours => hour,
    eightHours => fourHours,
    threeDays || week || month || quarter => day,
    _ => this,
  };

  /// The timeframes [market] has candles for. Stocks trade five days a
  /// week, which 3-day bars would cut anywhere.
  static List<BarSize> of(ChartMarket market) => [
    for (final s in values)
      if (market.intraday || !s.intraday && s != threeDays) s,
  ];

  /// "1 week", as in the timeframe picker.
  final String label;

  /// "Weekly", as in "Weekly candles".
  final String adjective;

  /// "weeks", as in "52 weeks".
  final String plural;

  /// The first day of the period [day] falls in (itself for daily and
  /// shorter bars).
  DateTime startOf(DateTime day) => switch (this) {
    // Every third day since 1970, as Bitget cuts them.
    threeDays => DateTime(
      day.year,
      day.month,
      day.day -
          DateTime.utc(
                day.year,
                day.month,
                day.day,
              ).difference(DateTime.utc(1970)).inDays %
              3,
    ),
    week => DateTime(day.year, day.month, day.day - (day.weekday - 1)),
    month => DateTime(day.year, day.month),
    quarter => DateTime(day.year, day.month - (day.month - 1) % 3),
    _ => DateTime(day.year, day.month, day.day),
  };

  /// When the bar [time] falls in opened, for bars shorter than a day.
  DateTime openOf(DateTime time) {
    final length = seconds! * 1000;
    final ms = time.millisecondsSinceEpoch;
    return DateTime.fromMillisecondsSinceEpoch(ms - ms % length, isUtc: true);
  }

  /// The start of the period after the one that starts on [start].
  DateTime next(DateTime start) => switch (this) {
    day => DateTime(start.year, start.month, start.day + 1),
    threeDays => DateTime(start.year, start.month, start.day + 3),
    week => DateTime(start.year, start.month, start.day + 7),
    month => DateTime(start.year, start.month + 1),
    quarter => DateTime(start.year, start.month + 3),
    _ => start.add(Duration(seconds: seconds!)),
  };

  /// [bars] of the size this one is made from ([source]; oldest first) at
  /// this size; see [barsOf].
  List<PriceBar> fold(
    List<PriceBar> bars, {
    ChartMarket market = ChartMarket.pse,
  }) => this == day || intraday && source.seconds == seconds
      ? bars
      : intraday
      ? intradayBarsOf(bars, this)
      : barsOf(bars, this, market: market);
}

/// Puts shorter [bars] (oldest first) together into bars of [size], which
/// is under a day. A first bar whose start is missing is left out, unless
/// it is the only one.
List<PriceBar> intradayBarsOf(List<PriceBar> bars, BarSize size) {
  final groups = <DateTime, List<PriceBar>>{};
  for (final b in bars) {
    (groups[size.openOf(b.day)] ??= []).add(b);
  }
  if (groups.length > 1) {
    final MapEntry(key: opens, value: first) = groups.entries.first;
    if (first.first.day != opens) groups.remove(opens);
  }
  return [
    for (final MapEntry(key: opens, value: parts) in groups.entries)
      _joined(parts, on: opens),
  ];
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
      _joined(periods[k]!..sort((a, b) => a.day.compareTo(b.day))),
  ];
}

/// One bar for [parts] (oldest first), dated [on], else on the first.
PriceBar _joined(List<PriceBar> parts, {DateTime? on}) {
  var high = parts.first.high;
  var low = parts.first.low;
  num volume = 0;
  for (final p in parts) {
    if (p.high > high) high = p.high;
    if (p.low < low) low = p.low;
    volume += p.volume;
  }
  return PriceBar(
    day: on ?? parts.first.day,
    open: parts.first.open,
    high: high,
    low: low,
    close: parts.last.close,
    volume: volume,
  );
}

/// [news] over [bars], both oldest first: same-dated bars replaced, newer
/// ones added.
List<PriceBar> mergeBars(List<PriceBar> bars, List<PriceBar> news) {
  if (news.isEmpty) return bars;
  final byStart = {for (final b in news) b.day: b};
  final from = news.fold(
    news.first.day,
    (a, b) => b.day.isBefore(a) ? b.day : a,
  );
  return [
    for (final b in bars)
      if (b.day.isBefore(from)) b,
    ...({
      for (final b in bars)
        if (!b.day.isBefore(from)) b.day: b,
      ...byStart,
    }.values.toList()..sort((a, b) => a.day.compareTo(b.day))),
  ];
}
