import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

part 'savings_tick_doc.cocoon.dart';

/// One ticked box of an ipon challenge, with id `<challengeId>-<slot>`. When
/// it moved money, its transfer has the id `ipon-<this id>`.
@Collection('savings_ticks')
@Index(['challengeId'])
@Index(['createdAt'])
class SavingsTickDoc {
  const SavingsTickDoc({
    required this.challengeId,
    required this.slot,
    required this.amountMinor,
    required this.currency,
    this.moved = false,
    required this.createdAt,
  });

  final String challengeId;

  /// The box's number, from 1.
  final int slot;

  /// Minor units of [currency].
  final int amountMinor;

  /// ISO 4217.
  final String currency;

  /// Whether ticking it recorded a transfer.
  final bool moved;
  final DateTime createdAt;
}
