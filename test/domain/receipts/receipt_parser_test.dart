import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/receipts/receipt_parser.dart';

final today = DateTime(2026, 12, 18);

ReceiptReading read(String text) => ReceiptParser.parse(text, today: today);

Decimal d(String s) => Decimal.parse(s);

void main() {
  test('a fast-food receipt: total, date and shop name', () {
    final r = read('''
JOLLIBEE FOODS CORPORATION
SM Megamall, Mandaluyong City
VAT REG TIN 000-388-474-00012
OFFICIAL RECEIPT
12/15/2026 13:04 Cashier: 05
1 Chickenjoy 2pc       198.00
1 Peach Mango Pie       45.00
SUBTOTAL               243.00
VATable Sales          216.96
VAT Amount 12%          26.04
TOTAL AMOUNT DUE   ₱243.00
CASH                   500.00
CHANGE                 257.00
''');
    expect(r.total, d('243.00'));
    expect(r.date, DateTime(2026, 12, 15));
    expect(r.merchant, 'Jollibee Foods Corporation');
  });

  test('a label with its figure on the next line', () {
    final r = read('''
Mercury Drug
Date: 2026-11-30
TOTAL
1,250.75
CASH
2,000.00
''');
    expect(r.total, d('1250.75'));
    expect(r.date, DateTime(2026, 11, 30));
    expect(r.merchant, 'Mercury Drug');
  });

  test('a payslip: net pay, not gross', () {
    final r = read('''
PAYSLIP
Acme Outsourcing Inc.
Pay Date: Nov 30, 2026
Basic Pay        25,000.00
Gross Pay        27,500.00
Total Deductions  3,210.40
NET PAY          24,289.60
''');
    expect(r.total, d('24289.60'));
    expect(r.date, DateTime(2026, 11, 30));
    expect(r.merchant, 'Acme Outsourcing Inc.');
  });

  test('VAT-inclusive totals still count', () {
    expect(read('TOTAL (VAT Inclusive) 560.00\nVAT 60.00').total, d('560.00'));
  });

  test('without labels, the largest figure that is not cash or change', () {
    final r = read('Store\n12.50\n99.75\nCash 200.00');
    expect(r.total, d('99.75'));
  });

  test('day-first dates when month-first is impossible', () {
    expect(read('Date 25/11/2026').date, DateTime(2026, 11, 25));
    expect(read('5-Dec-2026').date, DateTime(2026, 12, 5));
  });

  test('future and impossible dates are ignored', () {
    expect(read('Date 12/25/2026').date, isNull);
    expect(read('Date 02/30/2026').date, isNull);
  });

  test('nothing useful gives an empty reading', () {
    expect(read('').isEmpty, isTrue);
    expect(read('Thank you! Come again').isEmpty, isTrue);
  });

  group('AI answers', () {
    ReceiptReading ai(String answer) => ReceiptParser.parseAiAnswer(
      answer,
      today: today,
      categories: const ['Food', 'Transport'],
    );

    test('reads the JSON even with words around it', () {
      final r = ai(
        'Here you go: {"total": "243.00", "date": "2026-12-15", '
        '"merchant": "Jollibee", "category": "Food"} Thanks!',
      );
      expect(r.total, d('243.00'));
      expect(r.date, DateTime(2026, 12, 15));
      expect(r.merchant, 'Jollibee');
      expect(r.category, 'Food');
    });

    test('numbers, nulls and junk are handled', () {
      expect(ai('{"total": 99.5}').total, d('99.5'));
      expect(ai('{"total": "null", "merchant": ""}').isEmpty, isTrue);
      expect(ai('no json here').isEmpty, isTrue);
      expect(ai('{broken').isEmpty, isTrue);
    });

    test('the prompt lists the categories', () {
      expect(ReceiptParser.aiPrompt(const ['Food']), contains('["Food"]'));
    });
  });
}
