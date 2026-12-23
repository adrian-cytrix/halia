import 'dart:convert';

import 'package:equatable/equatable.dart';

import '../money/money.dart';

/// One transaction read off a bank statement.
class StatementLine extends Equatable {
  const StatementLine({
    required this.date,
    required this.amount,
    required this.description,
    this.directionKnown = true,
  });

  final DateTime date;

  /// Negative for money out. When [directionKnown] is false the statement
  /// didn't say which way it went and this is positive.
  final Money amount;
  final String description;
  final bool directionKnown;

  @override
  List<Object?> get props => [date, amount, description, directionKnown];
}

/// What could be read off a statement. The user checks it: any of it can be
/// missing or misread.
class StatementReading extends Equatable {
  const StatementReading({
    this.lines = const [],
    this.endingBalance,
    this.endDate,
  });

  /// Oldest first.
  final List<StatementLine> lines;
  final Money? endingBalance;

  /// The statement's last day, or the last transaction's when it isn't
  /// printed.
  final DateTime? endDate;

  bool get isEmpty => lines.isEmpty;

  @override
  List<Object?> get props => [lines, endingBalance, endDate];
}

/// Reads bank statements: a CSV export, the text of a PDF (or text pasted
/// from one), or an AI service's answer. Every bank lays these out its own
/// way, so this works from what they share: a date, an amount, and usually
/// a running balance, which also tells money in from money out.
///
/// Pure, so it is tested on text alone.
abstract final class StatementParser {
  /// [today] fills in a year the statement leaves out, and bounds dates.
  static StatementReading parse(
    String text, {
    required Currency currency,
    required DateTime today,
  }) {
    final csv = _parseCsv(text, currency, today);
    return csv ?? _parseText(text, currency, today);
  }

  // ------------------------------------------------------------------- csv

  static final _dateHead = RegExp(r'\bdate\b|\bposted\b');
  static final _amountHead = RegExp(r'\bamount\b|\bvalue\b(?!\s*date)');
  static final _outHead = RegExp(
    r'\bdebits?\b|\bwithdrawals?\b|\bmoney out\b|\bpaid out\b|\bout\b',
  );
  static final _inHead = RegExp(
    r'\bcredits?\b|\bdeposits?\b|\bmoney in\b|\bpaid in\b|\bin\b',
  );
  static final _balanceHead = RegExp(r'\bbalance\b');
  static final _typeHead = RegExp(
    r'\btype\b|\bdr\s*/\s*cr\b|\bcr\s*/\s*dr\b|\bdebit\s*/\s*credit\b|'
    r'\bcredit\s*/\s*debit\b',
  );
  static final _textHead = RegExp(
    r'descr|details|particular|narrat|remark|payee|merchant|memo|reference|'
    r'transaction$|note',
  );

  /// Null when [text] has no table with date and amount headings.
  static StatementReading? _parseCsv(
    String text,
    Currency currency,
    DateTime today,
  ) {
    for (final delimiter in const [',', '\t', ';']) {
      final rows = splitCsv(text, delimiter);
      for (var h = 0; h < rows.length && h < 40; h++) {
        final head = [for (final c in rows[h]) c.trim().toLowerCase()];
        if (head.length < 2) continue;
        int find(RegExp r, [Set<int> not = const {}]) {
          for (var i = 0; i < head.length; i++) {
            if (!not.contains(i) && r.hasMatch(head[i])) return i;
          }
          return -1;
        }

        final date = find(_dateHead);
        if (date < 0) continue;
        final type = find(_typeHead, {date});
        final balance = find(_balanceHead, {date, type});
        final taken = {date, type, balance};
        final outCol = find(_outHead, taken);
        final inCol = find(_inHead, {...taken, outCol});
        final amount = find(_amountHead, {...taken, outCol, inCol});
        final split = outCol >= 0 && inCol >= 0;
        if (!split && amount < 0) continue;

        final texts = [
          for (var i = 0; i < head.length; i++)
            if (_textHead.hasMatch(head[i]) && !{date, balance}.contains(i)) i,
        ];
        String cell(List<String> row, int i) =>
            i >= 0 && i < row.length ? row[i].trim() : '';
        final body = rows.sublist(h + 1);
        final order = _DateOrder.of([for (final r in body) cell(r, date)]);
        final raw = <_Raw>[];
        for (final row in body) {
          final day = _date(cell(row, date), order, today, null);
          if (day == null) continue;
          _Figure? figure;
          int? sign;
          if (split) {
            final o = _figure(cell(row, outCol), currency);
            final i = _figure(cell(row, inCol), currency);
            if (o != null && !o.value.isZero) {
              figure = o;
              sign = -1;
            } else if (i != null && !i.value.isZero) {
              figure = i;
              sign = 1;
            }
          } else {
            figure = _figure(cell(row, amount), currency);
            sign = figure?.sign ?? _typeSign(cell(row, type));
          }
          if (figure == null || figure.value.isZero) continue;
          raw.add(
            _Raw(
              date: day,
              amount: figure.value,
              sign: sign,
              balance: _signed(_figure(cell(row, balance), currency)),
              description: [
                for (final i in texts)
                  if (cell(row, i).isNotEmpty) cell(row, i),
              ].join(' '),
            ),
          );
        }
        if (raw.isEmpty) continue;
        // One signed column: where some rows are negative, the rest are in.
        if (!split && raw.any((r) => r.sign == -1)) {
          for (final r in raw) {
            r.sign ??= 1;
          }
        }
        return _finish(raw, null, null, null, currency);
      }
    }
    return null;
  }

  /// Splits CSV [text], honouring quotes, doubled quotes and line breaks
  /// inside quotes.
  static List<List<String>> splitCsv(String text, String delimiter) {
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    void endCell() {
      row.add(cell.toString());
      cell.clear();
    }

    void endRow() {
      endCell();
      if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
      row = <String>[];
    }

    final s = text.startsWith('\uFEFF') ? text.substring(1) : text;
    for (var i = 0; i < s.length; i++) {
      final c = s[i];
      if (quoted) {
        if (c != '"') {
          cell.write(c);
        } else if (i + 1 < s.length && s[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else if (c == '"' && cell.toString().trim().isEmpty) {
        cell.clear();
        quoted = true;
      } else if (c == delimiter) {
        endCell();
      } else if (c == '\n') {
        endRow();
      } else if (c != '\r') {
        cell.write(c);
      }
    }
    endRow();
    return rows;
  }

  static int? _typeSign(String cell) {
    final t = cell.toLowerCase();
    if (RegExp(r'\b(dr|debit|withdrawal|out)\b').hasMatch(t)) return -1;
    if (RegExp(r'\b(cr|credit|deposit|in)\b').hasMatch(t)) return 1;
    return null;
  }

  // ------------------------------------------------------------------ text

  /// Money with two decimals, maybe signed, bracketed or marked DR/CR. A
  /// currency without decimals takes grouped or bare whole numbers.
  static RegExp _moneyIn(Currency c) {
    final digits = r'(?:\d{1,3}(?:,\d{3})+|\d+)';
    final number = c.scale == 0 ? digits : '$digits\\.\\d{${c.scale}}';
    return RegExp(
      '(?<![\\d.,/-])(\\(|[-+\u2212\u2013]\\s?)?'
      '(?:[₱\$€£¥]|php\\s?|p(?=\\d)|${c.code.toLowerCase()}\\s?)?'
      '([-\u2212]?)($number)(?![\\d,]|\\.\\d)(\\)|-(?!\\d))?'
      '(?:\\s?(dr|cr)\\b)?',
      caseSensitive: false,
    );
  }

  static final _openingLabel = RegExp(
    r'\b(beginning|opening|previous|starting)\s+(ledger\s+)?balance|'
    r'balance\s+(brought\s+)?forward|\bbal(ance)?\s+b/?f\b',
    caseSensitive: false,
  );
  static final _endingLabel = RegExp(
    r'\b(ending|closing|final|new)\s+(ledger\s+)?balance|'
    r'balance\s+(as of|carried)',
    caseSensitive: false,
  );
  static final _periodLabel = RegExp(
    r'period|statement date|as of|from .* to|covered',
    caseSensitive: false,
  );
  static final _outWords = RegExp(
    r'withdraw|payment|\bpaid\b|purchase|\bfees?\b|charge|\btax\b|'
    r'transfer to|sent to|\bdebit|bills?\b|\batm\b|cash out',
    caseSensitive: false,
  );
  static final _inWords = RegExp(
    r'deposit|salary|payroll|interest|received|transfer from|\bcredit|'
    r'refund|reversal|cash in|cashback',
    caseSensitive: false,
  );

  static StatementReading _parseText(
    String text,
    Currency currency,
    DateTime today,
  ) {
    final money = _moneyIn(currency);
    final lines = [
      for (final l in const LineSplitter().convert(text))
        if (l.trim().isNotEmpty) l.replaceAll(RegExp(r'\s+'), ' ').trim(),
    ];
    final order = _DateOrder.of(lines);

    Decimal? opening;
    Decimal? ending;
    DateTime? periodEnd;
    // A printed statement period gives the year for dates without one.
    for (final l in lines) {
      if (!_periodLabel.hasMatch(l) && !_endingLabel.hasMatch(l)) continue;
      for (final d in _datesIn(l, order, today)) {
        if (periodEnd == null || d.isAfter(periodEnd)) periodEnd = d;
      }
    }

    final raw = <_Raw>[];
    _Raw? pending;
    for (final l in lines) {
      final lead = _leadingDate(l, order, today, periodEnd);
      final rest = lead == null ? l : l.substring(lead.end).trim();
      final figures = [for (final m in money.allMatches(rest)) _fromMatch(m)];
      if (_openingLabel.hasMatch(l)) {
        if (figures.isNotEmpty) opening ??= _signed(figures.last);
        pending = null;
        continue;
      }
      if (_endingLabel.hasMatch(l)) {
        if (figures.isNotEmpty) ending = _signed(figures.last);
        pending = null;
        continue;
      }
      if (lead != null) {
        pending = _Raw(date: lead.date, description: _words(rest, money));
      } else if (pending == null) {
        // A second transaction of the day, printed without its date, is
        // only believed when its balance follows from the one before.
        final prev = raw.lastOrNull;
        if (prev?.balance == null || figures.length < 2) continue;
        final amount = figures[figures.length - 2].value;
        final balance = _signed(figures.last)!;
        if ((balance - prev!.balance!).abs() != amount || amount.isZero) {
          continue;
        }
        pending = _Raw(date: prev.date, description: _words(rest, money));
      } else {
        final more = _words(rest, money);
        if (more.isNotEmpty) {
          pending.description = '${pending.description} $more'.trim();
        }
      }
      if (figures.isEmpty) continue;
      if (figures.length == 1) {
        pending
          ..amount = figures.single.value
          ..sign = figures.single.sign;
      } else {
        pending.balance = _signed(figures.last);
        final moved = figures.sublist(0, figures.length - 1);
        // "0.00  500.00  1,500.00": the filled column of debit and credit.
        final filled = moved.where((f) => !f.value.isZero).toList();
        final f = filled.isEmpty ? moved.last : filled.last;
        pending
          ..amount = f.value
          ..sign =
              f.sign ??
              (moved.length == 2 && filled.length == 1
                  ? (identical(f, moved.first) ? -1 : 1)
                  : null);
      }
      if (!pending.amount.isZero) raw.add(pending);
      pending = null;
    }
    return _finish(raw, opening, ending, periodEnd, currency);
  }

  /// [line] without its figures and spare spaces.
  static String _words(String line, RegExp money) =>
      line.replaceAll(money, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  // ---------------------------------------------------------------- shared

  /// Works out missing directions from the running balance, then from the
  /// words, and puts the lines oldest first.
  static StatementReading _finish(
    List<_Raw> raw,
    Decimal? opening,
    Decimal? ending,
    DateTime? periodEnd,
    Currency currency,
  ) {
    if (raw.isEmpty) {
      return StatementReading(endDate: periodEnd);
    }
    bool follows(Decimal? from, Decimal? to, Decimal amount) =>
        from != null && to != null && (to - from).abs() == amount;
    var up = 0;
    var down = 0;
    for (var i = 1; i < raw.length; i++) {
      if (follows(raw[i - 1].balance, raw[i].balance, raw[i].amount)) up++;
      if (follows(raw[i].balance, raw[i - 1].balance, raw[i - 1].amount)) {
        down++;
      }
    }
    final newestFirst = up == down
        ? raw.first.date.isAfter(raw.last.date)
        : down > up;
    final ordered = newestFirst ? raw.reversed.toList() : raw;
    for (var i = 0; i < ordered.length; i++) {
      final r = ordered[i];
      final before = i == 0 ? opening : ordered[i - 1].balance;
      if (follows(before, r.balance, r.amount)) {
        r.sign = r.balance! > before! ? 1 : -1;
      } else if (r.sign == null) {
        final goesOut = _outWords.hasMatch(r.description);
        final comesIn = _inWords.hasMatch(r.description);
        if (goesOut != comesIn) r.sign = goesOut ? -1 : 1;
      }
    }
    final endBalance = ending ?? ordered.last.balance;
    // A stable sort: same-day lines keep the statement's order.
    final indexed = [for (var i = 0; i < ordered.length; i++) (i, ordered[i])]
      ..sort((a, b) {
        final byDate = a.$2.date.compareTo(b.$2.date);
        return byDate != 0 ? byDate : a.$1.compareTo(b.$1);
      });
    return StatementReading(
      lines: List.unmodifiable([
        for (final (_, r) in indexed)
          StatementLine(
            date: r.date,
            amount: Money(r.sign == -1 ? -r.amount : r.amount, currency),
            description: r.description,
            directionKnown: r.sign != null,
          ),
      ]),
      endingBalance: endBalance == null ? null : Money(endBalance, currency),
      endDate: periodEnd ?? indexed.last.$2.date,
    );
  }

  static Decimal? _signed(_Figure? f) =>
      f == null ? null : (f.sign == -1 ? -f.value : f.value);

  /// A whole cell holding an amount, such as "1,234.5", "(20.00)" or
  /// "PHP 5 DR"; null when it holds something else.
  static _Figure? _figure(String cell, Currency currency) {
    var s = cell.toLowerCase().replaceAll('\u2212', '-').trim();
    if (s.isEmpty) return null;
    int? sign;
    if (s.startsWith('(') && s.endsWith(')')) sign = -1;
    if (s.endsWith('dr')) sign = -1;
    if (s.endsWith('cr')) sign = 1;
    if (s.contains('-')) sign = -1;
    if (s.startsWith('+')) sign = 1;
    s = s
        .replaceAll(RegExp('php|${currency.code.toLowerCase()}|dr\$|cr\$'), '')
        .replaceAll(RegExp(r'[₱$€£¥,()+\-\s]'), '');
    if (!RegExp(r'^\d*\.?\d+$').hasMatch(s)) return null;
    final value = Decimal.tryParse(s);
    if (value == null || !MoneyCodec.fitsScale(value, scale: currency.scale)) {
      return null;
    }
    return _Figure(value, sign);
  }

  static _Figure _fromMatch(RegExpMatch m) {
    final mark = m[1]?.trim() ?? '';
    final tail = m[5]?.toLowerCase();
    final int? sign;
    if (mark == '(' || m[4] == '-' || m[2]!.isNotEmpty) {
      sign = -1;
    } else if (mark == '+') {
      sign = 1;
    } else if (mark.isNotEmpty) {
      sign = -1;
    } else {
      sign = switch (tail) {
        'dr' => -1,
        'cr' => 1,
        _ => null,
      };
    }
    return _Figure(Decimal.parse(m[3]!.replaceAll(',', '')), sign);
  }

  // ----------------------------------------------------------------- dates

  static const _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, //
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };
  static const _monthName =
      r'(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?';

  /// Year first; day and month name; month name and day; all in figures.
  static final _datePattern = RegExp(
    r'(?<![\d.,])(?:'
    r'(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})'
    '|(\\d{1,2})[\\s/-]?($_monthName)(?:(?:[\\s,/-]+(?=\\d{4})|[/-])(\\d{4}|\\d{2})(?!\\d))?'
    '|($_monthName)\\s?(\\d{1,2})(?!\\d)(?:,?\\s(\\d{4}))?'
    r'|(\d{1,2})[-/](\d{1,2})(?:[-/](\d{4}|\d{2}))?'
    r')(?![\d]|[.,]\d)',
    caseSensitive: false,
  );

  static DateTime? _date(
    String text,
    _DateOrder order,
    DateTime today,
    DateTime? near,
  ) {
    final m = _datePattern.firstMatch(text);
    return m == null ? null : _fromDateMatch(m, order, today, near);
  }

  static List<DateTime> _datesIn(
    String line,
    _DateOrder order,
    DateTime today,
  ) => [
    for (final m in _datePattern.allMatches(line))
      ?_fromDateMatch(m, order, today, null),
  ];

  /// The date a statement line starts with, and where the text after it
  /// starts. A second date (the posting or value date) is passed over.
  static ({DateTime date, int end})? _leadingDate(
    String line,
    _DateOrder order,
    DateTime today,
    DateTime? near,
  ) {
    final m = _datePattern.matchAsPrefix(line);
    if (m == null) return null;
    final d = _fromDateMatch(m as RegExpMatch, order, today, near);
    if (d == null) return null;
    var end = m.end;
    while (end < line.length && line[end] == ' ') {
      end++;
    }
    final second = _datePattern.matchAsPrefix(line, end);
    if (second != null &&
        _fromDateMatch(second as RegExpMatch, order, today, near) != null) {
      end = second.end;
    }
    return (date: d, end: end);
  }

  static DateTime? _fromDateMatch(
    RegExpMatch m,
    _DateOrder order,
    DateTime today,
    DateTime? near,
  ) {
    int? month(String s) => _months[s.toLowerCase().substring(0, 3)];
    final (int? y, int? mo, int d) = switch (m) {
      _ when m[1] != null => (
        int.parse(m[1]!),
        int.parse(m[2]!),
        int.parse(m[3]!),
      ),
      _ when m[5] != null => (
        m[6] == null ? null : int.parse(m[6]!),
        month(m[5]!),
        int.parse(m[4]!),
      ),
      _ when m[7] != null => (
        m[9] == null ? null : int.parse(m[9]!),
        month(m[7]!),
        int.parse(m[8]!),
      ),
      _ => (
        m[12] == null ? null : int.parse(m[12]!),
        int.parse(m[order == _DateOrder.dayFirst ? 11 : 10]!),
        int.parse(m[order == _DateOrder.dayFirst ? 10 : 11]!),
      ),
    };
    if (mo == null) return null;
    final limit = near ?? today;
    var year = y ?? limit.year;
    if (year < 100) year += 2000;
    var date = _valid(year, mo, d);
    // No year printed: the latest such day that isn't past the statement.
    if (y == null && date != null && date.isAfter(limit)) {
      date = _valid(year - 1, mo, d);
    }
    return date;
  }

  static DateTime? _valid(int y, int m, int d) {
    if (y < 2000 || y > 2100 || m < 1 || m > 12 || d < 1) return null;
    final date = DateTime(y, m, d);
    return date.month == m ? date : null;
  }

  // -------------------------------------------------------------------- ai

  /// What an AI service is asked for.
  static const aiPrompt =
      'Read this bank statement. Reply with only a JSON object: '
      '{"ending_date": "the last day of the statement period as YYYY-MM-DD, '
      'or null", "ending_balance": "the closing balance as digits with a dot '
      'for decimals, e.g. 1234.50, or null", "transactions": [{"date": '
      '"YYYY-MM-DD", "amount": "digits with a dot for decimals; negative for '
      'money out (withdrawals, payments, fees), positive for money in", '
      '"description": "as printed, one line"}]}. List every transaction in '
      'the order printed, on every page. Leave out opening, closing and '
      'running balances and totals. Do not guess a value that is not printed.';

  /// Reads an AI service's answer to [aiPrompt]. Rows that don't hold a
  /// date and an exact amount are dropped.
  static StatementReading parseAiAnswer(
    String answer, {
    required Currency currency,
  }) {
    final start = answer.indexOf('{');
    final end = answer.lastIndexOf('}');
    if (start < 0 || end <= start) return const StatementReading();
    final Object? json;
    try {
      json = jsonDecode(answer.substring(start, end + 1));
    } on FormatException {
      return const StatementReading();
    }
    if (json is! Map) return const StatementReading();

    Money? money(Object? v) => v is String || v is num
        ? switch (_figure('$v', currency)) {
            final f? => Money(f.sign == -1 ? -f.value : f.value, currency),
            null => null,
          }
        : null;
    DateTime? date(Object? v) {
      final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch('$v');
      return m == null
          ? null
          : _valid(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    }

    final rows = json['transactions'];
    final lines = <StatementLine>[];
    for (final r in rows is List ? rows : const <Object?>[]) {
      if (r is! Map) continue;
      final d = date(r['date']);
      final a = money(r['amount']);
      if (d == null || a == null || a.isZero) continue;
      lines.add(
        StatementLine(
          date: d,
          amount: a,
          description: '${r['description'] ?? ''}'.trim(),
        ),
      );
    }
    lines.sort((a, b) => a.date.compareTo(b.date));
    return StatementReading(
      lines: List.unmodifiable(lines),
      endingBalance: money(json['ending_balance']),
      endDate: date(json['ending_date']) ?? lines.lastOrNull?.date,
    );
  }
}

/// Whether figures-only dates put the month or the day first.
enum _DateOrder {
  monthFirst,
  dayFirst;

  /// Decided by any part over 12 across the whole statement. When none is,
  /// the order whose dates span fewer months; month first (the Philippine
  /// habit) if that ties too.
  static _DateOrder of(Iterable<String> texts) {
    final pairs = [
      for (final t in texts)
        for (final m in RegExp(
          r'(?<![\d.,/-])(\d{1,2})[-/](\d{1,2})(?:[-/]\d{2,4})?(?![\d.,/-])',
        ).allMatches(t))
          (int.parse(m[1]!), int.parse(m[2]!)),
    ];
    final firstOver = pairs.where((p) => p.$1 > 12 && p.$2 <= 12).length;
    final secondOver = pairs.where((p) => p.$2 > 12 && p.$1 <= 12).length;
    if (firstOver != secondOver) {
      return firstOver > secondOver ? dayFirst : monthFirst;
    }
    final firsts = {for (final p in pairs) p.$1}.length;
    final seconds = {for (final p in pairs) p.$2}.length;
    return seconds < firsts ? dayFirst : monthFirst;
  }
}

class _Figure {
  const _Figure(this.value, this.sign);

  /// Never negative.
  final Decimal value;

  /// -1 out, 1 in, null when not marked.
  final int? sign;
}

/// A statement line while its direction is being worked out.
class _Raw {
  _Raw({
    required this.date,
    required this.description,
    Decimal? amount,
    this.sign,
    this.balance,
  }) : amount = amount ?? Decimal.zero;

  final DateTime date;
  String description;
  Decimal amount;
  int? sign;
  Decimal? balance;
}

extension on Decimal {
  bool get isZero => this == Decimal.zero;
}
