import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:halia/data/statements/pdf_statement_reader.dart';
import 'package:halia/domain/failures.dart';
import 'package:halia/domain/ledger/statement_parser.dart';
import 'package:halia/domain/money/money.dart';

void main() {
  final reader = PdfStatementReader();
  Uint8List file(String name) => File('test/fixtures/$name').readAsBytesSync();

  void checkSample(String text) {
    final r = StatementParser.parse(
      text,
      currency: Currency.php,
      today: DateTime(2026, 12, 5),
    );
    expect(
      [for (final l in r.lines) '${l.date.day} ${l.amount.amount}'],
      ['3 8500', '5 -2310.45', '12 1.27', '28 -15', '30 -1000'],
    );
    expect(r.lines[1].description, 'Meralco bill payment');
    expect(r.endingBalance, Money.parse('6736.14', Currency.php));
    expect(r.endDate, DateTime(2026, 11, 30));
  }

  test('reads every page, rows put back together from columns', () async {
    checkSample(await reader.readPdf(file('statement.pdf')));
  });

  test('a locked file asks for its password, then opens with it', () async {
    final locked = file('statement-locked.pdf');
    await expectLater(
      reader.readPdf(locked),
      throwsA(isA<PasswordFailure>().having((f) => f.wasTried, 'tried', false)),
    );
    await expectLater(
      reader.readPdf(locked, password: 'nope'),
      throwsA(isA<PasswordFailure>().having((f) => f.wasTried, 'tried', true)),
    );
    checkSample(await reader.readPdf(locked, password: 'sesame'));
  });

  test('a file that is no PDF fails', () async {
    await expectLater(
      reader.readPdf(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<ValidationFailure>()),
    );
  });
}
