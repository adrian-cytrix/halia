/// "1st", "2nd", "3rd", "4th" … "31st".
String ordinal(int n) {
  final teen = n % 100 >= 11 && n % 100 <= 13;
  final suffix = teen
      ? 'th'
      : switch (n % 10) {
          1 => 'st',
          2 => 'nd',
          3 => 'rd',
          _ => 'th',
        };
  return '$n$suffix';
}

/// The next date on or after [from] that falls on [day] of a month. In a
/// shorter month a day past its end falls on the month's last day.
/// The next payment for a loan due on [day] each month whose first
/// payment is [first]: [first] itself until it has passed.
DateTime loanNextDue(int day, DateTime? first, DateTime from) {
  final today = DateTime(from.year, from.month, from.day);
  if (first != null) {
    final f = DateTime(first.year, first.month, first.day);
    if (!f.isBefore(today)) return f;
  }
  return nextDueDate(day, from);
}

DateTime nextDueDate(int day, DateTime from) {
  DateTime inMonth(int y, int m) {
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, day > last ? last : day);
  }

  final today = DateTime(from.year, from.month, from.day);
  final here = inMonth(from.year, from.month);
  return here.isBefore(today) ? inMonth(from.year, from.month + 1) : here;
}
