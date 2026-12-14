import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/cocoon/docs/docs.dart';
import 'package:halia/data/cocoon/fixups/recover_past_transfers.dart';
import 'package:halia/data/repositories/cocoon_account_repository.dart';
import 'package:halia/data/repositories/cocoon_expense_repository.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/models/expense.dart';
import 'package:halia/domain/money/money.dart';

import 'cocoon_test_db.dart';

void main() {
  late TestDb t;
  late CocoonAccountRepository accountsRepo;
  final clock = FixedClock(DateTime.utc(2026, 11, 22, 15));
  Money m(String s) => Money.parse(s, Currency.php);

  setUp(() async {
    t = await TestDb.open();
    accountsRepo = CocoonAccountRepository(t.db, clock);
    for (final (id, name, bal) in [
      ('a1', 'Cash', '100.00'),
      ('a2', 'Bank', '0.00'),
    ]) {
      await accountsRepo.addAccount(
        Account(
          id: id,
          name: name,
          type: AccountType.cash,
          balance: m(bal),
          iconKey: 'cash',
          colorHex: 0,
        ),
      );
    }
  });
  tearDown(() => t.close());

  /// What a transfer looked like before they were recorded: one commit
  /// that wrote the sender, then the receiver.
  Future<void> oldTransfer(String from, String to, String amount) async {
    final col = t.db.collection(accounts);
    final f = (await col.doc(from).get())!.data;
    final r = (await col.doc(to).get())!.data;
    final batch = t.db.batch()
      ..set(
        col.doc(from),
        f.copyWith(balanceMinor: f.balanceMinor - m(amount).minor),
      )
      ..set(
        col.doc(to),
        r.copyWith(balanceMinor: r.balanceMinor + m(amount).minor),
      );
    await batch.commit();
  }

  Future<int> balance(String id) async =>
      (await t.db.collection(accounts).doc(id).get())!.data.balanceMinor;

  test('lists old transfers with their accounts and direction, once', () async {
    await oldTransfer('a1', 'a2', '30.00');
    await CocoonExpenseRepository(t.db, clock).addExpense(
      Expense(
        id: 'e1',
        amount: m('5.00'),
        categoryId: 'c1',
        date: DateTime.utc(2026, 11, 22),
        budgetId: '',
        accountId: 'a2',
      ),
    );
    await oldTransfer('a2', 'a1', '10.00');
    // Recorded the new way: not recovered a second time.
    await accountsRepo.transfer(fromId: 'a1', toId: 'a2', amount: m('1.00'));

    await RecoverPastTransfers.runOnce(t.db);
    await RecoverPastTransfers.runOnce(t.db);

    final list = await accountsRepo.watchTransfers().first;
    final recovered = [
      for (final x in list)
        if (x.id.startsWith(RecoverPastTransfers.idPrefix)) x,
    ]..sort((a, b) => a.date.compareTo(b.date));
    expect(list, hasLength(3));
    expect(recovered.map((x) => (x.fromAccountId, x.toAccountId, x.amount)), [
      ('a1', 'a2', m('0.00')),
      ('a2', 'a1', m('0.00')),
    ]);
    expect(await balance('a1'), 7900);
    expect(await balance('a2'), 1600);
  });

  test('deleting a recovered transfer changes no balance', () async {
    await oldTransfer('a1', 'a2', '30.00');
    await RecoverPastTransfers.runOnce(t.db);
    final id = (await accountsRepo.watchTransfers().first).single.id;
    await accountsRepo.deleteTransfer(id);
    expect(await balance('a1'), 7000);
    expect(await balance('a2'), 3000);
  });

  test('a recovered transfer can be dated, filled in and removed without '
      'touching balances', () async {
    await oldTransfer('a1', 'a2', '30.00');
    await RecoverPastTransfers.runOnce(t.db);
    final id = (await accountsRepo.watchTransfers().first).single.id;
    // As if the amount was filled in later.
    final ref = t.db.collection(transfers).doc(id);
    final doc = (await ref.get())!.data;
    await ref.set(
      TransferDoc(
        fromAccountId: doc.fromAccountId,
        toAccountId: doc.toAccountId,
        amountMinor: 3000,
        currency: doc.currency,
        occurredAt: doc.occurredAt,
        occurredOn: doc.occurredOn,
        createdAt: doc.createdAt,
        updatedAt: doc.updatedAt,
      ),
    );
    await accountsRepo.updateTransferDetails(
      id,
      date: DateTime(2026, 11, 21),
      note: ' Rent ',
    );
    final edited = (await accountsRepo.watchTransfers().first).single;
    expect(edited.date, DateTime(2026, 11, 21));
    expect(edited.note, 'Rent');
    expect(edited.amount, m('30.00'));

    await accountsRepo.deleteTransfer(id);
    expect(await balance('a1'), 7000);
    expect(await balance('a2'), 3000);
    expect(await accountsRepo.watchTransfers().first, isEmpty);
  });
}
