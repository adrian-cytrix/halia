import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/cocoon/fixups/relabel_to_php.dart';
import 'package:halia/data/repositories/cocoon_account_repository.dart';
import 'package:halia/data/repositories/cocoon_expense_repository.dart';
import 'package:halia/data/repositories/cocoon_settings_repository.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/models/expense.dart';
import 'package:halia/domain/money/money.dart';

import 'cocoon_test_db.dart';

void main() {
  late TestDb t;
  final clock = FixedClock(DateTime.utc(2026, 11, 22));
  setUp(() async => t = await TestDb.open());
  tearDown(() => t.close());

  Account account(String id, String balance, Currency c) => Account(
    id: id,
    name: id,
    type: AccountType.bank,
    balance: Money.parse(balance, c),
    iconKey: 'wallet',
    colorHex: 0,
  );

  test('relabels USD and JPY records as PHP once, numbers unchanged', () async {
    final accounts = CocoonAccountRepository(t.db, clock);
    final expenses = CocoonExpenseRepository(t.db, clock);
    final settings = CocoonSettingsRepository(t.db);
    await settings.saveCurrency('USD');
    await accounts.addAccount(account('usd', '100.25', Currency.usd));
    await accounts.addAccount(account('jpy', '500', Currency.jpy));
    await accounts.addAccount(account('php', '10.00', Currency.php));
    await expenses.addExpense(
      Expense(
        id: 'e1',
        amount: Money.parse('0.25', Currency.usd),
        categoryId: 'food',
        date: DateTime(2026, 11, 22),
        budgetId: '',
        accountId: 'usd',
      ),
    );

    await RelabelToPhp.runOnce(t.db);

    final byId = {
      for (final a in await accounts.watchAccounts().first) a.id: a.balance,
    };
    expect(byId['usd'], Money.parse('100.00', Currency.php));
    expect(byId['jpy'], Money.parse('500.00', Currency.php));
    expect(byId['php'], Money.parse('10.00', Currency.php));
    final e = (await expenses.watchAllExpenses().first).single;
    expect(e.amount, Money.parse('0.25', Currency.php));
    expect(await settings.getCurrency(), 'PHP');

    // Now a USD-era account can receive a PHP transfer.
    await accounts.transfer(
      fromId: 'php',
      toId: 'usd',
      amount: Money.parse('5', Currency.php),
    );

    // Second run changes nothing.
    await accounts.addAccount(account('later', '1', Currency.usd));
    await RelabelToPhp.runOnce(t.db);
    final later = (await accounts.watchAccounts().first).firstWhere(
      (a) => a.id == 'later',
    );
    expect(later.currency, Currency.usd);
  });
}
