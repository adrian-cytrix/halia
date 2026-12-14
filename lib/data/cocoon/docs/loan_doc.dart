import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

part 'loan_doc.cocoon.dart';

/// Money the user owes.
///
/// Only the starting point is stored: what was outstanding on
/// [openingDate]. Payments and further borrowing are expenses and incomes
/// with this loan's id, summed in SQLite, so the remaining balance is never
/// stored and can't drift.
@Collection('loans')
@Index(['name'])
class LoanDoc {
  const LoanDoc({
    required this.name,
    required this.currency,
    required this.openingMinor,
    required this.openingDate,
    this.monthlyPaymentMinor = 0,
    this.dueDay = 0,
    this.firstDueDate,
    this.note = '',
    required this.createdAt,
    required this.updatedAt,
  });

  /// Who the money is owed to, e.g. "Sam" or "TikTok PayLater".
  final String name;

  /// ISO 4217.
  final String currency;

  /// Outstanding on [openingDate], minor units; covers months before the
  /// app has records.
  final int openingMinor;
  final DateTime openingDate;

  /// Expected installment, minor units; 0 when there is none.
  final int monthlyPaymentMinor;

  /// Day of the month a payment is due, 1–31; 0 when there is none.
  final int dueDay;

  /// First payment's date, when it isn't simply the next [dueDay]
  /// (a loan taken on the 11th whose first payment is next month's 15th).
  final DateTime? firstDueDate;
  final String note;
  final DateTime createdAt;
  final DateTime updatedAt;
}
