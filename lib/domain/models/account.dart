import 'package:equatable/equatable.dart';

import '../money/money.dart';

enum AccountType { bank, wallet, cash, broker }

class Account extends Equatable {
  const Account({
    required this.id,
    required this.name,
    required this.type,
    required this.balance,
    required this.iconKey,
    required this.colorHex,
  });

  final String id;
  final String name;
  final AccountType type;

  /// Current balance in the account's own currency.
  final Money balance;
  final String iconKey;
  final int colorHex;

  Currency get currency => balance.currency;

  Account copyWith({
    String? id,
    String? name,
    AccountType? type,
    Money? balance,
    String? iconKey,
    int? colorHex,
  }) {
    return Account(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      balance: balance ?? this.balance,
      iconKey: iconKey ?? this.iconKey,
      colorHex: colorHex ?? this.colorHex,
    );
  }

  @override
  List<Object?> get props => [id, name, type, balance, iconKey, colorHex];
}
