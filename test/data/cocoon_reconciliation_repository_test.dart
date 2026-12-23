import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/repositories/cocoon_account_repository.dart';
import 'package:halia/data/repositories/cocoon_reconciliation_repository.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/ledger/account_ledger.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/money/money.dart';

import 'cocoon_test_db.dart';

void main() {
  Money m(String s) => Money.parse(s, Currency.php);
  final clock = FixedClock(DateTime.utc(2026, 12, 5, 8));
  late TestDb t;
  late CocoonReconciliationRepository repo;
  late CocoonAccountRepository accounts;

  LedgerEntry entry(String id, String amount) => LedgerEntry(
    kind: LedgerKind.expense,
    id: id,
    date: DateTime(2026, 11, 3),
    amount: m(amount),
  );

  Future<String> openId() async =>
      (await repo.watchReconciliations('a1').first).first.id;
  Future<Money> balance() async =>
      (await accounts.watchAccounts().first).first.balance;

  setUp(() async {
    t = await TestDb.open();
    repo = CocoonReconciliationRepository(t.db, clock);
    accounts = CocoonAccountRepository(t.db, clock);
    for (final (id, name) in [('a1', 'Bank'), ('a2', 'Other')]) {
      await accounts.addAccount(
        Account(
          id: id,
          name: name,
          type: AccountType.bank,
          balance: m('1000'),
          iconKey: 'building-bank',
          colorHex: 0xFF000000,
        ),
      );
    }
  });

  tearDown(() => t.close());

  Future<void> start([DateTime? date]) => repo.start(
    accountId: 'a1',
    statementDate: date ?? DateTime(2026, 11, 30),
    endingBalance: m('990'),
  );

  test('starts one at a time, and corrects its statement', () async {
    await start();
    final r = (await repo.watchReconciliations('a1').first).single;
    expect(r.isOpen, isTrue);
    expect(r.statementDate, DateTime(2026, 11, 30));
    expect(r.endingBalance, m('990'));
    expect(await repo.watchReconciliations('a2').first, isEmpty);
    await expectLater(start(), throwsA(isA<ValidationFailure>()));

    await repo.updateStatement(
      r.id,
      statementDate: DateTime(2026, 11, 29),
      endingBalance: m('-5.25'),
    );
    final fixed = (await repo.watchReconciliations('a1').first).single;
    expect(fixed.statementDate, DateTime(2026, 11, 29));
    expect(fixed.endingBalance, m('-5.25'));
  });

  test('refuses a missing account and another currency', () async {
    await expectLater(
      repo.start(
        accountId: 'gone',
        statementDate: DateTime(2026, 11, 30),
        endingBalance: m('1'),
      ),
      throwsA(isA<NotFoundFailure>()),
    );
    await expectLater(
      repo.start(
        accountId: 'a1',
        statementDate: DateTime(2026, 11, 30),
        endingBalance: Money.parse('1', Currency.usd),
      ),
      throwsA(isA<ValidationFailure>()),
    );
  });

  test('ticks, unticks, and discards without touching balances', () async {
    await start();
    final id = await openId();
    await repo.setCleared(id, [
      entry('e1', '-10'),
      entry('e2', '-20'),
    ], cleared: true);
    final ticks = await repo.watchCleared('a1').first;
    expect(ticks.map((c) => (c.entryKey, c.amount)).toSet(), {
      ('expense:e1', m('-10')),
      ('expense:e2', m('-20')),
    });
    await repo.setCleared(id, [entry('e2', '-20')], cleared: false);
    expect(await repo.watchCleared('a1').first, hasLength(1));
    await repo.discard(id);
    expect(await repo.watchCleared('a1').first, isEmpty);
    expect(await repo.watchReconciliations('a1').first, isEmpty);
    expect(await balance(), m('1000'));
  });

  test(
    'finishing keeps what was ticked, at its latest amount, and adjusts',
    () async {
      await start();
      final id = await openId();
      await repo.setCleared(id, [
        entry('e1', '-10'),
        entry('gone', '-1'),
      ], cleared: true);
      await repo.finish(
        id,
        ticked: [entry('e1', '-12')],
        adjustment: m('-10.50'),
      );
      final r = (await repo.watchReconciliations('a1').first).single;
      expect(r.isOpen, isFalse);
      expect(r.adjustment, m('-10.50'));
      final tick = (await repo.watchCleared('a1').first).single;
      expect(tick.entryKey, 'expense:e1');
      expect(tick.amount, m('-12'));
      expect(await balance(), m('989.50'));

      // Closed: no more ticking, finishing or discarding.
      for (final act in [
        () => repo.setCleared(id, [entry('e3', '-1')], cleared: true),
        () => repo.finish(id, ticked: const [], adjustment: m('0')),
        () => repo.discard(id),
      ]) {
        await expectLater(act(), throwsA(isA<ValidationFailure>()));
      }
      expect(await balance(), m('989.50'));
    },
  );

  test('a new statement must be later than the finished one', () async {
    await start();
    await repo.finish(await openId(), ticked: const [], adjustment: m('0'));
    await expectLater(start(), throwsA(isA<ValidationFailure>()));
    await start(DateTime(2026, 12, 4));
    final open = await openId();
    await expectLater(
      repo.updateStatement(
        open,
        statementDate: DateTime(2026, 11, 30),
        endingBalance: m('1'),
      ),
      throwsA(isA<ValidationFailure>()),
    );
  });

  test('an open one leaves what a finished one holds alone', () async {
    await start();
    final first = await openId();
    await repo.finish(first, ticked: [entry('e1', '-10')], adjustment: m('0'));
    await start(DateTime(2026, 12, 4));
    await repo.setCleared(await openId(), [entry('e1', '-10')], cleared: false);
    await repo.setCleared(await openId(), [entry('e1', '-10')], cleared: true);
    expect(
      (await repo.watchCleared('a1').first).single.reconciliationId,
      first,
    );
  });

  test('reopens only the latest, and takes its adjustment back', () async {
    await start();
    final first = await openId();
    await repo.finish(
      first,
      ticked: [entry('e1', '-10')],
      adjustment: m('-10'),
    );
    await start(DateTime(2026, 12, 4));
    await expectLater(repo.reopen(first), throwsA(isA<ValidationFailure>()));
    final second = await openId();
    await repo.finish(second, ticked: const [], adjustment: m('3'));
    expect(await balance(), m('993'));
    await expectLater(repo.reopen(first), throwsA(isA<ValidationFailure>()));

    await repo.reopen(second);
    expect(await balance(), m('990'));
    await repo.discard(second);
    await repo.reopen(first);
    expect(await balance(), m('1000'));
    final r = (await repo.watchReconciliations('a1').first).single;
    expect(r.isOpen, isTrue);
    expect(r.adjustment, m('0'));
    expect(await repo.watchCleared('a1').first, hasLength(1));
  });

  test('deleting the account removes its reconciliations', () async {
    await start();
    await repo.setCleared(await openId(), [entry('e1', '-10')], cleared: true);
    await accounts.deleteAccount('a1');
    expect(await repo.watchReconciliations('a1').first, isEmpty);
    expect(await repo.watchCleared('a1').first, isEmpty);
  });
}
