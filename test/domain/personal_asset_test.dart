import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/models/personal_asset.dart';
import 'package:halia/domain/money/money.dart';

void main() {
  Money m(String s) => Money.parse(s, Currency.php);
  final laptop = PersonalAsset(
    id: 'as1',
    name: 'Laptop',
    cost: m('22290'),
    acquiredOn: DateTime(2026, 4, 18),
    usefulLifeMonths: 36,
  );

  test('nothing is depreciated before the first full month', () {
    expect(laptop.accumulatedOn(DateTime(2026, 5, 17)), m('0'));
    expect(laptop.netOn(DateTime(2026, 4, 18)), m('22290'));
  });

  test('one month is cost over the useful life', () {
    expect(laptop.accumulatedOn(DateTime(2026, 5, 18)), m('619.17'));
  });

  test('as of 29 Nov 2026: 7 months used', () {
    final d = DateTime(2026, 11, 29);
    expect(laptop.monthsUsed(d), 7);
    expect(laptop.accumulatedOn(d), m('4334.17'));
    expect(laptop.netOn(d), m('17955.83'));
  });

  test('ends at zero and stays there', () {
    expect(laptop.endsOn, DateTime(2029, 4, 18));
    expect(laptop.netOn(DateTime(2029, 4, 18)), m('0'));
    expect(laptop.netOn(DateTime(2031, 1, 1)), m('0'));
    expect(laptop.fullyDepreciatedOn(DateTime(2029, 4, 18)), isTrue);
  });

  test('the history adds up to the accumulated total', () {
    final rows = laptop.scheduleUntil(DateTime(2030, 1, 1));
    expect(rows, hasLength(36));
    expect(rows.first.date, DateTime(2026, 5, 18));
    final sum = rows.fold(m('0'), (a, r) => a + r.depreciation);
    expect(sum, m('22290'));
    expect(rows.last.net, m('0'));
  });

  test('month ends clamp to the last day', () {
    final a = laptop.copyWith(acquiredOn: DateTime(2026, 1, 31));
    final rows = a.scheduleUntil(DateTime(2026, 3, 31));
    expect(rows.map((r) => r.date), [
      DateTime(2026, 2, 28),
      DateTime(2026, 3, 31),
    ]);
  });

  test('selling stops depreciation and gives the gain or loss', () {
    final sold = laptop.copyWith(
      soldOn: () => DateTime(2027, 4, 30),
      saleProceeds: () => m('12000'),
    );
    // 12 full months by 18 Apr 2027; nothing more after the sale.
    expect(sold.accumulatedOn(DateTime(2028, 1, 1)), m('7430'));
    expect(sold.netAtSale, m('14860'));
    expect(sold.gainOnSale, m('-2860'));
    expect(sold.scheduleUntil(DateTime(2029, 1, 1)), hasLength(12));
    expect(sold.soldBy(DateTime(2027, 4, 29)), isFalse);
    expect(sold.soldBy(DateTime(2027, 4, 30)), isTrue);
  });
}
