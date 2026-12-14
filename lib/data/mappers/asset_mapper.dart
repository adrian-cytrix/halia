import 'package:cocoon/cocoon.dart';

import '../../domain/models/personal_asset.dart';
import '../../domain/money/money.dart';
import '../cocoon/docs/asset_doc.dart';
import 'date_mapping.dart';

extension AssetDocToDomain on DocSnapshot<AssetDoc> {
  PersonalAsset toDomain() => PersonalAsset(
    id: id,
    name: data.name,
    cost: Money.fromMinor(data.costMinor, Currency.of(data.currency)),
    acquiredOn: data.acquiredAt.toLocal(),
    usefulLifeMonths: data.usefulLifeMonths,
    expenseId: data.expenseId,
    note: data.note,
    soldOn: data.soldOn == 0
        ? null
        : DateTime(
            data.soldOn ~/ 10000,
            data.soldOn ~/ 100 % 100,
            data.soldOn % 100,
          ),
    saleProceeds: data.soldOn == 0
        ? null
        : Money.fromMinor(data.saleProceedsMinor, Currency.of(data.currency)),
    saleIncomeId: data.saleIncomeId,
  );
}

extension AssetToDoc on PersonalAsset {
  AssetDoc toDoc({required DateTime now, DateTime? createdAt}) => AssetDoc(
    name: name,
    costMinor: cost.minor,
    currency: cost.currency.code,
    acquiredAt: acquiredOn.toUtc(),
    usefulLifeMonths: usefulLifeMonths,
    expenseId: expenseId,
    note: note,
    soldOn: soldOn == null ? 0 : localYyyymmdd(soldOn!),
    saleProceedsMinor: soldOn == null ? 0 : (saleProceeds?.minor ?? 0),
    saleIncomeId: saleIncomeId,
    createdAt: (createdAt ?? now).toUtc(),
    updatedAt: now.toUtc(),
  );
}
