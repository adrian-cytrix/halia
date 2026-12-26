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
    this.frequency = SavingsFrequency.daily,
    this.amountMinor = 0,
    this.stepMinor = 0,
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

  final SavingsFrequency frequency;

  /// The smallest amount, or every amount of a fixed challenge, and what
  /// each one adds to the one below; minor units of [currency]. 0 in a
  /// challenge from schema v14, which always counted 1, 2, 3.
  final int amountMinor;
  final int stepMinor;

  /// Fixes the order of a drawn challenge.
  final int seed;

  /// Empty when it isn't connected to accounts.
  final String fromAccountId;
  final String toAccountId;
  final DateTime createdAt;
  final DateTime updatedAt;
}
