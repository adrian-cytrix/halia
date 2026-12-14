import 'package:cocoon/cocoon.dart';

import '../../domain/models/account.dart';
import '../../domain/money/money.dart';
import '../cocoon/docs/account_doc.dart';

extension AccountDocToDomain on DocSnapshot<AccountDoc> {
  Account toDomain() {
    final currency = Currency.of(data.currency);
    return Account(
      id: id,
      name: data.name,
      type: data.type,
      balance: Money.fromMinor(data.balanceMinor, currency),
      iconKey: data.iconKey,
      colorHex: data.colorHex,
    );
  }
}

extension AccountToDoc on Account {
  AccountDoc toDoc({required DateTime now, DateTime? createdAt}) => AccountDoc(
    name: name,
    type: type,
    balanceMinor: balance.minor,
    currency: balance.currency.code,
    iconKey: iconKey,
    colorHex: colorHex,
    createdAt: (createdAt ?? now).toUtc(),
    updatedAt: now.toUtc(),
  );
}
