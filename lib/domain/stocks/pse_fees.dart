import '../money/money.dart';

/// Philippine broker fees for one trade, exact in [Decimal] and rounded to
/// centavos (half-even) only where they become money.
class TradeFees {
  const TradeFees._({
    required this.grossTrade,
    required this.commissionWithVat,
    required this.otherFees,
    required this.salesTax,
    required this.total,
    required this.isBuy,
  });

  /// Computes the fees for [shares] at per-share [price] (scale ≤ 4).
  factory TradeFees.compute({
    required int shares,
    required Decimal price,
    required bool isBuy,
  }) {
    final gross = price * Decimal.fromInt(shares);
    final commission = gross * _commissionRate;
    final commissionWithVat = commission + commission * _vatRate;
    final otherFees = gross * _otherFeesRate; // PSE 0.01% + SCCP 0.005%
    final salesTax = isBuy ? Decimal.zero : gross * _salesTaxRate;
    final total = isBuy
        ? gross + commissionWithVat + otherFees
        : gross - commissionWithVat - otherFees - salesTax;
    Money php(Decimal v) => Money.rounded(v, Currency.php);
    return TradeFees._(
      grossTrade: php(gross),
      commissionWithVat: php(commissionWithVat),
      otherFees: php(otherFees),
      salesTax: php(salesTax),
      total: php(total),
      isBuy: isBuy,
    );
  }

  static final _commissionRate = Decimal.parse('0.0025');
  static final _vatRate = Decimal.parse('0.12');
  static final _otherFeesRate = Decimal.parse('0.00015');
  static final _salesTaxRate = Decimal.parse('0.001');

  /// Estimated fees to sell [gross] worth of shares, exact.
  static Decimal estimatedSellFees(Decimal gross) {
    final commission = gross * _commissionRate;
    return commission +
        commission * _vatRate +
        gross * _otherFeesRate +
        gross * _salesTaxRate;
  }

  final Money grossTrade;
  final Money commissionWithVat;
  final Money otherFees;

  /// Sell only; zero for buys.
  final Money salesTax;

  /// Total cost (buy) or net proceeds (sell). This is the amount that moves
  /// the account balance. It is the exact total rounded once, so it can
  /// differ by a centavo from the sum of the rounded components.
  final Money total;
  final bool isBuy;
}

/// Parses a user-entered per-share price: positive, at most [kPriceScale]
/// decimals. Returns null when invalid.
Decimal? parsePrice(String input) {
  final value = Decimal.tryParse(input.replaceAll(',', '').trim());
  if (value == null || value <= Decimal.zero) return null;
  if (!MoneyCodec.fitsScale(value, scale: kPriceScale)) return null;
  return value;
}
