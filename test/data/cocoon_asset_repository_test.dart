import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/repositories/cocoon_account_repository.dart';
import 'package:halia/data/repositories/cocoon_asset_repository.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/models/personal_asset.dart';
import 'package:halia/domain/money/money.dart';

import 'cocoon_test_db.dart';

void main() {
  Money m(String s) => Money.parse(s, Currency.php);
  final clock = FixedClock(DateTime.utc(2026, 11, 29, 8));
  late TestDb t;
  late CocoonAssetRepository assets;
  late CocoonAccountRepository accounts;

  final laptop = PersonalAsset(
    id: 'as1',
    name: 'Laptop',
    cost: m('22290'),
    acquiredOn: DateTime(2026, 4, 18),
    usefulLifeMonths: 36,
  );

  setUp(() async {
    t = await TestDb.open();
    assets = CocoonAssetRepository(t.db, clock);
    accounts = CocoonAccountRepository(t.db, clock);
    await accounts.addAccount(
      Account(
        id: 'a1',
        name: 'Cash',
        type: AccountType.cash,
        balance: m('1962.94'),
        iconKey: 'wallet',
        colorHex: 0xFF000000,
      ),
    );
  });

  tearDown(() => t.close());

  test('saves, lists newest first, and moves no cash', () async {
    await assets.saveAsset(laptop);
    await assets.saveAsset(
      laptop
          .copyWith(name: 'Ref', acquiredOn: DateTime(2026, 11, 2))
          .copyId('as2'),
    );
    final all = await assets.watchAssets().first;
    expect(all.map((a) => a.name), ['Ref', 'Laptop']);
    expect(all.last, laptop);
    final cash = (await accounts.watchAccounts().first).single.balance;
    expect(cash, m('1962.94'));
  });

  test('saving again replaces, delete removes', () async {
    await assets.saveAsset(laptop);
    await assets.saveAsset(laptop.copyWith(usefulLifeMonths: 48));
    expect((await assets.watchAssets().first).single.usefulLifeMonths, 48);
    await assets.deleteAsset('as1');
    expect(await assets.watchAssets().first, isEmpty);
  });

  test('keeps the sale', () async {
    final sold = laptop.copyWith(
      soldOn: () => DateTime(2027, 4, 30),
      saleProceeds: () => m('12000'),
      saleIncomeId: 'asset-sale-as1',
    );
    await assets.saveAsset(sold);
    expect((await assets.watchAssets().first).single, sold);
    await assets.saveAsset(
      sold.copyWith(
        soldOn: () => null,
        saleProceeds: () => null,
        saleIncomeId: '',
      ),
    );
    expect((await assets.watchAssets().first).single, laptop);
  });

  test('rejects a blank name or zero cost', () async {
    await expectLater(
      assets.saveAsset(laptop.copyWith(name: ' ')),
      throwsA(isA<ValidationFailure>()),
    );
    await expectLater(
      assets.saveAsset(laptop.copyWith(cost: m('0'))),
      throwsA(isA<ValidationFailure>()),
    );
  });
}

extension on PersonalAsset {
  PersonalAsset copyId(String id) => PersonalAsset(
    id: id,
    name: name,
    cost: cost,
    acquiredOn: acquiredOn,
    usefulLifeMonths: usefulLifeMonths,
  );
}
