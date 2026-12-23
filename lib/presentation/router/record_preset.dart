import '../../domain/money/money.dart';

/// Fields filled in ahead on a new expense, income or transfer, carried in
/// the route's query parameters. The user checks them and saves.
class RecordPreset {
  const RecordPreset({
    this.accountId = '',
    this.toAccountId = '',
    this.amount = '',
    this.date,
    this.note = '',
  });

  factory RecordPreset.fromQuery(Map<String, String> q) {
    final amount = q['amount'] ?? '';
    return RecordPreset(
      accountId: q['account'] ?? '',
      toAccountId: q['to'] ?? '',
      amount: Decimal.tryParse(amount) == null ? '' : amount,
      date: DateTime.tryParse(q['date'] ?? ''),
      note: q['note'] ?? '',
    );
  }

  /// The account money leaves or enters; the sender of a transfer.
  final String accountId;

  /// The receiver of a transfer.
  final String toAccountId;

  /// As typed in the amount field.
  final String amount;
  final DateTime? date;
  final String note;

  Map<String, String> toQuery() => {
    if (accountId.isNotEmpty) 'account': accountId,
    if (toAccountId.isNotEmpty) 'to': toAccountId,
    if (amount.isNotEmpty) 'amount': amount,
    if (date case final d?) 'date': d.toIso8601String().split('T').first,
    if (note.isNotEmpty) 'note': note,
  };
}
