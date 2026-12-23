import 'dart:math' as math;

import '../models/price_bar.dart';
import '../money/money.dart';
import 'chart_market.dart';

/// The PSE minimum price step (tick) for a share priced at [price].
///
/// From the PSE board lot and price fluctuation table.
Decimal pseTickSize(Decimal price) {
  Decimal d(String v) => Decimal.parse(v);
  if (price < d('0.01')) return d('0.0001');
  if (price < d('0.25')) return d('0.001');
  if (price < d('0.5')) return d('0.005');
  if (price < d('10')) return d('0.01');
  if (price < d('20')) return d('0.02');
  if (price < d('100')) return d('0.05');
  if (price < d('200')) return d('0.1');
  if (price < d('500')) return d('0.2');
  if (price < d('1000')) return d('0.5');
  if (price < d('2000')) return d('1');
  if (price < d('5000')) return d('2');
  return d('5');
}

/// One price row of a [MarketProfile]: the days whose range touched it.
class ProfileRow {
  const ProfileRow({required this.low, required this.letters});

  /// Bottom of the row; the row spans `low` to `low + rowSize`.
  final Decimal low;

  /// One letter per trading day that traded in this row, in day order:
  /// A for the month's first trading day, B for the second, and so on.
  final List<String> letters;

  int get count => letters.length;
}

/// How long one TPO profile covers.
enum TpoPeriod {
  week('Week'),
  month('Month'),
  quarter('Quarter'),
  year('Year');

  const TpoPeriod(this.label);

  final String label;

  /// The first day of the period [day] falls in (Monday for a week).
  DateTime startOf(DateTime day) => switch (this) {
    TpoPeriod.week => DateTime(
      day.year,
      day.month,
      day.day - (day.weekday - 1),
    ),
    TpoPeriod.month => DateTime(day.year, day.month),
    TpoPeriod.quarter => DateTime(day.year, day.month - (day.month - 1) % 3),
    TpoPeriod.year => DateTime(day.year),
  };

  /// What one letter stands for: a trading day in a week or month profile,
  /// a week in a quarter and a month in a year, so long profiles keep a
  /// readable number of letters.
  TpoPeriod? get letterUnit => switch (this) {
    TpoPeriod.week || TpoPeriod.month => null,
    TpoPeriod.quarter => TpoPeriod.week,
    TpoPeriod.year => TpoPeriod.month,
  };
}

/// A TPO (time price opportunity) profile built from daily bars over a
/// week, month, quarter or year: each trading day (each week of a quarter,
/// each month of a year) is one period and gets a letter, and
/// every price row its range covers gets that letter.
class MarketProfile {
  const MarketProfile({
    required this.month,
    required this.rowSize,
    required this.rows,
    required this.pocIndex,
    required this.valueAreaLow,
    required this.valueAreaHigh,
    required this.days,
  });

  /// The first day of the profiled period (a month, or a week's Monday).
  final DateTime month;

  /// Price height of each row: a whole number of the market's ticks.
  final Decimal rowSize;

  /// Rows from the lowest price up.
  final List<ProfileRow> rows;

  /// Index in [rows] of the point of control: the row with the most
  /// letters (the one nearest the middle of the range on a tie).
  final int pocIndex;

  /// Indexes in [rows] bounding the value area: about 70% of all letters,
  /// grown out from the point of control.
  final int valueAreaLow;
  final int valueAreaHigh;

  /// The month's bars, oldest first; letter i belongs to `days[i]`.
  final List<PriceBar> days;

  ProfileRow get poc => rows[pocIndex];

  /// Mid-price of the point of control row.
  Decimal get pocPrice => poc.low + (rowSize * Decimal.parse('0.5'));

  Decimal get valueAreaLowPrice => rows[valueAreaLow].low;
  Decimal get valueAreaHighPrice => rows[valueAreaHigh].low + rowSize;

  Decimal get high => rows.last.low + rowSize;
  Decimal get low => rows.first.low;

  /// Usual share of letters the value area holds.
  static const valueAreaShare = 0.7;

  /// Letters for up to 52 trading days: A–Z, then a–z.
  static String letterFor(int dayIndex) => dayIndex < 26
      ? String.fromCharCode(0x41 + dayIndex)
      : String.fromCharCode(0x61 + (dayIndex - 26) % 26);

  /// The starts of the [period]s [bars] cover, oldest first.
  static List<DateTime> periodsIn(List<PriceBar> bars, TpoPeriod period) {
    final starts = {for (final b in bars) period.startOf(b.day)};
    return starts.toList()..sort();
  }

  /// The months [bars] cover, newest first.
  static List<DateTime> monthsIn(List<PriceBar> bars) {
    final months = {for (final b in bars) b.day.year * 12 + b.day.month - 1};
    return [
      for (final m in months.toList()..sort((a, b) => b.compareTo(a)))
        DateTime(m ~/ 12, m % 12 + 1),
    ];
  }

  /// Builds the profile of [month] from [bars], or null when no bar falls
  /// in it. Rows are whole PSE ticks, merged so there are at most
  /// [maxRows] of them.
  static MarketProfile? build(
    List<PriceBar> bars,
    DateTime month, {
    int maxRows = 40,
    ChartMarket market = ChartMarket.pse,
  }) =>
      forPeriod(bars, month, TpoPeriod.month, maxRows: maxRows, market: market);

  /// Builds the profile of the [period] starting [start] (see
  /// [TpoPeriod.startOf]) from [bars], or null when no bar falls in it.
  ///
  /// Rows are [ticksPerRow] of [market]'s ticks high; with no [ticksPerRow], whole
  /// ticks merged so there are at most [maxRows] rows. The value area
  /// holds [valueArea] of all letters (0.7 is the usual 70%).
  static MarketProfile? forPeriod(
    List<PriceBar> bars,
    DateTime start,
    TpoPeriod period, {
    int maxRows = 40,
    int? ticksPerRow,
    double valueArea = valueAreaShare,
    ChartMarket market = ChartMarket.pse,
  }) {
    final days = [
      for (final b in bars)
        // Most bars are older: a quick look first.
        if (!b.day.isBefore(start) && period.startOf(b.day) == start) b,
    ]..sort((a, b) => a.day.compareTo(b.day));
    if (days.isEmpty) return null;

    var low = days.first.low;
    var high = days.first.high;
    for (final b in days) {
      if (b.low < low) low = b.low;
      if (b.high > high) high = b.high;
    }
    final tick = market.tickSize(low);
    // Ticks across the month's range, then how many ticks per row.
    final ticks = ((high - low) / tick).floor().toInt() + 1;
    final perRow =
        ticksPerRow ?? ((ticks + maxRows - 1) ~/ maxRows).clamp(1, ticks);
    final rowSize = tick * Decimal.fromInt(math.max(1, perRow));
    final base = _floorTo(low, rowSize);
    int rowOf(Decimal price) => ((price - base) / rowSize).floor().toInt();
    final rowCount = rowOf(high) + 1;

    // One letter per day, or per week or month of a longer profile: a
    // row gets a unit's letter once if any of its days traded there.
    final unit = period.letterUnit;
    final units = <DateTime, int>{};
    final letters = List.generate(rowCount, (_) => <String>[]);
    for (final (i, b) in days.indexed) {
      final index = unit == null
          ? i
          : units.putIfAbsent(unit.startOf(b.day), () => units.length);
      final letter = letterFor(index);
      for (var r = rowOf(b.low); r <= rowOf(b.high); r++) {
        if (unit == null || letters[r].lastOrNull != letter) {
          letters[r].add(letter);
        }
      }
    }
    final rows = [
      for (var r = 0; r < rowCount; r++)
        ProfileRow(
          low: base + rowSize * Decimal.fromInt(r),
          letters: letters[r],
        ),
    ];

    // Point of control: most letters; nearest the middle on a tie.
    final mid = (rowCount - 1) / 2;
    var poc = 0;
    for (var r = 1; r < rowCount; r++) {
      final better =
          rows[r].count > rows[poc].count ||
          rows[r].count == rows[poc].count &&
              (r - mid).abs() < (poc - mid).abs();
      if (better) poc = r;
    }

    // Value area: from the POC, add the busier neighbour until 70% is in.
    final total = rows.fold<int>(0, (s, r) => s + r.count);
    final target = (total * valueArea.clamp(0.0, 1.0)).ceil();
    var lo = poc;
    var hi = poc;
    var inside = rows[poc].count;
    while (inside < target && (lo > 0 || hi < rowCount - 1)) {
      final below = lo > 0 ? rows[lo - 1].count : -1;
      final above = hi < rowCount - 1 ? rows[hi + 1].count : -1;
      if (above >= below) {
        hi++;
        inside += above;
      } else {
        lo--;
        inside += below;
      }
    }

    return MarketProfile(
      month: start,
      rowSize: rowSize,
      rows: rows,
      pocIndex: poc,
      valueAreaLow: lo,
      valueAreaHigh: hi,
      days: days,
    );
  }

  static Decimal _floorTo(Decimal value, Decimal step) =>
      Decimal.fromBigInt((value / step).floor()) * step;
}
