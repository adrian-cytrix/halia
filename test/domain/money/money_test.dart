import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/money/money.dart';

Decimal d(String s) => Decimal.parse(s);

void main() {
  group('MoneyCodec.decode', () {
    test(
      'scale 2',
      () => expect(MoneyCodec.decode(12345, scale: 2), d('123.45')),
    );
    test('negative', () => expect(MoneyCodec.decode(-5, scale: 2), d('-0.05')));
    test('scale 0', () => expect(MoneyCodec.decode(500, scale: 0), d('500')));
    test(
      'scale 4',
      () => expect(MoneyCodec.decode(12345, scale: 4), d('1.2345')),
    );
  });

  group('MoneyCodec.encode', () {
    for (final x in [0, 1, -1, 999999999999, -999999999999]) {
      test('round-trips $x', () {
        expect(MoneyCodec.encode(MoneyCodec.decode(x, scale: 2), scale: 2), x);
      });
    }

    test('throws on unrounded values', () {
      expect(
        () => MoneyCodec.encode(d('1.005'), scale: 2),
        throwsArgumentError,
      );
    });
  });

  test('0.1 + 0.2 == 0.3 with Money.parse', () {
    const php = Currency.php;
    expect(
      Money.parse('0.1', php) + Money.parse('0.2', php),
      Money.parse('0.3', php),
    );
  });

  group('MoneyCodec.round', () {
    Decimal r(String v, MoneyRounding m) =>
        MoneyCodec.round(d(v), scale: 2, mode: m);
    test(
      '2.345 halfEven',
      () => expect(r('2.345', MoneyRounding.halfEven), d('2.34')),
    );
    test(
      '2.355 halfEven',
      () => expect(r('2.355', MoneyRounding.halfEven), d('2.36')),
    );
    test(
      '2.345 halfUp',
      () => expect(r('2.345', MoneyRounding.halfUp), d('2.35')),
    );
    test(
      '-2.345 halfUp',
      () => expect(r('-2.345', MoneyRounding.halfUp), d('-2.35')),
    );
    test('2.349 down', () => expect(r('2.349', MoneyRounding.down), d('2.34')));
  });

  group('Money.allocate', () {
    const php = Currency.php;
    test('100.00 / 3', () {
      expect(
        Money.parse('100.00', php).allocate(3).map((m) => m.amount).toList(),
        [d('33.34'), d('33.33'), d('33.33')],
      );
    });
    test('-100.00 / 3', () {
      expect(
        Money.parse('-100.00', php).allocate(3).map((m) => m.amount).toList(),
        [d('-33.34'), d('-33.33'), d('-33.33')],
      );
    });
  });

  test('currency mismatch on + throws', () {
    expect(
      () => Money.parse('1', Currency.php) + Money.parse('1', Currency.usd),
      throwsA(anything),
    );
  });

  group('Money.parse', () {
    test('rejects too many decimals', () {
      expect(Money.tryParse('1.005', Currency.php), isNull);
    });
    test('rejects garbage', () {
      expect(Money.tryParse('abc', Currency.php), isNull);
    });
    test('JPY has no decimals', () {
      expect(Money.tryParse('1.5', Currency.jpy), isNull);
      expect(Money.parse('1500', Currency.jpy).minor, 1500);
    });
  });
}
