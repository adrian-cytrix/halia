import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

part 'asset_doc.cocoon.dart';

/// Something the user owns and depreciates, like a laptop or a fridge.
///
/// Only cost, purchase date and useful life are stored; accumulated
/// depreciation and net value are computed from them (straight line), so
/// they never drift.
@Collection('assets')
@Index(['-acquiredAt'])
@Index(['expenseId'])
class AssetDoc {
  const AssetDoc({
    required this.name,
    required this.costMinor,
    required this.currency,
    required this.acquiredAt,
    required this.usefulLifeMonths,
    this.expenseId = '',
    this.note = '',
    this.soldOn = 0,
    this.saleProceedsMinor = 0,
    this.saleIncomeId = '',
    required this.createdAt,
    required this.updatedAt,
  });

  final String name;

  /// Purchase cost, minor units of [currency].
  final int costMinor;

  /// ISO 4217.
  final String currency;

  /// UTC instant of purchase; depreciation counts full months from here.
  final DateTime acquiredAt;
  final int usefulLifeMonths;

  /// The expense that paid for it (by the user or a lender); empty for
  /// things owned before, which moved no cash.
  final String expenseId;
  final String note;

  /// Local day it was sold or disposed of, as yyyymmdd; 0 while still owned.
  /// Depreciation stops on this day.
  final int soldOn;

  /// What it sold for, minor units of [currency] (0 if thrown away).
  final int saleProceedsMinor;

  /// The income that put the proceeds into an account; empty when none.
  final String saleIncomeId;
  final DateTime createdAt;
  final DateTime updatedAt;
}
