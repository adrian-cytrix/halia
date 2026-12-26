import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/cocoon/docs/docs.dart';
import 'package:halia/data/repositories/cocoon_account_repository.dart';
import 'package:halia/data/repositories/cocoon_savings_repository.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/models/savings_challenge.dart';
import 'package:halia/domain/money/money.dart';

import 'cocoon_test_db.dart';

void main() {
  Money m(String s) => Money.parse(s, Currency.php);
  final clock = FixedClock(DateTime(2027, 1, 9, 8));
  late TestDb t;
  late CocoonSavingsRepository savings;
  late CocoonAccountRepository accounts;

  Account account(String id, String balance, {Currency? currency}) => Account(
    id: id,
    name: id,
    type: AccountType.cash,
    balance: Money.parse(balance, currency ?? Currency.php),
    iconKey: 'cash',
    colorHex: 0,
  );

  SavingsChallenge challenge({
    String name = 'Ipon 2027',
    SavingsMethod method = SavingsMethod.pairs,
    Money? amount,
    Money? step,
    SavingsFrequency frequency = SavingsFrequency.daily,
    DateTime? start,
    String from = 'cash',
    String to = 'ipon',
    DateTime? end,
  }) => SavingsChallenge(
    id: 'c1',
    name: name,
    method: method,
    currency: Currency.php,
    startOn: start ?? DateTime(2027),
    endOn: end ?? DateTime(2027, 12, 31),
    amount: amount,
    step: step,
    frequency: frequency,
    seed: 42,
    fromAccountId: from,
    toAccountId: to,
  );

  Future<Map<String, Money>> balances() async => {
    for (final a in await accounts.watchAccounts().first) a.id: a.balance,
  };
  Future<SavingsChallenge> stored() async =>
      (await savings.watchChallenges().first).single;

  setUp(() async {
    t = await TestDb.open();
    savings = CocoonSavingsRepository(t.db, clock);
    accounts = CocoonAccountRepository(t.db, clock);
    await accounts.addAccount(account('cash', '1000'));
    await accounts.addAccount(account('ipon', '0'));
  });

  tearDown(() => t.close());

  test('keeps the challenge as saved', () async {
    final c = challenge(
      frequency: SavingsFrequency.weekly,
      amount: m('20.50'),
      step: m('10'),
    );
    await savings.saveChallenge(c);
    expect(await stored(), c);
  });

  test('a tick moves its amount and records a transfer that day', () async {
    await savings.saveChallenge(challenge());
    await savings.tick('c1', 2);
    // Ticking twice moves the money once.
    await savings.tick('c1', 2);
    expect(await balances(), {'cash': m('635'), 'ipon': m('365')});
    final moved = (await accounts.watchTransfers().first).single;
    expect(moved.amount, m('365'));
    expect(moved.note, 'Ipon 2027, day 2');
    expect(moved.date, DateTime(2027, 1, 2, 12));
    expect((await stored()).ticks, {
      2: SavingsTick(amount: m('365'), moved: true),
    });
  });

  test('a day ticked ahead moves the money today', () async {
    await savings.saveChallenge(challenge());
    await savings.tick('c1', 11);
    final moved = (await accounts.watchTransfers().first).single;
    expect(moved.date, clock.now());
  });

  test('a weekly tick moves its own amount', () async {
    await savings.saveChallenge(
      challenge(
        method: SavingsMethod.up,
        frequency: SavingsFrequency.weekly,
        amount: m('50'),
        step: m('50'),
      ),
    );
    await savings.tick('c1', 2);
    expect(await balances(), {'cash': m('900'), 'ipon': m('100')});
    final moved = (await accounts.watchTransfers().first).single;
    expect(moved.note, 'Ipon 2027, 2 of 53');
    expect(moved.date, DateTime(2027, 1, 8, 12));
  });

  test('a challenge from schema v14 keeps counting 1, 2, 3', () async {
    final now = clock.now().toUtc();
    await t.db
        .collection(savings_challenges)
        .doc('c1')
        .set(
          SavingsChallengeDoc(
            name: 'Ipon 2027',
            method: SavingsMethod.up,
            currency: 'PHP',
            startOn: 20270101,
            endOn: 20271231,
            seed: 42,
            createdAt: now,
            updatedAt: now,
          ),
        );
    final c = await stored();
    expect([c.planned(1), c.planned(3)], [m('1'), m('3')]);
    expect(c.frequency, SavingsFrequency.daily);
    await savings.tick('c1', 1);
    // Its zeros aren't read as a changed plan.
    await savings.saveChallenge(challenge(name: 'New', method: c.method));
    expect((await stored()).name, 'New');
  });

  test('clearing a tick takes the transfer back', () async {
    await savings.saveChallenge(challenge());
    await savings.tick('c1', 2);
    await savings.untick('c1', 2);
    expect(await balances(), {'cash': m('1000'), 'ipon': m('0')});
    expect(await accounts.watchTransfers().first, isEmpty);
    expect((await stored()).ticks, isEmpty);
  });

  test('deleting the transfer in History clears the box', () async {
    await savings.saveChallenge(challenge());
    await savings.tick('c1', 2);
    final id = (await accounts.watchTransfers().first).single.id;
    await accounts.deleteTransfer(id);
    expect(await balances(), {'cash': m('1000'), 'ipon': m('0')});
    expect((await stored()).ticks, isEmpty);
  });

  test('a transfer to the piggy bank ticks what it covers', () async {
    await savings.saveChallenge(
      challenge(method: SavingsMethod.fixed, amount: m('50')),
    );
    Future<void> put(
      String amount, {
      String from = 'cash',
      String to = 'ipon',
    }) => accounts.transfer(fromId: from, toId: to, amount: m(amount));

    await put('50');
    expect((await stored()).ticks.keys, [9]);
    await put('150');
    expect((await stored()).ticks.keys, unorderedEquals([9, 1, 2, 3]));
    // The money moved once, by the transfers themselves.
    expect(await balances(), {'cash': m('800'), 'ipon': m('200')});
    expect(await accounts.watchTransfers().first, hasLength(2));

    await put('70');
    await put('50', from: 'ipon', to: 'cash');
    expect((await stored()).ticks, hasLength(4));
  });

  test('deleting that transfer clears its boxes; clearing a box keeps the '
      'transfer', () async {
    await savings.saveChallenge(
      challenge(method: SavingsMethod.fixed, amount: m('50')),
    );
    await accounts.transfer(fromId: 'cash', toId: 'ipon', amount: m('150'));
    await savings.untick('c1', 2);
    expect((await stored()).ticks.keys, unorderedEquals([1, 3]));
    expect(await balances(), {'cash': m('850'), 'ipon': m('150')});

    final moved = (await accounts.watchTransfers().first).single;
    await accounts.deleteTransfer(moved.id);
    expect((await stored()).ticks, isEmpty);
    expect(await balances(), {'cash': m('1000'), 'ipon': m('0')});
  });

  test('a refused transfer ticks nothing', () async {
    await savings.saveChallenge(
      challenge(method: SavingsMethod.fixed, amount: m('2000')),
    );
    await expectLater(
      accounts.transfer(fromId: 'cash', toId: 'ipon', amount: m('2000')),
      throwsA(isA<ValidationFailure>()),
    );
    expect((await stored()).ticks, isEmpty);
  });

  test('without enough money nothing is ticked or moved', () async {
    await accounts.updateAccount(account('cash', '100'));
    await savings.saveChallenge(challenge());
    await expectLater(savings.tick('c1', 2), throwsA(isA<ValidationFailure>()));
    expect(await balances(), {'cash': m('100'), 'ipon': m('0')});
    expect((await stored()).ticks, isEmpty);
    expect(await accounts.watchTransfers().first, isEmpty);
  });

  test('an unconnected challenge only keeps count', () async {
    await savings.saveChallenge(challenge(from: '', to: ''));
    await savings.tick('c1', 1);
    expect((await stored()).saved, m('1'));
    expect(await balances(), {'cash': m('1000'), 'ipon': m('0')});
    expect(await accounts.watchTransfers().first, isEmpty);
    // Connecting later never moves what was counted before.
    await savings.saveChallenge(challenge());
    await savings.untick('c1', 1);
    expect(await balances(), {'cash': m('1000'), 'ipon': m('0')});
  });

  test('the plan is fixed once a box is ticked; name and accounts '
      'are not', () async {
    await savings.saveChallenge(challenge());
    await savings.tick('c1', 1);
    await expectLater(
      savings.saveChallenge(challenge(method: SavingsMethod.up)),
      throwsA(isA<ValidationFailure>()),
    );
    await savings.saveChallenge(challenge(name: 'Bakasyon', from: '', to: ''));
    final c = await stored();
    expect(c.name, 'Bakasyon');
    expect(c.connected, isFalse);
    expect(c.ticks, hasLength(1));
  });

  test('deleting a challenge keeps its transfers and balances', () async {
    await savings.saveChallenge(challenge());
    await savings.tick('c1', 2);
    await savings.deleteChallenge('c1');
    expect(await savings.watchChallenges().first, isEmpty);
    expect(await balances(), {'cash': m('635'), 'ipon': m('365')});
    // The transfer can still be deleted on its own.
    final id = (await accounts.watchTransfers().first).single.id;
    await accounts.deleteTransfer(id);
    expect(await balances(), {'cash': m('1000'), 'ipon': m('0')});
  });

  test('refuses what makes no sense', () async {
    await accounts.addAccount(account('usd', '50', currency: Currency.usd));
    for (final bad in [
      challenge(name: ' '),
      challenge(to: ''),
      challenge(to: 'cash'),
      challenge(to: 'usd'),
      challenge(end: DateTime(2026, 12, 31)),
      challenge(end: DateTime(2032, 12, 31)),
      challenge(amount: m('0')),
      challenge(step: m('0')),
      challenge(
        frequency: SavingsFrequency.twiceMonthly,
        end: DateTime(2027, 1, 14),
      ),
    ]) {
      await expectLater(
        savings.saveChallenge(bad),
        throwsA(isA<ValidationFailure>()),
      );
    }
    await savings.saveChallenge(challenge());
    await expectLater(
      savings.tick('c1', 366),
      throwsA(isA<ValidationFailure>()),
    );
  });
}
