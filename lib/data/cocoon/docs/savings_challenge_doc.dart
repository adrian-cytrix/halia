import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

import '../../../domain/models/savings_challenge.dart';

part 'savings_challenge_doc.cocoon.dart';

/// An ipon challenge. The amount of each box is computed from these fields;
/// only ticked boxes are stored (`savings_ticks`).
@Collection('savings_challenges')
@Index(['-startOn'])
class SavingsChallengeDoc {
  const SavingsChallengeDoc({
    required this.name,
    required this.method,
    required this.currency,
    required this.startOn,
    required this.endOn,
    this.dailyMinor = 0,
    this.seed = 0,
    this.fromAccountId = '',
    this.toAccountId = '',
    required this.createdAt,
    required this.updatedAt,
  });

  final String name;
  final SavingsMethod method;

  /// ISO 4217.
  final String currency;

  /// Local days as yyyymmdd, both included.
  final int startOn;
  final int endOn;

  /// Each day's amount in minor units of [currency], for a fixed challenge.
  final int dailyMinor;

  /// Fixes the order of a drawn challenge.
  final int seed;

  /// Empty when it isn't connected to accounts.
  final String fromAccountId;
  final String toAccountId;
  final DateTime createdAt;
  final DateTime updatedAt;
}
