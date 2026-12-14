import 'package:equatable/equatable.dart';

import '../money/money.dart';

class Expense extends Equatable {
  const Expense({
    required this.id,
    required this.amount,
    required this.categoryId,
    required this.date,
    this.note = '',
    required this.budgetId,
    required this.accountId,
    this.loanId = '',
    this.paidByLender = false,
  });

  final String id;

  /// Positive amount spent.
  final Money amount;
  final String categoryId;
  final DateTime date;
  final String note;

  /// Empty when the expense is not assigned to a budget.
  final String budgetId;
  final String accountId;

  /// The loan this expense pays; empty when none.
  final String loanId;

  /// The lender of [loanId] paid this directly, so it adds to the loan and
  /// comes out of no account ([accountId] is empty).
  final bool paidByLender;

  Expense copyWith({
    String? id,
    Money? amount,
    String? categoryId,
    DateTime? date,
    String? note,
    String? budgetId,
    String? accountId,
    String? loanId,
    bool? paidByLender,
  }) {
    return Expense(
      id: id ?? this.id,
      amount: amount ?? this.amount,
      categoryId: categoryId ?? this.categoryId,
      date: date ?? this.date,
      note: note ?? this.note,
      budgetId: budgetId ?? this.budgetId,
      accountId: accountId ?? this.accountId,
      loanId: loanId ?? this.loanId,
      paidByLender: paidByLender ?? this.paidByLender,
    );
  }

  @override
  List<Object?> get props => [
    id,
    amount,
    categoryId,
    date,
    note,
    budgetId,
    accountId,
    loanId,
    paidByLender,
  ];
}
