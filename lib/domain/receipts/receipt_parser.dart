import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:equatable/equatable.dart';

/// What could be read off a receipt or payslip. Every field is a guess
/// for the user to check; any of them can be missing.
final class ReceiptReading extends Equatable {
  const ReceiptReading({this.total, this.date, this.merchant, this.category});

  /// The amount paid (a receipt's total, a payslip's net pay), exact.
  final Decimal? total;

  /// The day on the receipt, without a time.
  final DateTime? date;

  /// The shop or employer, from the top of the receipt.
  final String? merchant;

  /// One of the user's category names, when an AI read the receipt and
  /// one fits; never set by on-device reading.
  final String? category;

  bool get isEmpty => total == null && date == null && merchant == null;

  @override
  List<Object?> get props => [total, date, merchant, category];
}

/// Picks the total, date and merchant out of OCR text.
///
/// Built for Philippine receipts and payslips (peso amounts with two
/// decimals, month-first dates) but tolerant of other layouts. Pure, so it
/// is tested on text alone.
abstract final class ReceiptParser {
  /// [today] bounds the date: a receipt is never from the future.
  static ReceiptReading parse(String text, {required DateTime today}) {
    final lines = [
      for (final raw in text.split(RegExp(r'\r?\n')))
        if (raw.trim().isNotEmpty) raw.replaceAll(RegExp(r'\s+'), ' ').trim(),
    ];
    return ReceiptReading(
      total: _total(lines),
      date: _date(lines, today),
      merchant: _merchant(lines),
    );
  }

  /// What an AI service is asked for, given the user's [categories].
  static String aiPrompt(List<String> categories) =>
      'Read this receipt or payslip. Reply with only a JSON object: '
      '{"total": "the amount paid as digits with a dot for decimals, e.g. '
      '1234.50 (net pay on a payslip), or null", '
      '"date": "the date printed on it as YYYY-MM-DD, or null", '
      '"merchant": "the shop, business or employer name, or null", '
      '"category": "the best fit from this list, or null: '
      '${jsonEncode(categories)}"}. '
      'Do not guess a value that is not printed.';

  /// Reads an AI service's answer to [aiPrompt]. Values that don't fit
  /// (a future date, a category not in [categories]) are dropped.
  static ReceiptReading parseAiAnswer(
    String answer, {
    required DateTime today,
    required List<String> categories,
  }) {
    final start = answer.indexOf('{');
    final end = answer.lastIndexOf('}');
    if (start < 0 || end <= start) return const ReceiptReading();
    final Object? json;
    try {
      json = jsonDecode(answer.substring(start, end + 1));
    } on FormatException {
      return const ReceiptReading();
    }
    if (json is! Map) return const ReceiptReading();
    final map = json;
    String? text(String key) {
      final v = map[key];
      final s = v is num
          ? v.toString()
          : v is String
          ? v.trim()
          : null;
      return s == null || s.isEmpty || s.toLowerCase() == 'null' ? null : s;
    }

    final total = switch (text('total')) {
      final t? => Decimal.tryParse(t.replaceAll(RegExp(r'[^0-9.]'), '')),
      null => null,
    };
    final m = _ymd.firstMatch(text('date') ?? '');
    final date = m == null
        ? null
        : _valid(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), today);
    final category = text('category');
    return ReceiptReading(
      total: total != null && total > Decimal.zero ? total : null,
      date: date,
      merchant: text('merchant'),
      category: categories.contains(category) ? category : null,
    );
  }

  // ---------------------------------------------------------------- total

  /// An amount with exactly two decimals, optionally with a peso sign and
  /// thousands separators: `₱1,234.50`, `PHP 250.00`, `P 99.75`.
  static final _amount = RegExp(
    r'(?<![\d.,])(?:₱|PHP|Php|P)?\s?(\d{1,3}(?:,\d{3})+|\d+)\s?[.,]\s?(\d{2})(?![\d.,]*\d)',
  );

  /// Keyword groups, best first. A line matching an earlier group wins.
  static final _totalKeys = [
    RegExp(
      r'\b(grand\s?total|total\s?amount\s?due|amount\s?due|total\s?due)\b',
    ),
    RegExp(r'\bnet\s?(pay|amount|salary|income)\b'),
    RegExp(r'\b(total(\s?amount)?|amount\s?paid|total\s?sales)\b'),
  ];

  /// Lines whose amount is never the total.
  static final _notTotal = RegExp(
    r'sub\s?-?total|vat(?!\s?incl)|tax(?!\s?incl)|discount|savings|change|cash\b|tender|'
    r'qty|quantity|items?\b|points|deduction|gross|basic|tip',
  );

  static Decimal? _total(List<String> lines) {
    for (final key in _totalKeys) {
      final found = <Decimal>[];
      for (var i = 0; i < lines.length; i++) {
        final lower = lines[i].toLowerCase();
        if (!key.hasMatch(lower) || _notTotal.hasMatch(lower)) continue;
        final here = _amounts(lines[i]);
        if (here.isNotEmpty) {
          found.add(here.last);
        } else if (i + 1 < lines.length) {
          // Columns often come out as the label, then the figure below.
          final next = _amounts(lines[i + 1]);
          if (next.isNotEmpty) found.add(next.first);
        }
      }
      if (found.isNotEmpty) return found.reduce((a, b) => a > b ? a : b);
    }
    // No label read: the largest figure not on a cash or change line.
    final rest = [
      for (final l in lines)
        if (!_notTotal.hasMatch(l.toLowerCase())) ..._amounts(l),
    ];
    return rest.isEmpty ? null : rest.reduce((a, b) => a > b ? a : b);
  }

  static List<Decimal> _amounts(String line) => [
    for (final m in _amount.allMatches(line))
      if (Decimal.tryParse('${m[1]!.replaceAll(',', '')}.${m[2]}') case final d?
          when d > Decimal.zero)
        d,
  ];

  // ----------------------------------------------------------------- date

  static const _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, //
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };

  static final _ymd = RegExp(r'\b(20\d{2})[-/.](\d{1,2})[-/.](\d{1,2})\b');
  static final _numeric = RegExp(
    r'\b(\d{1,2})[-/.](\d{1,2})[-/.](\d{4}|\d{2})\b',
  );
  static final _dayMonth = RegExp(
    r'\b(\d{1,2})[\s-]([a-z]{3})[a-z]*\.?[\s,-]+(\d{4})\b',
  );
  static final _monthDay = RegExp(
    r'\b([a-z]{3})[a-z]*\.?\s(\d{1,2}),?\s(\d{4})\b',
  );

  /// The first plausible date, preferring lines that say "date".
  static DateTime? _date(List<String> lines, DateTime today) {
    final ordered = [
      ...lines.where((l) => l.toLowerCase().contains('date')),
      ...lines.where((l) => !l.toLowerCase().contains('date')),
    ];
    for (final line in ordered) {
      final d = _dateIn(line.toLowerCase(), today);
      if (d != null) return d;
    }
    return null;
  }

  static DateTime? _dateIn(String line, DateTime today) {
    for (final m in _ymd.allMatches(line)) {
      final d = _valid(
        int.parse(m[1]!),
        int.parse(m[2]!),
        int.parse(m[3]!),
        today,
      );
      if (d != null) return d;
    }
    for (final m in _numeric.allMatches(line)) {
      final a = int.parse(m[1]!);
      final b = int.parse(m[2]!);
      var y = int.parse(m[3]!);
      if (y < 100) y += 2000;
      // Month first, as Philippine receipts print it, unless that can't be.
      final d =
          (a <= 12 ? _valid(y, a, b, today) : null) ?? _valid(y, b, a, today);
      if (d != null) return d;
    }
    for (final m in _dayMonth.allMatches(line)) {
      final month = _months[m[2]];
      if (month == null) continue;
      final d = _valid(int.parse(m[3]!), month, int.parse(m[1]!), today);
      if (d != null) return d;
    }
    for (final m in _monthDay.allMatches(line)) {
      final month = _months[m[1]];
      if (month == null) continue;
      final d = _valid(int.parse(m[3]!), month, int.parse(m[2]!), today);
      if (d != null) return d;
    }
    return null;
  }

  static DateTime? _valid(int y, int m, int d, DateTime today) {
    if (m < 1 || m > 12 || d < 1 || d > 31 || y < 2000) return null;
    final date = DateTime(y, m, d);
    if (date.month != m) return null; // 31 June and the like
    final end = DateTime(today.year, today.month, today.day);
    return date.isAfter(end) ? null : date;
  }

  // ------------------------------------------------------------- merchant

  /// Header lines that are about the document, not who issued it.
  static final _notMerchant = RegExp(
    r'receipt|invoice|welcome|thank|vat\s?reg|\btin\b|\bmin\b|serial|'
    r'permit|accreditation|cashier|terminal|order|table|payslip|pay slip|'
    r'statement|date|tel|phone|www\.|@|street|\bst\.|ave|road|city|brgy',
  );

  static String? _merchant(List<String> lines) {
    for (final line in lines.take(6)) {
      final letters = line.replaceAll(RegExp(r'[^A-Za-z]'), '').length;
      if (letters < 3 || letters < line.length * 0.6) continue;
      if (_notMerchant.hasMatch(line.toLowerCase())) continue;
      return _tidy(line);
    }
    return null;
  }

  /// `JOLLIBEE FOODS CORP` → `Jollibee Foods Corp`; mixed case is kept.
  static String _tidy(String s) {
    if (s != s.toUpperCase()) return s;
    return s
        .toLowerCase()
        .split(' ')
        .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }
}
