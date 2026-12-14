import '../money/money.dart';
import 'cash_flow.dart';
import 'period.dart';

enum CommentTone { neutral, good, caution, bad }

/// One line of commentary: a short finding and the figures behind it.
class Comment {
  const Comment(this.title, this.message, {this.tone = CommentTone.neutral});

  final String title;
  final String message;
  final CommentTone tone;
}

/// Plain-language notes on income against spending for this month or this
/// year, built only from recorded figures.
class CashFlowCommentary {
  CashFlowCommentary(
    this.flow, {
    required this.year,
    required this.format,
    required this.incomeName,
    required this.expenseName,
  });

  final CashFlow flow;

  /// Whole year so far, else this month so far.
  final bool year;
  final String Function(Money) format;
  final String Function(String categoryId) incomeName;
  final String Function(String categoryId) expenseName;

  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static String _short(DateTime d) =>
      '${d.day} ${_months[d.month - 1].substring(0, 3)}';

  DateTime get from => year
      ? DateTime(flow.today.year)
      : DateTime(flow.today.year, flow.today.month);

  bool get _current => flow.today == flow.realToday;

  AnalyticsPeriod get _period =>
      AnalyticsPeriod(year: year, anchor: from, today: flow.realToday);

  /// "this month", "in November 2026", "this year", "in 2025".
  String get _span => _period.span;

  static int _pct(Money part, Money whole) =>
      whole.isZero ? 0 : (part.ratioTo(whole) * 100).round();

  List<Comment> build() {
    final out = <Comment>[];
    final today = flow.today;
    final income = flow.incomeBetween(from, today);
    final spent = flow.spentBetween(from, today);
    final net = income - spent;
    String m(Money v) => format(v);

    // 1. Income against spending.
    if (!income.isPositive) {
      out.add(
        Comment(
          'No income recorded $_span',
          '${m(spent)} has gone out since ${_short(from)}.',
          tone: spent.isPositive ? CommentTone.caution : CommentTone.neutral,
        ),
      );
    } else if (net.isNegative) {
      out.add(
        Comment(
          '${m(net.abs())} more went out than came in',
          '${m(income)} came in and ${m(spent)} went out $_span.',
          tone: CommentTone.bad,
        ),
      );
    } else {
      out.add(
        Comment(
          'You kept ${m(net)}, ${_pct(net, income)}% of income',
          '${m(income)} came in and ${m(spent)} went out $_span.',
          tone: CommentTone.good,
        ),
      );
    }

    // 2. Pay dated just before the month turned.
    if (!year && income < spent) {
      final late = flow.lateIncomeLastMonth();
      if (late != null) {
        out.add(
          Comment(
            '${incomeName(late.categoryId)} on ${_short(late.date)} counts '
            'in ${_months[late.date.month - 1]}',
            _current
                ? '${m(late.amount)} arrived on the last days of last month, '
                      "so this month's income looks low until the next one "
                      'is recorded.'
                : '${m(late.amount)} arrived just before the month began, so '
                      "it isn't in these figures.",
          ),
        );
      }
    }

    // 3. Where income came from.
    final sources = flow.incomeBySource(from, today);
    if (sources.isNotEmpty) {
      final top = sources.first;
      // Floored when there are other sources, so 99.9% doesn't read as all.
      final share = sources.length > 1
          ? (top.value.ratioTo(income) * 100).floor()
          : _pct(top.value, income);
      final rest = [
        for (final s in sources.skip(1).take(2))
          '${incomeName(s.key)} ${m(s.value)}',
      ];
      out.add(
        Comment(
          sources.length == 1
              ? 'All income came from ${incomeName(top.key)}'
              : '${incomeName(top.key)} was $share% of income',
          sources.length == 1
              ? '${m(top.value)} $_span.'
              : '${m(top.value)} of ${m(income)}. Also: ${rest.join(', ')}.',
          tone: share >= 90 && sources.length > 1
              ? CommentTone.caution
              : CommentTone.neutral,
        ),
      );
    }

    // 4. The biggest spending category against income.
    final byCategory = flow.spentByCategory(from, today);
    if (byCategory.isNotEmpty) {
      final top = byCategory.entries.reduce(
        (a, b) => a.value >= b.value ? a : b,
      );
      out.add(
        Comment(
          income.isPositive && top.value <= income
              ? '${expenseName(top.key)} took ${_pct(top.value, income)}% of '
                    'income'
              : '${expenseName(top.key)} is the biggest expense',
          '${m(top.value)} $_span, ${_pct(top.value, spent)}% of all '
          'spending.',
          tone:
              income.isPositive &&
                  top.value <= income &&
                  _pct(top.value, income) >= 50
              ? CommentTone.caution
              : CommentTone.neutral,
        ),
      );
    }

    // 5. Year: how many months ran short, best and worst.
    if (year) {
      final months = flow.yearMonths
          .where((x) => x.income.isPositive || x.spent.isPositive)
          .toList();
      if (months.length >= 2) {
        final short = months.where((x) => x.net.isNegative).length;
        final best = months.reduce((a, b) => a.net >= b.net ? a : b);
        final worst = months.reduce((a, b) => a.net <= b.net ? a : b);
        out.add(
          Comment(
            '$short of ${months.length} months spent more than came in',
            'Best: ${_months[best.month.month - 1]} '
                '(${best.net.isNegative ? '−' : '+'}${m(best.net.abs())}). '
                'Worst: ${_months[worst.month.month - 1]} '
                '(${worst.net.isNegative ? '−' : '+'}${m(worst.net.abs())}).',
            tone: short * 2 > months.length
                ? CommentTone.caution
                : CommentTone.neutral,
          ),
        );
      }
    } else {
      // Last month, when it was recorded from its 1st.
      final full = flow.fullMonthsBefore;
      if (full.isNotEmpty &&
          full.first.month == DateTime(today.year, today.month - 1)) {
        final last = full.first;
        out.add(
          Comment(
            '${_current ? 'Last month' : _period.previousName}: '
            '${m(last.income)} in, ${m(last.spent)} out',
            last.net.isNegative
                ? '${_months[last.month.month - 1]} ended '
                      '${m(last.net.abs())} short.'
                : '${_months[last.month.month - 1]} left '
                      '${m(last.net)} over.',
          ),
        );
      }
    }

    // 6. Accounts: where the total went, and how long it lasts.
    final days = flow.explainedBalance(
      DateTime(from.year, from.month, from.day - 1),
    );
    if (days.length >= 2 && flow.accounts.isNotEmpty) {
      final start = days.first;
      final now = days.last.$2;
      final change = now - start.$2;
      var low = days.first;
      for (final d in days) {
        if (d.$2 < low.$2) low = d;
      }
      out.add(
        Comment(
          change.isNegative
              ? 'Accounts down ${m(change.abs())} since ${_short(start.$1)}'
              : 'Accounts up ${m(change)} since ${_short(start.$1)}',
          'From ${m(start.$2)} at the end of ${_short(start.$1)} to '
          '${m(now)} ${_current ? 'today' : 'on ${_short(days.last.$1)}'}. '
          'Lowest: ${m(low.$2)} on ${_short(low.$1)}.',
          tone: change.isNegative ? CommentTone.caution : CommentTone.good,
        ),
      );
      final perDay = _current ? flow.averageDailySpend() : null;
      if (perDay != null && perDay.isPositive && now.isPositive) {
        final runway = now.ratioTo(perDay).floor();
        out.add(
          Comment(
            '${m(now)} covers about $runway days',
            'At ${m(perDay)} a day, your average over the last 30 days, '
                'with no new income.',
            tone: runway < 30 ? CommentTone.caution : CommentTone.neutral,
          ),
        );
      }
    }
    return out;
  }
}
