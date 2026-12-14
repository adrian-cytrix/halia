import 'package:decimal/decimal.dart';
import 'package:rational/rational.dart';

import 'money_rounding.dart';

/// The only place that converts between stored `int` minor units and
/// [Decimal] values.
abstract final class MoneyCodec {
  /// Storage → domain: 12345 at scale 2 → 123.45.
  static Decimal decode(int minor, {required int scale}) =>
      Decimal.fromInt(minor).shift(-scale);

  /// Domain → storage. Exact: throws if [value] has more decimals than
  /// [scale].
  static int encode(Decimal value, {required int scale}) {
    final shifted = value.shift(scale);
    if (!shifted.isInteger) {
      throw ArgumentError(
        'Unrounded value $value for scale $scale; round first.',
      );
    }
    final big = shifted.toBigInt();
    if (!big.isValidInt) throw RangeError('Money overflow: $value');
    return big.toInt();
  }

  /// Whether [value] fits [scale] without rounding.
  static bool fitsScale(Decimal value, {required int scale}) =>
      value.shift(scale).isInteger;

  /// Rounds [value] to [scale] with an explicit [mode].
  static Decimal round(
    Decimal value, {
    required int scale,
    required MoneyRounding mode,
  }) => roundRational(value.toRational(), scale: scale, mode: mode);

  /// Rounds an exact [Rational] (for example a quotient) to [scale].
  static Decimal roundRational(
    Rational value, {
    required int scale,
    required MoneyRounding mode,
  }) {
    final factor = Rational(BigInt.from(10).pow(scale));
    final x = value * factor;
    final BigInt units = switch (mode) {
      MoneyRounding.down => x.truncate(),
      MoneyRounding.halfUp => _halfAwayFromZero(x),
      MoneyRounding.halfEven => _halfEven(x),
    };
    return Decimal.fromBigInt(units).shift(-scale);
  }

  /// Divides [a] by [b] and rounds the exact quotient to [scale].
  static Decimal divide(
    Decimal a,
    Decimal b, {
    required int scale,
    MoneyRounding mode = MoneyRounding.halfEven,
  }) => roundRational(a / b, scale: scale, mode: mode);

  static final _half = Rational(BigInt.one, BigInt.two);

  static BigInt _halfEven(Rational x) {
    final f = x.floor();
    final diff = x - Rational(f);
    if (diff > _half) return f + BigInt.one;
    if (diff < _half) return f;
    return f.isEven ? f : f + BigInt.one;
  }

  static BigInt _halfAwayFromZero(Rational x) {
    final a = x.abs();
    final f = a.floor();
    final r = (a - Rational(f)) >= _half ? f + BigInt.one : f;
    return x.signum < 0 ? -r : r;
  }
}
