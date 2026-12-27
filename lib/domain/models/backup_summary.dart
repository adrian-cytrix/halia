import 'package:equatable/equatable.dart';

/// A backup the user opened, checked and ready to restore.
class BackupSummary extends Equatable {
  const BackupSummary({required this.createdAt, required this.attachmentCount});

  /// When the backup was made, in local time.
  final DateTime createdAt;

  /// How many receipts and payslips it holds.
  final int attachmentCount;

  @override
  List<Object?> get props => [createdAt, attachmentCount];
}
