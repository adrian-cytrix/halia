import 'package:decimal/decimal.dart';

import 'currency.dart';
import 'money_codec.dart';
import 'money_rounding.dart';

export 'package:decimal/decimal.dart' show Decimal, RationalExt;

export 'currency.dart';
export 'money_codec.dart';
export 'money_rounding.dart';

/// An exact amount of one [Currency].
final class Money implements Comparable<Money> {
  const Money._(this.amount, this.currency);

  /// Validates that [amount] fits the currency's scale.
  factory Money(Decimal amount, Currency currency) {
    MoneyCodec.encode(amount, scale: currency.scale);
    return Money._(amount, currency);
  }

  factory Money.zero(Currency currency) => Money._(Decimal.zero, currency);

  factory Money.fromMinor(int minor, Currency currency) =>
      Money._(MoneyCodec.decode(minor, scale: currency.scale), currency);

  /// Rounds [amount] to the currency scale with [mode].
  factory Money.rounded(
    Decimal amount,
    Currency currency, {
    MoneyRounding mode = MoneyRounding.halfEven,
  }) => Money._(
    MoneyCodec.round(amount, scale: currency.scale, mode: mode),
    currency,
  );

  /// User input like "1,234.50". Throws [FormatException] on bad input or
  /// too many decimals for the currency.
  factory Money.parse(String input, Currency currency) {
    final cleaned = input.replaceAll(',', '').trim();
    final value = Decimal.tryParse(cleaned);
    if (value == null) throw FormatException('Not an amount', input);
    if (!MoneyCodec.fitsScale(value, scale: currency.scale)) {
      throw FormatException(
        'At most ${currency.scale} decimal places for ${currency.code}',
        input,
      );
    }
    return Money._(value, currency);
  }

  /// Like [Money.parse] but returns `null` instead of throwing.
  static Money? tryParse(String input, Currency currency) {
    try {
      return Money.parse(input, currency);
    } on FormatException {
      return null;
    }
  }

  final Decimal amount;
  final Currency currency;

  /// Minor units of [currency].
  int get minor => MoneyCodec.encode(amount, scale: currency.scale);

  Money operator +(Money other) =>
      Money._(amount + _same(other).amount, currency);
  Money operator -(Money other) =>
      Money._(amount - _same(other).amount, currency);
  Money operator -() => Money._(-amount, currency);

  bool operator <(Money other) => compareTo(other) < 0;
  bool operator <=(Money other) => compareTo(other) <= 0;
  bool operator >(Money other) => compareTo(other) > 0;
  bool operator >=(Money other) => compareTo(other) >= 0;

  /// Multiplies by [factor] and rounds to the currency scale.
  Money times(Decimal factor, {MoneyRounding mode = MoneyRounding.halfEven}) =>
      Money._(
        MoneyCodec.round(amount * factor, scale: currency.scale, mode: mode),
        currency,
      );

  /// Splits into [n] parts that sum exactly to this amount.
  List<Money> allocate(int n) {
    if (n < 1) throw ArgumentError.value(n, 'n', 'Must be at least 1');
    final total = minor;
    final base = total ~/ n;
    final rem = total.remainder(n);
    return [
      for (var i = 0; i < n; i++)
        Money.fromMinor(base + (i < rem.abs() ? rem.sign : 0), currency),
    ];
  }

  bool get isZero => amount == Decimal.zero;
  bool get isNegative => amount < Decimal.zero;
  bool get isPositive => amount > Decimal.zero;

  Money abs() => isNegative ? -this : this;

  /// Ratio of this to [other] for display (progress bars, charts). Never sum
  /// the result into money.
  double ratioTo(Money other) {
    if (_same(other).isZero) return 0;
    return (amount / other.amount).toDouble();
  }

  /// Display-only conversion for chart geometry.
  double toDouble() => amount.toDouble();

  Money _same(Money other) => other.currency == currency
      ? other
      : throw ArgumentError(
          'Currency mismatch: ${currency.code} vs ${other.currency.code}',
        );

  @override
  int compareTo(Money other) => amount.compareTo(_same(other).amount);

  @override
  bool operator ==(Object other) =>
      other is Money && other.currency == currency && other.amount == amount;

  @override
  int get hashCode => Object.hash(amount, currency);

  @override
  String toString() => '$amount ${currency.code}';
}

/// Sums [items] in [currency]; empty sums to zero.
extension MoneySum on Iterable<Money> {
  Money sum(Currency currency) =>
      fold(Money.zero(currency), (total, m) => total + m);
}
