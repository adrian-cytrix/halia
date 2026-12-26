import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/models/savings_challenge.dart';
import 'package:halia/domain/money/money.dart';

void main() {
  Money m(num v) => Money.parse('$v', Currency.php);

  SavingsChallenge of(
    SavingsMethod method, {
    DateTime? start,
    DateTime? end,
    Money? daily,
    int seed = 7,
    Map<int, SavingsTick> ticks = const {},
  }) => SavingsChallenge(
    id: 'c1',
    name: 'Ipon 2027',
    method: method,
    currency: Currency.php,
    startOn: start ?? DateTime(2027),
    endOn: end ?? DateTime(2027, 12, 31),
    daily: daily,
    seed: seed,
    ticks: ticks,
  );

  List<Money> targets(SavingsChallenge c) => [
    for (final x in c.months) x.target,
  ];

  // Monthly amounts from the tracker this feature follows.
  test('going up', () {
    final c = of(SavingsMethod.up);
    expect(c.slots, 365);
    expect(c.target, m(66795));
    expect(
      targets(c).take(11),
      [496, 1274, 2325, 3165, 4216, 4995, 6107, 7068, 7755, 8959, 9585].map(m),
    );
    expect(targets(c).last, m(10850));
  });

  test('going down', () {
    final c = of(SavingsMethod.down);
    expect(c.planned(1), m(365));
    expect(c.planned(365), m(1));
    expect(
      targets(c).take(11),
      [
        10850,
        8974,
        9021,
        7815,
        7130,
        5985,
        5239,
        4278,
        3225,
        2387,
        1395,
      ].map(m),
    );
  });

  test('pairs', () {
    final c = of(SavingsMethod.pairs);
    expect([
      for (var s = 1; s <= 9; s++) c.planned(s),
    ], [1, 365, 2, 364, 3, 363, 4, 362, 5].map(m));
    expect(
      targets(c).take(11),
      [5506, 5138, 5826, 5490, 5566, 5505, 5765, 5612, 5505, 5719, 5490].map(m),
    );
    expect(c.target, m(66795));
  });

  test('drawn has every amount once, in an order that never changes', () {
    final a = of(SavingsMethod.draw);
    final amounts = [for (var s = 1; s <= 365; s++) a.planned(s)];
    expect(amounts.toSet(), hasLength(365));
    expect(a.target, m(66795));
    // Pinned: another order would move amounts of a challenge under way.
    expect(amounts.take(5), [16, 109, 121, 175, 40].map(m));
    expect(of(SavingsMethod.draw, seed: 8).planned(1), isNot(amounts.first));
  });

  test('the same amount a day', () {
    final c = of(SavingsMethod.fixed, daily: m(20.5));
    expect(c.target, m(7482.5));
    expect(c.months[1].target, m(574));
  });

  test('leap years and part years', () {
    final leap = of(
      SavingsMethod.up,
      start: DateTime(2028),
      end: DateTime(2028, 12, 31),
    );
    expect(leap.slots, 366);
    final part = of(
      SavingsMethod.up,
      start: DateTime(2027, 6, 15),
      end: DateTime(2027, 7, 4),
    );
    expect(part.slots, 20);
    expect(part.months.map((x) => (x.firstSlot, x.lastSlot)), [
      (1, 16),
      (17, 20),
    ]);
    expect(part.slotOn(DateTime(2027, 6, 14)), isNull);
    expect(part.slotOn(DateTime(2027, 6, 15, 23)), 1);
    expect(part.slotOn(DateTime(2027, 7, 5)), isNull);
    expect(part.dayOf(17), DateTime(2027, 7));
  });

  test('saved, left and month progress', () {
    final c = of(
      SavingsMethod.pairs,
      ticks: {
        for (final (i, v) in [1, 365, 2, 364, 3, 363, 4, 362].indexed)
          i + 1: SavingsTick(amount: m(v)),
      },
    );
    expect(c.saved, m(1464));
    expect(c.left, m(65331));
    expect(c.months.first.saved, m(1464));
    expect(c.months.first.ticked, 8);
    expect(c.months[1].ticked, 0);
  });
}
