import 'package:equatable/equatable.dart';

import '../money/money.dart';

/// One month of an asset's depreciation history.
typedef DepreciationRow = ({
  DateTime date,
  Money depreciation,
  Money accumulated,
  Money net,
});

/// Something the user owns, depreciated straight-line by whole months over
/// its useful life, down to zero.
class PersonalAsset extends Equatable {
  const PersonalAsset({
    required this.id,
    required this.name,
    required this.cost,
    required this.acquiredOn,
    required this.usefulLifeMonths,
    this.expenseId = '',
    this.note = '',
    this.soldOn,
    this.saleProceeds,
    this.saleIncomeId = '',
  });

  final String id;
  final String name;
  final Money cost;
  final DateTime acquiredOn;
  final int usefulLifeMonths;

  /// The expense that paid for it; empty when it was owned before and moved
  /// no cash.
  final String expenseId;
  final String note;

  /// The day it was sold or disposed of; null while still owned.
  /// Depreciation stops here.
  final DateTime? soldOn;

  /// What it sold for; zero or null when given away or thrown out.
  final Money? saleProceeds;

  /// The income that put the proceeds into an account; empty when none.
  final String saleIncomeId;

  bool get isSold => soldOn != null;

  bool soldBy(DateTime on) => soldOn != null && !on.isBefore(soldOn!);

  /// Net book value when it was sold.
  Money? get netAtSale => soldOn == null ? null : netOn(soldOn!);

  /// Proceeds minus net book value: positive is a gain, negative a loss.
  Money? get gainOnSale => soldOn == null
      ? null
      : (saleProceeds ?? Money.zero(cost.currency)) - netOn(soldOn!);

  /// Whole months from [acquiredOn] to [on], within the useful life.
  int monthsUsed(DateTime on) {
    if (soldOn != null && on.isAfter(soldOn!)) on = soldOn!;
    var m = (on.year - acquiredOn.year) * 12 + on.month - acquiredOn.month;
    if (on.day < acquiredOn.day) m--;
    return m.clamp(0, usefulLifeMonths);
  }

  /// Depreciation so far: cost × months used ÷ useful life, to the centavo.
  Money accumulatedOn(DateTime on) {
    if (usefulLifeMonths <= 0) return Money.zero(cost.currency);
    final n = monthsUsed(on);
    if (n >= usefulLifeMonths) return cost;
    return Money.rounded(
      (cost.amount * Decimal.fromInt(n) / Decimal.fromInt(usefulLifeMonths))
          .toDecimal(scaleOnInfinitePrecision: 12),
      cost.currency,
    );
  }

  Money netOn(DateTime on) => cost - accumulatedOn(on);

  bool fullyDepreciatedOn(DateTime on) => monthsUsed(on) >= usefulLifeMonths;

  /// The date depreciation ends.
  DateTime get endsOn => _addMonths(acquiredOn, usefulLifeMonths);

  /// Month-by-month history up to [on], oldest first.
  List<DepreciationRow> scheduleUntil(DateTime on) {
    final rows = <DepreciationRow>[];
    var previous = Money.zero(cost.currency);
    for (var i = 1; i <= monthsUsed(on); i++) {
      final date = _addMonths(acquiredOn, i);
      final acc = accumulatedOn(date);
      rows.add((
        date: date,
        depreciation: acc - previous,
        accumulated: acc,
        net: cost - acc,
      ));
      previous = acc;
    }
    return rows;
  }

  static DateTime _addMonths(DateTime d, int months) {
    final m0 = d.month - 1 + months;
    final y = d.year + m0 ~/ 12;
    final m = m0 % 12 + 1;
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, d.day > last ? last : d.day);
  }

  PersonalAsset copyWith({
    String? name,
    Money? cost,
    DateTime? acquiredOn,
    int? usefulLifeMonths,
    String? expenseId,
    String? note,
    DateTime? Function()? soldOn,
    Money? Function()? saleProceeds,
    String? saleIncomeId,
  }) => PersonalAsset(
    id: id,
    name: name ?? this.name,
    cost: cost ?? this.cost,
    acquiredOn: acquiredOn ?? this.acquiredOn,
    usefulLifeMonths: usefulLifeMonths ?? this.usefulLifeMonths,
    expenseId: expenseId ?? this.expenseId,
    note: note ?? this.note,
    soldOn: soldOn == null ? this.soldOn : soldOn(),
    saleProceeds: saleProceeds == null ? this.saleProceeds : saleProceeds(),
    saleIncomeId: saleIncomeId ?? this.saleIncomeId,
  );

  @override
  List<Object?> get props => [
    id,
    name,
    cost,
    acquiredOn,
    usefulLifeMonths,
    expenseId,
    note,
    soldOn,
    saleProceeds,
    saleIncomeId,
  ];
}
