import 'package:equatable/equatable.dart';

import '../money/money.dart';

/// How the amounts of an ipon challenge are laid out over its days.
enum SavingsMethod {
  /// The smallest amount first, a step more each time (paakyat).
  up,

  /// The biggest amount first, a step less each time (pababa).
  down,

  /// Every amount once, in a drawn order (bunutan).
  draw,

  /// A small amount, then a big one: 1, 365, 2, 364 (magkapares).
  pairs,

  /// Every amount once, in whatever order the user picks (ikaw ang pumili).
  pick,

  /// The same amount each time.
  fixed,
}

/// How often a challenge asks for money.
enum SavingsFrequency {
  daily,

  /// On the first day's weekday.
  weekly,
  everyTwoWeeks,

  /// On the 15th and the last day of the month, the usual paydays.
  twiceMonthly,

  /// On the first day's date, or the month's last day when it is shorter.
  monthly,
}

/// One box ticked: what was put aside, and whether it moved between accounts.
class SavingsTick extends Equatable {
  const SavingsTick({required this.amount, this.moved = false});

  final Money amount;

  /// True when ticking it recorded a transfer.
  final bool moved;

  @override
  List<Object?> get props => [amount, moved];
}

/// What one calendar month of a challenge asks for and has.
typedef SavingsMonth = ({
  DateTime month,
  int firstSlot,
  int lastSlot,
  Money target,
  Money saved,
  int ticked,
});

/// An ipon challenge: one box for each time [frequency] falls from [startOn]
/// to [endOn], ticked as the money is put aside.
///
/// Boxes are numbered from 1. A box has a day, except with
/// [SavingsMethod.pick], where it is only an
/// amount.
class SavingsChallenge extends Equatable {
  SavingsChallenge({
    required this.id,
    required this.name,
    required this.method,
    required this.currency,
    required DateTime startOn,
    required DateTime endOn,
    this.frequency = SavingsFrequency.daily,
    Money? amount,
    Money? step,
    this.seed = 0,
    this.fromAccountId = '',
    this.toAccountId = '',
    this.ticks = const {},
  }) : amount = amount ?? Money.parse('1', currency),
       step = step ?? Money.parse('1', currency),
       startOn = DateTime(startOn.year, startOn.month, startOn.day),
       endOn = DateTime(endOn.year, endOn.month, endOn.day);

  final String id;
  final String name;
  final SavingsMethod method;
  final Currency currency;

  /// Local calendar days, both included.
  final DateTime startOn;
  final DateTime endOn;

  final SavingsFrequency frequency;

  /// The smallest amount, or every amount with [SavingsMethod.fixed].
  final Money amount;

  /// What each amount adds to the one below it; unused when they are all
  /// the same.
  final Money step;

  /// Decides the order of [SavingsMethod.draw], so it never changes.
  final int seed;

  /// Where the money comes from and where it is kept. Both are empty when
  /// the challenge isn't connected to accounts and only keeps count.
  final String fromAccountId;
  final String toAccountId;

  /// Ticked boxes by number.
  final Map<int, SavingsTick> ticks;

  /// The longest challenge, in calendar days: five years.
  static const maxDays = 5 * 366;

  bool get connected => fromAccountId.isNotEmpty && toAccountId.isNotEmpty;

  /// Whether boxes belong to days.
  bool get byDay => method != SavingsMethod.pick;

  /// Calendar days from the first to the last. In UTC, where every day has
  /// 24 hours.
  int get days =>
      DateTime.utc(endOn.year, endOn.month, endOn.day)
          .difference(DateTime.utc(startOn.year, startOn.month, startOn.day))
          .inDays +
      1;

  /// The day of each box in order. Empty when the dates make no sense.
  late final List<DateTime> _dates = days > maxDays ? const [] : _schedule();

  late final Map<DateTime, int> _slotByDay = {
    for (final (i, d) in _dates.indexed) d: i + 1,
  };

  List<DateTime> _schedule() {
    final (y, m, d) = (startOn.year, startOn.month, startOn.day);
    DateTime inMonth(int month, int day) {
      final last = DateTime(y, month + 1, 0);
      return day >= last.day ? last : DateTime(y, month, day);
    }

    final months = (endOn.year - y) * 12 + endOn.month - m;
    final all = switch (frequency) {
      SavingsFrequency.daily => [
        for (var i = 0; i < days; i++) DateTime(y, m, d + i),
      ],
      SavingsFrequency.weekly => [
        for (var i = 0; i < days; i += 7) DateTime(y, m, d + i),
      ],
      SavingsFrequency.everyTwoWeeks => [
        for (var i = 0; i < days; i += 14) DateTime(y, m, d + i),
      ],
      SavingsFrequency.twiceMonthly => [
        for (var i = 0; i <= months; i++) ...[
          inMonth(m + i, 15),
          inMonth(m + i, 31),
        ],
      ],
      SavingsFrequency.monthly => [
        for (var i = 0; i <= months; i++) inMonth(m + i, d),
      ],
    };
    return [
      for (final day in all)
        if (!day.isBefore(startOn) && !day.isAfter(endOn)) day,
    ];
  }

  /// Boxes in the challenge.
  int get slots => _dates.length;

  DateTime dayOf(int slot) => _dates[slot - 1];

  /// The box of calendar day [day]; null when it has none.
  int? slotOn(DateTime day) =>
      _slotByDay[DateTime(day.year, day.month, day.day)];

  /// The boxes that [paid], put aside on calendar day [day], fills: the box
  /// of that amount (that day's, else the oldest one missed, else the next),
  /// or the oldest open boxes in a row that add up to it. Empty when it fits
  /// none, or is from before the challenge.
  List<int> coveredBy(Money paid, DateTime day) {
    final on = DateTime(day.year, day.month, day.day);
    if (paid.currency != currency || !paid.isPositive || on.isBefore(startOn)) {
      return const [];
    }
    final open = [
      for (var s = 1; s <= slots; s++)
        if (!ticks.containsKey(s)) s,
    ];
    final same = [
      for (final s in open)
        if (planned(s) == paid) s,
    ];
    if (same.isNotEmpty) {
      final today = byDay ? slotOn(on) : null;
      return [same.contains(today) ? today! : same.first];
    }
    if (!byDay) return const [];
    var sum = Money.zero(currency);
    for (final (i, s) in open.indexed) {
      sum += planned(s);
      if (sum == paid) return open.sublist(0, i + 1);
      if (sum > paid) break;
    }
    return const [];
  }

  /// The first box without a tick from calendar day [day] on.
  int? nextSlot(DateTime day) {
    final from = DateTime(day.year, day.month, day.day);
    for (var s = 1; s <= slots; s++) {
      if (!dayOf(s).isBefore(from) && !ticks.containsKey(s)) return s;
    }
    return null;
  }

  late final List<int> _drawn = _shuffled(slots, seed);

  /// What box [slot] asks for.
  Money planned(int slot) {
    if (method == SavingsMethod.fixed) return amount;
    final rank = switch (method) {
      SavingsMethod.up || SavingsMethod.pick => slot,
      SavingsMethod.down => slots + 1 - slot,
      SavingsMethod.draw => _drawn[slot - 1],
      SavingsMethod.pairs =>
        slot.isOdd ? (slot + 1) ~/ 2 : slots + 1 - slot ~/ 2,
      SavingsMethod.fixed => 1,
    };
    return amount + step.times(Decimal.fromInt(rank - 1));
  }

  late final Money target = _sum(1, slots, planned);

  late final Money saved = ticks.values.map((t) => t.amount).sum(currency);

  Money get left => target - saved;

  bool get isDone => ticks.length >= slots;

  /// The calendar months that have boxes, in order.
  late final List<SavingsMonth> months = _months();

  List<SavingsMonth> _months() {
    final firsts = <DateTime, int>{};
    final lasts = <DateTime, int>{};
    for (var s = 1; s <= slots; s++) {
      final m = DateTime(dayOf(s).year, dayOf(s).month);
      firsts.putIfAbsent(m, () => s);
      lasts[m] = s;
    }
    return [
      for (final MapEntry(key: m, value: first) in firsts.entries)
        _month(m, first, lasts[m]!),
    ];
  }

  SavingsMonth _month(DateTime m, int first, int last) {
    final done = [for (var s = first; s <= last; s++) ?ticks[s]];
    return (
      month: m,
      firstSlot: first,
      lastSlot: last,
      target: _sum(first, last, planned),
      saved: done.map((t) => t.amount).sum(currency),
      ticked: done.length,
    );
  }

  Money _sum(int first, int last, Money Function(int slot) amount) =>
      [for (var s = first; s <= last; s++) amount(s)].sum(currency);

  /// 1..[n] in an order fixed by [seed]. Its own generator, because
  /// `Random(seed)` may give another order in a later Dart version, which
  /// would move the amounts of a challenge under way.
  static List<int> _shuffled(int n, int seed) {
    final all = [for (var i = 1; i <= n; i++) i];
    var state = seed & 0x7fffffff;
    for (var i = n - 1; i > 0; i--) {
      state = (state * 1103515245 + 12345) & 0x7fffffff;
      final j = (state >> 8) % (i + 1);
      final drawn = all[j];
      all[j] = all[i];
      all[i] = drawn;
    }
    return all;
  }

  @override
  List<Object?> get props => [
    id,
    name,
    method,
    currency,
    startOn,
    endOn,
    frequency,
    amount,
    step,
    seed,
    fromAccountId,
    toAccountId,
    ticks,
  ];
}
