/// ISO 4217 currency with its minor-unit exponent.
final class Currency {
  const Currency._(this.code, this.scale);

  /// ISO 4217 code, e.g. `PHP`.
  final String code;

  /// Minor-unit digits (the ISO exponent): PHP/USD 2, JPY 0.
  final int scale;

  static const php = Currency._('PHP', 2);
  static const usd = Currency._('USD', 2);
  static const eur = Currency._('EUR', 2);
  static const gbp = Currency._('GBP', 2);
  static const jpy = Currency._('JPY', 0);
  static const inr = Currency._('INR', 2);
  static const aud = Currency._('AUD', 2);
  static const cad = Currency._('CAD', 2);
  static const sgd = Currency._('SGD', 2);
  static const chf = Currency._('CHF', 2);

  /// Every currency the settings and budget screens offer.
  static const values = <String, Currency>{
    'USD': usd,
    'EUR': eur,
    'GBP': gbp,
    'JPY': jpy,
    'PHP': php,
    'INR': inr,
    'AUD': aud,
    'CAD': cad,
    'SGD': sgd,
    'CHF': chf,
  };

  static Currency of(String code) =>
      values[code] ??
      (throw ArgumentError.value(code, 'code', 'Unsupported currency'));

  @override
  bool operator ==(Object other) => other is Currency && other.code == code;

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => code;
}

/// Fixed scale for per-unit instrument prices (stock price, average cost).
///
/// PSE ticks go below one centavo for shares under ₱0.50, so prices like
/// ₱0.0045 are real. Stored with 12 decimals so averages like ₱10.330375
/// keep their exact digits (files from before are rescaled once on open).
const int kPriceScale = 12;
