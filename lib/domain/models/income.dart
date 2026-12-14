import 'package:equatable/equatable.dart';

import '../money/money.dart';

class Income extends Equatable {
  const Income({
    required this.id,
    required this.amount,
    required this.categoryId,
    required this.date,
    this.note = '',
    required this.accountId,
    this.loanId = '',
    this.stockSymbol = '',
  });

  final String id;

  /// Positive amount received.
  final Money amount;
  final String categoryId;
  final DateTime date;
  final String note;
  final String accountId;

  /// The loan this money was borrowed on; empty when none.
  final String loanId;

  /// The stock a cash dividend came from; empty when not a dividend.
  final String stockSymbol;

  bool get isDividend => stockSymbol.isNotEmpty;

  Income copyWith({
    String? id,
    Money? amount,
    String? categoryId,
    DateTime? date,
    String? note,
    String? accountId,
    String? loanId,
    String? stockSymbol,
  }) {
    return Income(
      id: id ?? this.id,
      amount: amount ?? this.amount,
      categoryId: categoryId ?? this.categoryId,
      date: date ?? this.date,
      note: note ?? this.note,
      accountId: accountId ?? this.accountId,
      loanId: loanId ?? this.loanId,
      stockSymbol: stockSymbol ?? this.stockSymbol,
    );
  }

  @override
  List<Object?> get props => [
    id,
    amount,
    categoryId,
    date,
    note,
    accountId,
    loanId,
    stockSymbol,
  ];
}
