import '../models/stock_transaction.dart';
import '../money/money.dart';
import 'pse_fees.dart';

/// Portfolio figures derived from the trade history, exact in [Decimal].
class Portfolio {
  Portfolio(List<StockTransaction> transactions, {DateTime? now})
    : _sorted = List.of(transactions)..sort((a, b) => a.date.compareTo(b.date)),
      _now = now ?? DateTime.now();

  final List<StockTransaction> _sorted;
  final DateTime _now;

  static final _php = Currency.php;

  /// Net shares held per symbol (buys − sells), positive holdings only.
  late final Map<String, int> holdings = () {
    final h = <String, int>{};
    for (final t in _sorted) {
      h[t.symbol] = (h[t.symbol] ?? 0) + (t.isBuy ? t.shares : -t.shares);
    }
    return Map<String, int>.unmodifiable(
      Map.fromEntries(h.entries.where((e) => e.value > 0)),
    );
  }();

  /// Runs the average-cost ledger. Returns remaining cost per symbol, shares
  /// per symbol, and realized gain this year (all exact).
  late final ({
    Map<String, Decimal> cost,
    Map<String, int> shares,
    Decimal realizedThisYear,
  })
  _ledger = () {
    final cost = <String, Decimal>{};
    final shares = <String, int>{};
    var realized = Decimal.zero;
    for (final t in _sorted) {
      final c = cost[t.symbol] ?? Decimal.zero;
      final s = shares[t.symbol] ?? 0;
      if (t.isBuy) {
        cost[t.symbol] = c + t.totalWithFees.amount;
        shares[t.symbol] = s + t.shares;
      } else if (s > 0) {
        // Exact cost of the sold shares: c * sold / s.
        final soldCost = ((c * Decimal.fromInt(t.shares)) / Decimal.fromInt(s))
            .toDecimal(scaleOnInfinitePrecision: 12);
        if (t.date.year == _now.year) {
          realized += t.totalWithFees.amount - soldCost;
        }
        cost[t.symbol] = c - soldCost;
        shares[t.symbol] = s - t.shares;
      }
    }
    return (cost: cost, shares: shares, realizedThisYear: realized);
  }();

  /// Fee-inclusive average cost per share for held symbols, at
  /// [kPriceScale] (half-even).
  late final Map<String, Decimal> averageCost = () {
    final result = <String, Decimal>{};
    for (final sym in holdings.keys) {
      final s = _ledger.shares[sym] ?? 0;
      if (s > 0) {
        result[sym] = MoneyCodec.divide(
          _ledger.cost[sym] ?? Decimal.zero,
          Decimal.fromInt(s),
          scale: kPriceScale,
        );
      }
    }
    return Map<String, Decimal>.unmodifiable(result);
  }();

  /// Cost basis of the shares held now.
  Money get totalInvested {
    var total = Decimal.zero;
    for (final sym in holdings.keys) {
      total += _ledger.cost[sym] ?? Decimal.zero;
    }
    return Money.rounded(total, _php);
  }

  /// Realized gain/loss for sells this calendar year.
  Money get realizedGainLossYtd =>
      Money.rounded(_ledger.realizedThisYear, _php);

  /// Unrealized gain/loss at [latestPrices], net of estimated sell fees.
  Money unrealizedGainLoss(Map<String, Decimal> latestPrices) {
    var total = Decimal.zero;
    for (final MapEntry(key: sym, value: shares) in holdings.entries) {
      final price = latestPrices[sym];
      if (price == null || price <= Decimal.zero) continue;
      final gross = price * Decimal.fromInt(shares);
      total +=
          gross -
          (_ledger.cost[sym] ?? Decimal.zero) -
          TradeFees.estimatedSellFees(gross);
    }
    return Money.rounded(total, _php);
  }

  /// Market value of the holdings at [latestPrices] (gross).
  Money marketValue(Map<String, Decimal> latestPrices) {
    var total = Decimal.zero;
    for (final MapEntry(key: sym, value: shares) in holdings.entries) {
      final price = latestPrices[sym];
      if (price == null) continue;
      total += price * Decimal.fromInt(shares);
    }
    return Money.rounded(total, _php);
  }
}
