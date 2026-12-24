import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/core/dragonfi_client.dart';
import 'package:halia/data/core/philstocks_client.dart';
import 'package:halia/data/repositories/cocoon_account_repository.dart';
import 'package:halia/data/repositories/cocoon_expense_repository.dart';
import 'package:halia/data/repositories/cocoon_income_repository.dart';
import 'package:halia/data/repositories/cocoon_loan_repository.dart';
import 'package:halia/data/repositories/cocoon_reconciliation_repository.dart';
import 'package:halia/data/repositories/cocoon_stock_repository.dart';
import 'package:halia/data/statements/pdf_statement_reader.dart';
import 'package:halia/domain/clock.dart';
import 'package:halia/domain/ledger/statement_matcher.dart';
import 'package:halia/domain/ledger/statement_parser.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/models/expense.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/presentation/bloc/ledger/ledger_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'cocoon_test_db.dart';

class _Market extends Mock implements DragonFiClient {}

class _Board extends Mock implements PhilstocksClient {}

/// The whole path on a real database file: records, a PDF statement, the
/// matches, an adjustment, and reopening.
void main() {
  Money m(String s) => Money.parse(s, Currency.php);

  test('reconciles an account against a PDF statement', () async {
    final t = await TestDb.open();
    addTearDown(t.close);
    final clock = FixedClock(DateTime(2026, 12, 5, 8));
    final accounts = CocoonAccountRepository(t.db, clock);
    final expenses = CocoonExpenseRepository(t.db, clock);
    for (final (id, name, balance) in [
      ('bank', 'Bank', '1560.32'),
      ('cash', 'Cash', '9000'),
    ]) {
      await accounts.addAccount(
        Account(
          id: id,
          name: name,
          type: AccountType.bank,
          balance: m(balance),
          iconKey: 'wallet',
          colorHex: 0,
        ),
      );
    }
    await accounts.transfer(
      fromId: 'cash',
      toId: 'bank',
      amount: m('8500'),
      date: DateTime(2026, 11, 2),
    );
    for (final (id, day, amount) in [
      ('meralco', 6, '2310.45'),
      ('atm', 30, '1000'),
    ]) {
      await expenses.addExpense(
        Expense(
          id: id,
          amount: m(amount),
          categoryId: 'c',
          date: DateTime(2026, 11, day),
          budgetId: '',
          accountId: 'bank',
        ),
      );
    }

    final bloc = LedgerBloc(
      accounts,
      expenses,
      CocoonIncomeRepository(t.db, clock),
      CocoonLoanRepository(t.db, clock),
      CocoonStockRepository(t.db, clock, _Market(), _Board()),
      CocoonReconciliationRepository(t.db, clock),
      clock,
    )..add(const LoadLedger('bank'));
    addTearDown(bloc.close);
    Future<LedgerLoaded> until(bool Function(LedgerLoaded s) ok) async {
      final now = bloc.state;
      if (now is LedgerLoaded && ok(now)) return now;
      return await bloc.stream
              .firstWhere((s) => s is LedgerLoaded && ok(s))
              .timeout(const Duration(seconds: 10))
          as LedgerLoaded;
    }

    final reading = StatementParser.parse(
      await PdfStatementReader().readPdf(
        File('test/fixtures/statement.pdf').readAsBytesSync(),
      ),
      currency: Currency.php,
      today: clock.now(),
    );
    await until((s) => s.sheet.ledger.rows.length == 3);
    bloc.add(
      StartReconciling(
        statementDate: reading.endDate!,
        endingBalance: reading.endingBalance!,
      ),
    );
    var s = await until((s) => s.sheet.open != null);
    expect(s.sheet.beginning, m('1560.32'));

    final match = StatementMatch.of(reading.lines, s.sheet.ledger.entries);
    expect(match.missing.map((l) => l.description), [
      'Interest earned',
      'InstaPay fee',
    ]);
    bloc.add(TickEntries(match.matchedKeys, ticked: true));
    s = await until((s) => s.sheet.ticked.length == 3);
    expect(s.sheet.difference, m('-13.73'));

    bloc.add(const FinishReconciling(adjust: true));
    s = await until(
      (s) =>
          s.sheet.last != null &&
          s.sheet.drift.isZero &&
          s.sheet.ledger.account.balance == m('6736.14'),
    );
    expect(s.failure, isNull);
    expect(s.sheet.open, isNull);
    expect(s.sheet.ledger.opening, m('1560.32'));
    expect(s.sheet.ledger.rows.last.balance, m('6736.14'));

    bloc.add(ReopenReconciliation(s.sheet.last!.id));
    s = await until(
      (s) =>
          s.sheet.open != null &&
          s.sheet.ledger.account.balance == m('6749.87'),
    );
    expect(s.sheet.ticked, hasLength(3));
  });
}
