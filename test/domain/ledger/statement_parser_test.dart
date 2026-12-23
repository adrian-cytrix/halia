import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/ledger/statement_parser.dart';
import 'package:halia/domain/money/money.dart';

void main() {
  final today = DateTime(2026, 12, 5);
  Money php(String v) => Money.parse(v, Currency.php);
  StatementReading read(String text, {Currency currency = Currency.php}) =>
      StatementParser.parse(text, currency: currency, today: today);
  List<String> brief(StatementReading r) => [
    for (final l in r.lines)
      '${l.date.month}/${l.date.day} ${l.directionKnown ? '' : '?'}'
          '${l.amount.amount.toStringAsFixed(2)} ${l.description}',
  ];

  group('CSV', () {
    test('one signed amount column, newest first, day-first dates', () {
      final r = read(
        '\uFEFFAccount,1234\r\n\r\n'
        'Date,Description,Amount,Balance\r\n'
        '28/11/2026,"Fee, InstaPay",-15.00,"7,736.14"\r\n'
        '03/11/2026,"From ""Cash""","8,500.00","7,751.14"\r\n',
      );
      expect(brief(r), [
        '11/3 8500.00 From "Cash"',
        '11/28 -15.00 Fee, InstaPay',
      ]);
      expect(r.endingBalance, php('7736.14'));
      expect(r.endDate, DateTime(2026, 11, 28));
    });

    test('separate debit and credit columns', () {
      final r = read(
        'Posting Date;Particulars;Debit;Credit;Running Balance\n'
        '11/03/2026;Deposit;;500.00;1500.00\n'
        '11/14/2026;Withdrawal;200.00;0.00;1300.00\n',
      );
      expect(brief(r), ['11/3 500.00 Deposit', '11/14 -200.00 Withdrawal']);
      expect(r.endingBalance, php('1300'));
    });

    test('unsigned amounts with a DR/CR column', () {
      final r = read(
        'Date,Details,Type,Amount\n'
        '2026-11-03,Salary,CR,20000\n'
        '2026-11-04,Groceries,DR,"1,250.5"\n',
      );
      expect(brief(r), ['11/3 20000.00 Salary', '11/4 -1250.50 Groceries']);
      expect(r.endingBalance, isNull);
    });

    test('unsigned amounts take their direction from the balance', () {
      final r = read(
        'Date,Details,Amount,Balance\n'
        '2026-11-03,AAA,100.00,900.00\n'
        '2026-11-04,BBB,50.00,950.00\n'
        '2026-11-05,CCC,25.00,925.00\n',
      );
      expect(brief(r), [
        '11/3 ?100.00 AAA',
        '11/4 50.00 BBB',
        '11/5 -25.00 CCC',
      ]);
    });
  });

  group('text', () {
    test('a statement with a running balance and wrapped descriptions', () {
      final r = read('''
Sample Bank
Statement period: 01 Nov 2026 to 30 Nov 2026
Date Description Debit Credit Balance
Beginning balance 1,560.32
03 Nov Transfer from
Juan 8,500.00 10,060.32
05 Nov 05 Nov Meralco 2,310.45 7,749.87
Interest 1.27 7,751.14
Page 1 of 2
Ending balance 7,751.14
''');
      expect(brief(r), [
        '11/3 8500.00 Transfer from Juan',
        '11/5 -2310.45 Meralco',
        '11/5 1.27 Interest',
      ]);
      expect(r.endingBalance, php('7751.14'));
      expect(r.endDate, DateTime(2026, 11, 30));
    });

    test('marks, brackets and words give the direction', () {
      final r = read('''
11/03/2026 Something 100.00 DR
11/04/2026 Something 100.00 CR
11/05/2026 Something (40.00)
11/06/2026 Something -₱1,040.00
11/07/2026 Something + PHP 40.00
11/08/2026 Salary for the month 40.00
11/09/2026 ATM withdrawal 40.00
11/20/2026 Something 40.00
''');
      expect(
        [for (final l in r.lines) l.amount.amount.toString()],
        ['-100', '100', '-40', '-1040', '40', '40', '-40', '40'],
      );
      expect(r.lines.last.directionKnown, isFalse);
      expect(r.lines.take(7).every((l) => l.directionKnown), isTrue);
    });

    test('an empty column printed as 0.00', () {
      final r = read('''
Nov 3, 2026 AAA 0.00 500.00 1,500.00
Nov 4, 2026 BBB 200.00 0.00 1,300.00
''');
      expect(brief(r), ['11/3 500.00 AAA', '11/4 -200.00 BBB']);
    });

    test('a date without a year never lands after the statement', () {
      final r = read('Dec 28 Coffee payment 120.00\nJan 2 Refund 20.00');
      expect(
        r.lines.map((l) => l.date),
        [DateTime(2025, 12, 28), DateTime(2026, 1, 2)].map((d) => d),
      );
    });

    test('a balance below zero', () {
      final r = read('''
Opening balance 100.00
Nov 3, 2026 AAA 150.00 -50.00
Nov 4, 2026 BBB 25.00 -25.00
''');
      expect(brief(r), ['11/3 -150.00 AAA', '11/4 25.00 BBB']);
      expect(r.endingBalance, php('-25'));
    });

    test('a currency without decimals', () {
      final r = read('2026-11-03 Deposit 1,500 11,500', currency: Currency.jpy);
      expect(r.lines.single.amount, Money.parse('1500', Currency.jpy));
    });

    test('text with no transactions reads as nothing', () {
      expect(read('Dear customer,\nThank you.').isEmpty, isTrue);
      expect(read('').isEmpty, isTrue);
    });
  });

  group('AI answer', () {
    test('keeps exact rows and drops the rest', () {
      final r = StatementParser.parseAiAnswer(
        '```json\n{"ending_date":"2026-11-30","ending_balance":"6,736.14",'
        '"transactions":[{"date":"2026-11-05","amount":-15.5,'
        '"description":"Fee"},{"date":"2026-11-03","amount":"8500.00",'
        '"description":"In"},{"date":"nope","amount":"1.00"},'
        '{"date":"2026-11-06","amount":"1.005"}]}\n```',
        currency: Currency.php,
      );
      expect(brief(r), ['11/3 8500.00 In', '11/5 -15.50 Fee']);
      expect(r.endingBalance, php('6736.14'));
      expect(r.endDate, DateTime(2026, 11, 30));
    });

    test('nonsense reads as nothing', () {
      for (final a in ['', 'Sorry, no.', '{oops}', '[1]']) {
        expect(
          StatementParser.parseAiAnswer(a, currency: Currency.php).isEmpty,
          isTrue,
        );
      }
    });
  });
}
