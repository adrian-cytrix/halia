import 'dart:typed_data';

import 'package:cocoon/cocoon.dart';

import '../../../domain/models/account.dart';

part 'account_doc.cocoon.dart';

@Collection('accounts')
class AccountDoc {
  const AccountDoc({
    required this.name,
    this.type = AccountType.bank,
    required this.balanceMinor,
    required this.currency,
    this.iconKey = 'wallet',
    this.colorHex = 0xFF000000,
    required this.createdAt,
    required this.updatedAt,
  });

  @Indexed()
  final String name;
  final AccountType type;

  /// Minor units of [currency].
  @Mirrored()
  final int balanceMinor;

  /// ISO 4217.
  @Mirrored()
  final String currency;
  final String iconKey;
  final int colorHex;
  final DateTime createdAt;
  final DateTime updatedAt;

  AccountDoc copyWith({
    String? name,
    AccountType? type,
    int? balanceMinor,
    String? currency,
    String? iconKey,
    int? colorHex,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => AccountDoc(
    name: name ?? this.name,
    type: type ?? this.type,
    balanceMinor: balanceMinor ?? this.balanceMinor,
    currency: currency ?? this.currency,
    iconKey: iconKey ?? this.iconKey,
    colorHex: colorHex ?? this.colorHex,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}
