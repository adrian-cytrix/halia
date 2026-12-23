import 'package:intl/intl.dart';

import '../../domain/money/money.dart';

/// Formats [Money] and prices without ever passing them through `double`.
abstract final class MoneyFormatter {
  static final _symbols = <String, String>{};

  static String symbolFor(Currency currency) => _symbols.putIfAbsent(
    currency.code,
    () => NumberFormat.simpleCurrency(name: currency.code).currencySymbol,
  );

  /// "₱1,234.50", "-$0.05", "¥500".
  static String format(Money money, {bool signed = false}) => _formatDecimal(
    money.amount,
    decimals: money.currency.scale,
    prefix: symbolFor(money.currency),
    signed: signed,
  );

  /// A per-share price: 2 decimals, or up to [kPriceScale] when needed
  /// (e.g. ₱0.0045).
  static String price(Decimal value, {Currency currency = Currency.php}) =>
      _price(value, prefix: symbolFor(currency));

  /// A price without a currency symbol, for coins priced in USDT:
  /// "97,123.45", "0.00000853".
  static String plainPrice(Decimal value) => _price(value, prefix: '');

  static String _price(Decimal value, {required String prefix}) {
    var decimals = 2;
    while (decimals < kPriceScale &&
        !MoneyCodec.fitsScale(value, scale: decimals)) {
      decimals++;
    }
    final rounded = MoneyCodec.round(
      value,
      scale: decimals,
      mode: MoneyRounding.halfEven,
    );
    return _formatDecimal(rounded, decimals: decimals, prefix: prefix);
  }

  /// Plain grouped number without a symbol, e.g. "1,234.50".
  static String number(Money money) =>
      _formatDecimal(money.amount, decimals: money.currency.scale, prefix: '');

  static String _formatDecimal(
    Decimal value, {
    required int decimals,
    required String prefix,
    bool signed = false,
  }) {
    final negative = value < Decimal.zero;
    final fixed = value.abs().toStringAsFixed(decimals);
    final dot = fixed.indexOf('.');
    final intPart = dot < 0 ? fixed : fixed.substring(0, dot);
    final frac = dot < 0 ? '' : fixed.substring(dot);
    final grouped = StringBuffer();
    for (var i = 0; i < intPart.length; i++) {
      if (i > 0 && (intPart.length - i) % 3 == 0) grouped.write(',');
      grouped.write(intPart[i]);
    }
    final sign = negative ? '-' : (signed && value > Decimal.zero ? '+' : '');
    return '$sign$prefix$grouped$frac';
  }
}

/// Parses an amount field for [currency]; returns an error message or null.
String? validateAmount(
  String? input,
  Currency currency, {
  bool allowZero = false,
  bool allowNegative = false,
}) {
  if (input == null || input.trim().isEmpty) return 'Enter an amount';
  final money = Money.tryParse(input, currency);
  if (money == null) {
    return currency.scale == 0
        ? 'Enter a whole number'
        : 'Enter a number with at most ${currency.scale} decimals';
  }
  if (!allowNegative && money.isNegative) return 'Enter a positive amount';
  if (!allowZero && money.isZero) return 'Enter an amount greater than zero';
  return null;
}
