import 'package:equatable/equatable.dart';

import '../money/money.dart';

/// Money moved from one account to another.
class Transfer extends Equatable {
  const Transfer({
    required this.id,
    required this.fromAccountId,
    required this.toAccountId,
    required this.amount,
    required this.date,
    this.note = '',
  });

  final String id;
  final String fromAccountId;
  final String toAccountId;

  /// Positive amount moved.
  final Money amount;
  final DateTime date;
  final String note;

  /// Id prefix of transfers rebuilt from the change log (see
  /// `RecoverPastTransfers`).
  static const recoveredPrefix = 'recovered-';

  /// Id prefix of transfers made by ticking a box of an ipon challenge; the
  /// rest of the id is the tick's.
  static const savingsPrefix = 'ipon-';

  /// Made before transfers were recorded; listed for History only.
  bool get isRecovered => id.startsWith(recoveredPrefix);

  @override
  List<Object?> get props => [
    id,
    fromAccountId,
    toAccountId,
    amount,
    date,
    note,
  ];
}
