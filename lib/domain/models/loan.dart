import 'package:equatable/equatable.dart';

import '../money/money.dart';

/// Money the user owes, with its totals since [openingDate].
///
/// Linked expenses are payments; linked incomes are more money borrowed.
class Loan extends Equatable {
  Loan({
    required this.id,
    required this.name,
    required this.opening,
    required this.openingDate,
    this.monthlyPayment,
    this.dueDay,
    this.firstDueDate,
    this.note = '',
    Money? added,
    Money? repaid,
  }) : added = added ?? Money.zero(opening.currency),
       repaid = repaid ?? Money.zero(opening.currency);

  final String id;
  final String name;

  /// Outstanding on [openingDate].
  final Money opening;
  final DateTime openingDate;
  final Money? monthlyPayment;

  /// Day of the month a payment is due, 1–31.
  final int? dueDay;

  /// When the first payment falls, if not on the next [dueDay].
  final DateTime? firstDueDate;
  final String note;

  /// Borrowed again after [openingDate], from linked incomes.
  final Money added;

  /// Paid back so far, from linked expenses.
  final Money repaid;

  Currency get currency => opening.currency;

  /// Total owed over the loan's tracked life.
  Money get total => opening + added;

  /// What is still outstanding. Negative means overpaid.
  Money get remaining => total - repaid;

  /// Nothing borrowed yet: no starting balance and no linked borrowing.
  bool get isEmpty => total.isZero && repaid.isZero;

  /// Paid back in full. A loan with nothing borrowed yet is not settled.
  bool get isSettled => !isEmpty && !remaining.isPositive;

  Loan copyWith({
    String? name,
    Money? opening,
    DateTime? openingDate,
    Money? Function()? monthlyPayment,
    int? Function()? dueDay,
    DateTime? Function()? firstDueDate,
    String? note,
  }) => Loan(
    id: id,
    name: name ?? this.name,
    opening: opening ?? this.opening,
    openingDate: openingDate ?? this.openingDate,
    monthlyPayment: monthlyPayment != null
        ? monthlyPayment()
        : this.monthlyPayment,
    dueDay: dueDay != null ? dueDay() : this.dueDay,
    firstDueDate: firstDueDate != null ? firstDueDate() : this.firstDueDate,
    note: note ?? this.note,
    added: added,
    repaid: repaid,
  );

  @override
  List<Object?> get props => [
    id,
    name,
    opening,
    openingDate,
    monthlyPayment,
    dueDay,
    firstDueDate,
    note,
    added,
    repaid,
  ];
}
