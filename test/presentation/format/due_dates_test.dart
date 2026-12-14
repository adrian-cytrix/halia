import 'package:flutter_test/flutter_test.dart';
import 'package:halia/presentation/format/due_dates.dart';

void main() {
  test('ordinals', () {
    expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 30, 31].map(ordinal), [
      '1st', '2nd', '3rd', '4th', '11th', '12th', '13th', //
      '21st', '22nd', '23rd', '30th', '31st',
    ]);
  });

  test('next due date', () {
    expect(nextDueDate(15, DateTime(2026, 11, 24)), DateTime(2026, 12, 15));
    expect(nextDueDate(30, DateTime(2026, 11, 24, 20)), DateTime(2026, 11, 30));
    expect(nextDueDate(24, DateTime(2026, 11, 24, 20)), DateTime(2026, 11, 24));
    expect(nextDueDate(31, DateTime(2027, 2, 1)), DateTime(2027, 2, 28));
    expect(nextDueDate(5, DateTime(2026, 12, 20)), DateTime(2027, 1, 5));
  });

  test('a later first payment is next due until it passes', () {
    final first = DateTime(2027, 1, 15);
    expect(loanNextDue(15, first, DateTime(2026, 12, 11)), first);
    expect(loanNextDue(15, first, DateTime(2027, 1, 15)), first);
    expect(
      loanNextDue(15, first, DateTime(2027, 1, 16)),
      DateTime(2027, 2, 15),
    );
    expect(
      loanNextDue(15, null, DateTime(2026, 12, 11)),
      DateTime(2026, 12, 15),
    );
  });
}
