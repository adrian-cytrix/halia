import 'package:equatable/equatable.dart';

import '../money/money.dart';

/// How the amounts of an ipon challenge are laid out over its days.
enum SavingsMethod {
  /// 1 on the first day, 1 more every day after (paakyat).
  up,

  /// The biggest amount first, 1 less every day (pababa).
  down,

  /// Every amount once, in a drawn order (bunutan).
  draw,

  /// A small amount, then a big one: 1, 365, 2, 364 (magkapares).
  pairs,

  /// Every amount once, in whatever order the user picks (ikaw ang pumili).
  pick,

  /// The same amount every day.
  fixed,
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

/// An ipon challenge: one box for each day from [startOn] to [endOn], ticked
/// as the money is put aside.
///
/// Boxes are numbered from 1. A box is a day, except with
/// [SavingsMethod.pick], where it is the amount of the same number.
class SavingsChallenge extends Equatable {
  SavingsChallenge({
    required this.id,
    required this.name,
    required this.method,
    required this.currency,
    required DateTime startOn,
    required DateTime endOn,
    this.daily,
    this.seed = 0,
    this.fromAccountId = '',
    this.toAccountId = '',
    this.ticks = const {},
  }) : startOn = DateTime(startOn.year, startOn.month, startOn.day),
       endOn = DateTime(endOn.year, endOn.month, endOn.day);

  final String id;
  final String name;
  final SavingsMethod method;
  final Currency currency;

  /// Local calendar days, both included.
  final DateTime startOn;
  final DateTime endOn;

  /// The amount of each day with [SavingsMethod.fixed].
  final Money? daily;

  /// Decides the order of [SavingsMethod.draw], so it never changes.
  final int seed;

  /// Where the money comes from and where it is kept. Both are empty when
  /// the challenge isn't connected to accounts and only keeps count.
  final String fromAccountId;
  final String toAccountId;

  /// Ticked boxes by number.
  final Map<int, SavingsTick> ticks;

  /// The longest challenge: a leap year.
  static const maxDays = 366;

  bool get connected => fromAccountId.isNotEmpty && toAccountId.isNotEmpty;

  /// Whether boxes belong to days.
  bool get byDay => method != SavingsMethod.pick;

  /// Boxes in the challenge. In UTC, where every day has 24 hours.
  int get slots =>
      DateTime.utc(endOn.year, endOn.month, endOn.day)
          .difference(DateTime.utc(startOn.year, startOn.month, startOn.day))
          .inDays +
      1;

  DateTime dayOf(int slot) =>
      DateTime(startOn.year, startOn.month, startOn.day + slot - 1);

  /// The box of calendar day [day]; null outside the challenge.
  int? slotOn(DateTime day) {
    final n =
        DateTime.utc(day.year, day.month, day.day)
            .difference(DateTime.utc(startOn.year, startOn.month, startOn.day))
            .inDays +
        1;
    return n < 1 || n > slots ? null : n;
  }

  late final List<int> _drawn = _shuffled(slots, seed);

  /// What box [slot] asks for.
  Money planned(int slot) {
    if (method == SavingsMethod.fixed) return daily ?? Money.zero(currency);
    final units = switch (method) {
      SavingsMethod.up || SavingsMethod.pick => slot,
      SavingsMethod.down => slots + 1 - slot,
      SavingsMethod.draw => _drawn[slot - 1],
      SavingsMethod.pairs =>
        slot.isOdd ? (slot + 1) ~/ 2 : slots + 1 - slot ~/ 2,
      SavingsMethod.fixed => 0,
    };
    return Money.parse('$units', currency);
  }

  late final Money target = _sum(1, slots, planned);

  late final Money saved = ticks.values.map((t) => t.amount).sum(currency);

  Money get left => target - saved;

  bool get isDone => ticks.length >= slots;

  /// Its calendar months in order; the first and last can be partial.
  late final List<SavingsMonth> months = [
    for (
      var m = DateTime(startOn.year, startOn.month);
      !m.isAfter(endOn);
      m = DateTime(m.year, m.month + 1)
    )
      _month(m),
  ];

  SavingsMonth _month(DateTime m) {
    final first = slotOn(m) ?? 1;
    final last = slotOn(DateTime(m.year, m.month + 1, 0)) ?? slots;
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
    daily,
    seed,
    fromAccountId,
    toAccountId,
    ticks,
  ];
}
