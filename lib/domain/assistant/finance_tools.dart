import '../models/expense.dart';
import '../models/income.dart';
import '../models/loan_entry.dart';
import '../money/money.dart';
import '../stocks/portfolio.dart';
import 'chat_entry.dart';
import 'finance_snapshot.dart';

/// The assistant's read-only tools, the same ones the halia-mcp server
/// offers (minus raw SQL and attachments), computed from a
/// [FinanceSnapshot]. Nothing here can change the user's data.
///
/// Amounts go out as decimal strings in the currency named beside them;
/// dates as the user's local YYYY-MM-DD.
class FinanceTools {
  FinanceTools(this.data);

  final FinanceSnapshot data;

  static const maxRows = 300;

  static const _day = {'type': 'string', 'description': 'YYYY-MM-DD'};
  static const _currency = {
    'type': 'string',
    'description': 'ISO 4217 code; the default currency when omitted.',
  };

  static const specs = <ToolSpec>[
    ToolSpec(
      name: 'get_overview',
      description:
          'Accounts and balances, totals (money in accounts, loans owed, '
          'personal assets, net worth), this month so far, and how many '
          'records exist with their date range. Start here.',
    ),
    ToolSpec(
      name: 'search_transactions',
      description:
          'Find expenses, incomes, transfers and loan borrowing/repayments '
          'by date range, text in the note, category, account or amount. '
          'Returns up to 300 rows per call; page with offset.',
      properties: {
        'kinds': {
          'type': 'array',
          'description': 'Kinds to include; all when omitted.',
          'items': {
            'type': 'string',
            'enum': [
              'expense',
              'income',
              'transfer',
              'loan_borrow',
              'loan_repay',
            ],
          },
        },
        'from': _day,
        'to': _day,
        'text': {
          'type': 'string',
          'description': 'Text found in the note, category or account.',
        },
        'category': {
          'type': 'string',
          'description': 'Part of a category name, e.g. "Food".',
        },
        'account': {
          'type': 'string',
          'description': 'Part of an account name, e.g. "GoTyme".',
        },
        'currency': _currency,
        'min_amount': {'type': 'number'},
        'max_amount': {'type': 'number'},
        'order': {
          'type': 'string',
          'enum': ['newest', 'oldest', 'largest', 'smallest'],
        },
        'limit': {
          'type': 'integer',
          'description': 'Default 100, at most 300.',
        },
        'offset': {'type': 'integer'},
      },
    ),
    ToolSpec(
      name: 'summarize',
      description:
          'Totals of expenses (or incomes) over a period grouped by category, '
          'account, month, week, day, weekday or note, with count, share, '
          'average and largest. Defaults: expenses, this month, by category, '
          'default currency.',
      properties: {
        'kind': {
          'type': 'string',
          'enum': ['expense', 'income'],
        },
        'from': _day,
        'to': _day,
        'group_by': {
          'type': 'string',
          'enum': [
            'category',
            'account',
            'month',
            'week',
            'day',
            'weekday',
            'note',
          ],
        },
        'currency': _currency,
      },
    ),
    ToolSpec(
      name: 'cash_flow',
      description:
          'Income, expenses, net and savings rate per month, for all months '
          'or a date range.',
      properties: {'from': _day, 'to': _day, 'currency': _currency},
    ),
    ToolSpec(
      name: 'get_budgets',
      description:
          'Each budget with its target, what is spent and what is left.',
    ),
    ToolSpec(
      name: 'get_loans',
      description:
          'Money the user owes: each loan with opening balance, borrowed, '
          'repaid, remaining, monthly payment and due day.',
    ),
    ToolSpec(
      name: 'get_portfolio',
      description:
          'PSE stock holdings from the trade history: shares, fee-inclusive '
          'average cost, cost basis, totals bought and sold, dividends, and '
          'realized gain this year.',
    ),
    ToolSpec(
      name: 'get_assets',
      description:
          'Things the user owns (laptop, phone) with cost, depreciation so '
          'far and net value.',
    ),
  ];

  /// Runs [name] with [args] and returns a JSON-encodable map. Throws
  /// [ArgumentError] for an unknown tool or bad arguments.
  Map<String, Object?> run(String name, Map<String, Object?> args) =>
      switch (name) {
        'get_overview' => overview(),
        'search_transactions' => searchTransactions(args),
        'summarize' => summarize(args),
        'cash_flow' => cashFlow(args),
        'get_budgets' => budgets(),
        'get_loans' => loans(),
        'get_portfolio' => portfolio(),
        'get_assets' => assets(),
        _ => throw ArgumentError('Unknown tool $name.'),
      };

  // ---------------------------------------------------------------- tools

  Map<String, Object?> overview() {
    final c = data.defaultCurrency;
    final cash = data.accounts
        .where((a) => a.currency == c)
        .map((a) => a.balance)
        .sum(c);
    final owed = data.loans
        .where((l) => l.currency == c && l.remaining.isPositive)
        .map((l) => l.remaining)
        .sum(c);
    final assetsNet = data.assets
        .where((a) => a.cost.currency == c && !a.isSold)
        .map((a) => a.netOn(data.now))
        .sum(c);
    final from = DateTime(data.now.year, data.now.month);
    final to = _today;
    final income = _incomesIn(c, from, to).map((i) => i.amount).sum(c);
    final spent = _expensesIn(c, from, to).map((e) => e.amount).sum(c);
    final dates = _transactions().map((t) => t.date).toList()..sort();
    final accounts = [...data.accounts]
      ..sort((a, b) => b.balance.minor.compareTo(a.balance.minor));
    return {
      'today': isoDay(data.now),
      'default_currency': c.code,
      'note': 'Totals below cover ${c.code} only, as in the app.',
      'accounts': [
        for (final a in accounts)
          {
            'name': a.name,
            'type': a.type.name,
            'currency': a.currency.code,
            'balance': decimalText(a.balance),
          },
      ],
      'totals': {
        'in_accounts': decimalText(cash),
        'loans_owed': decimalText(owed),
        'personal_assets_net': decimalText(assetsNet),
        'net_worth_excluding_stocks': decimalText(cash - owed + assetsNet),
      },
      'this_month': {
        'from': isoDay(from),
        'to': isoDay(to),
        'income': decimalText(income),
        'spent': decimalText(spent),
        'left_over': decimalText(income - spent),
      },
      'records': {
        'expenses': data.expenses.length,
        'incomes': data.incomes.length,
        'transfers': data.transfers.length,
        'loan_entries': data.loanEntries.length,
        'stock_trades': data.trades.length,
        'budgets': data.budgets.length,
        'loans': data.loans.length,
        'assets': data.assets.length,
        'first_date': dates.isEmpty ? null : isoDay(dates.first),
        'last_date': dates.isEmpty ? null : isoDay(dates.last),
      },
    };
  }

  Map<String, Object?> searchTransactions(Map<String, Object?> args) {
    final kinds = _stringList(args['kinds']);
    final from = _date(args['from']);
    final to = _date(args['to']);
    final text = _lower(args['text']);
    final category = _lower(args['category']);
    final account = _lower(args['account']);
    final currency = _string(args['currency'])?.toUpperCase();
    final min = _decimal(args['min_amount']);
    final max = _decimal(args['max_amount']);
    final limit = (_int(args['limit']) ?? 100).clamp(1, maxRows);
    final offset = (_int(args['offset']) ?? 0).clamp(0, 1 << 30);

    bool has(String? field, String needle) =>
        field != null && field.toLowerCase().contains(needle);

    final rows = _transactions().where((t) {
      if (kinds.isNotEmpty && !kinds.contains(t.kind)) return false;
      if (from != null && t.date.isBefore(from)) return false;
      if (to != null && t.date.isAfter(to)) return false;
      if (category != null && !has(t.category, category)) return false;
      if (account != null && !has(t.account, account)) return false;
      if (text != null &&
          !(has(t.note, text) ||
              has(t.category, text) ||
              has(t.account, text))) {
        return false;
      }
      if (currency != null && t.amount.currency.code != currency) return false;
      if (min != null && t.amount.amount < min) return false;
      if (max != null && t.amount.amount > max) return false;
      return true;
    }).toList();

    int byDate(_Tx a, _Tx b) => a.date.compareTo(b.date);
    int byAmount(_Tx a, _Tx b) => a.amount.amount.compareTo(b.amount.amount);
    rows.sort(switch (_string(args['order']) ?? 'newest') {
      'oldest' => byDate,
      'largest' => (a, b) => byAmount(b, a),
      'smallest' => byAmount,
      _ => (a, b) => byDate(b, a),
    });
    final page = rows.skip(offset).take(limit).toList();
    return {
      'total_matches': rows.length,
      'returned': page.length,
      'offset': offset,
      'transactions': [for (final t in page) t.toJson()],
    };
  }

  Map<String, Object?> summarize(Map<String, Object?> args) {
    final kind = _string(args['kind']) ?? 'expense';
    if (kind != 'expense' && kind != 'income') {
      throw ArgumentError('kind must be expense or income.');
    }
    final c = _currencyArg(args['currency']);
    final from = _date(args['from']) ?? DateTime(data.now.year, data.now.month);
    final to = _date(args['to']) ?? _today;
    final groupBy = _string(args['group_by']) ?? 'category';
    final rows = kind == 'income'
        ? [
            for (final i in _incomesIn(c, from, to))
              (
                date: i.date,
                amount: i.amount,
                category: _incomeCategory(i),
                account: _accountName(i.accountId),
                note: i.note,
              ),
          ]
        : [
            for (final e in _expensesIn(c, from, to))
              (
                date: e.date,
                amount: e.amount,
                category: _expenseCategory(e),
                account: e.paidByLender
                    ? '(paid by lender)'
                    : _accountName(e.accountId),
                note: e.note,
              ),
          ];
    String key(
      ({
        DateTime date,
        Money amount,
        String category,
        String account,
        String note,
      })
      r,
    ) => switch (groupBy) {
      'category' => r.category,
      'account' => r.account,
      'month' => isoMonth(r.date),
      'week' => isoDay(r.date.subtract(Duration(days: r.date.weekday - 1))),
      'day' => isoDay(r.date),
      'weekday' => _weekdays[r.date.weekday - 1],
      'note' => r.note.trim().isEmpty ? '(no note)' : r.note.trim(),
      _ => throw ArgumentError('Unknown group_by $groupBy.'),
    };
    final groups = <String, List<Money>>{};
    for (final r in rows) {
      groups.putIfAbsent(key(r), () => []).add(r.amount);
    }
    final total = rows.map((r) => r.amount).sum(c);
    final entries = groups.entries.toList();
    if (const {'month', 'week', 'day'}.contains(groupBy)) {
      entries.sort((a, b) => a.key.compareTo(b.key));
    } else if (groupBy == 'weekday') {
      entries.sort(
        (a, b) => _weekdays.indexOf(a.key).compareTo(_weekdays.indexOf(b.key)),
      );
    } else {
      entries.sort((a, b) => b.value.sum(c).compareTo(a.value.sum(c)));
    }
    return {
      'kind': kind,
      'currency': c.code,
      'from': isoDay(from),
      'to': isoDay(to),
      'group_by': groupBy,
      'total': decimalText(total),
      'count': rows.length,
      'groups': [
        for (final MapEntry(key: k, value: list) in entries)
          {
            groupBy: k,
            'total': decimalText(list.sum(c)),
            'share_percent': percent(list.sum(c), total),
            'count': list.length,
            'average': decimalText(_average(list, c)),
            'largest': decimalText(list.reduce((a, b) => a > b ? a : b)),
          },
      ],
    };
  }

  Map<String, Object?> cashFlow(Map<String, Object?> args) {
    final c = _currencyArg(args['currency']);
    final from = _date(args['from']) ?? DateTime(0);
    final to = _date(args['to']) ?? DateTime(9999);
    final income = <String, Money>{};
    final spent = <String, Money>{};
    for (final i in _incomesIn(c, from, to)) {
      final m = isoMonth(i.date);
      income[m] = (income[m] ?? Money.zero(c)) + i.amount;
    }
    for (final e in _expensesIn(c, from, to)) {
      final m = isoMonth(e.date);
      spent[m] = (spent[m] ?? Money.zero(c)) + e.amount;
    }
    final months = {...income.keys, ...spent.keys}.toList()..sort();
    return {
      'currency': c.code,
      'note':
          'Transfers, loan borrowing/repayments and stock trades are not '
          'income or spending, so they are left out.',
      'months': [
        for (final m in months)
          () {
            final inc = income[m] ?? Money.zero(c);
            final exp = spent[m] ?? Money.zero(c);
            return {
              'month': m,
              'income': decimalText(inc),
              'expenses': decimalText(exp),
              'net': decimalText(inc - exp),
              'savings_rate_percent': inc.isZero
                  ? null
                  : percent(inc - exp, inc),
            };
          }(),
      ],
    };
  }

  Map<String, Object?> budgets() => {
    'budgets': [
      for (final b in data.budgets)
        {
          'name': b.name,
          'currency': b.currency.code,
          'target': decimalText(b.targetAmount),
          'spent': decimalText(b.spent),
          'remaining': decimalText(b.remaining),
          'start_date': isoDay(b.startDate),
          'end_date': isoDay(b.endDate),
        },
    ],
  };

  Map<String, Object?> loans() {
    final list = [...data.loans]
      ..sort((a, b) => b.remaining.amount.compareTo(a.remaining.amount));
    return {
      'note':
          'remaining = opening + borrowed - repaid. Borrowing and repayments '
          'are not income or spending.',
      'loans': [
        for (final l in list)
          {
            'name': l.name,
            'currency': l.currency.code,
            'opening': decimalText(l.opening),
            'opening_date': isoDay(l.openingDate),
            'borrowed': decimalText(l.added),
            'repaid': decimalText(l.repaid),
            'remaining': decimalText(l.remaining),
            'monthly_payment': l.monthlyPayment == null
                ? null
                : decimalText(l.monthlyPayment!),
            'due_day': l.dueDay,
            'first_due_date': l.firstDueDate == null
                ? null
                : isoDay(l.firstDueDate!),
            'note': l.note,
          },
      ],
    };
  }

  Map<String, Object?> portfolio() {
    final p = Portfolio(data.trades, now: data.now);
    final php = Currency.php;
    final bought = <String, Money>{};
    final sold = <String, Money>{};
    for (final t in data.trades) {
      final map = t.isBuy ? bought : sold;
      map[t.symbol] = (map[t.symbol] ?? Money.zero(php)) + t.totalWithFees;
    }
    final dividends = <String, Money>{};
    for (final i in data.incomes.where((i) => i.isDividend)) {
      dividends[i.stockSymbol] =
          (dividends[i.stockSymbol] ?? Money.zero(i.amount.currency)) +
          i.amount;
    }
    final symbols = {...bought.keys, ...sold.keys}.toList()..sort();
    Map<String, Object?> row(String s) {
      final shares = p.holdings[s] ?? 0;
      final avg = p.averageCost[s];
      return {
        'symbol': s,
        'shares': shares,
        'average_cost': avg?.toStringAsFixed(4),
        'cost_basis': avg == null
            ? decimalText(Money.zero(php))
            : decimalText(Money.rounded(avg * Decimal.fromInt(shares), php)),
        'total_bought': decimalText(bought[s] ?? Money.zero(php)),
        'total_sold': decimalText(sold[s] ?? Money.zero(php)),
        'dividends': decimalText(dividends[s] ?? Money.zero(php)),
      };
    }

    return {
      'currency': php.code,
      'note':
          'Halia does not store live prices, so unrealized gains are not '
          'included. Average cost includes fees, as in the app.',
      'cost_basis_total': decimalText(p.totalInvested),
      'realized_gain_this_year': decimalText(p.realizedGainLossYtd),
      'holdings': [
        for (final s in symbols)
          if (p.holdings.containsKey(s)) row(s),
      ],
      'closed_positions': [
        for (final s in symbols)
          if (!p.holdings.containsKey(s)) row(s),
      ],
    };
  }

  Map<String, Object?> assets() {
    final list = [...data.assets]
      ..sort((a, b) => a.acquiredOn.compareTo(b.acquiredOn));
    return {
      'note': 'Straight-line depreciation by whole months, as of today.',
      'assets': [
        for (final a in list)
          {
            'name': a.name,
            'currency': a.cost.currency.code,
            'cost': decimalText(a.cost),
            'acquired_on': isoDay(a.acquiredOn),
            'useful_life_months': a.usefulLifeMonths,
            'months_used': a.monthsUsed(data.now),
            'accumulated': decimalText(a.accumulatedOn(data.now)),
            'net': decimalText(a.netOn(data.now)),
            'sold_on': a.soldOn == null ? null : isoDay(a.soldOn!),
            'sale_proceeds': a.saleProceeds == null
                ? null
                : decimalText(a.saleProceeds!),
            'note': a.note,
          },
      ],
    };
  }

  // -------------------------------------------------------------- helpers

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  /// Today's date at midnight, inclusive bound for "to".
  DateTime get _today => DateTime(data.now.year, data.now.month, data.now.day);

  Iterable<Expense> _expensesIn(Currency c, DateTime from, DateTime to) => data
      .expenses
      .where((e) => e.amount.currency == c && _within(e.date, from, to));

  Iterable<Income> _incomesIn(Currency c, DateTime from, DateTime to) => data
      .incomes
      .where((i) => i.amount.currency == c && _within(i.date, from, to));

  /// Whether [d]'s calendar day is from [from] to [to], inclusive.
  static bool _within(DateTime d, DateTime from, DateTime to) {
    final x = DateTime(d.year, d.month, d.day);
    return !x.isBefore(from) && !x.isAfter(to);
  }

  String _accountName(String id) {
    for (final a in data.accounts) {
      if (a.id == id) return a.name;
    }
    return id.isEmpty ? '(none)' : '(deleted account)';
  }

  String _loanName(String id) {
    for (final l in data.loans) {
      if (l.id == id) return l.name;
    }
    return '(deleted loan)';
  }

  String _expenseCategory(Expense e) =>
      data.expenseCategoryNames[e.categoryId] ?? 'Uncategorized';

  String _incomeCategory(Income i) => i.isDividend
      ? 'Dividend (${i.stockSymbol})'
      : data.incomeCategoryNames[i.categoryId] ?? 'Uncategorized';

  List<_Tx> _transactions() => [
    for (final e in data.expenses)
      _Tx(
        kind: 'expense',
        id: e.id,
        date: e.date,
        amount: e.amount,
        account: e.paidByLender
            ? '(paid by lender ${_loanName(e.loanId)})'
            : _accountName(e.accountId),
        category: _expenseCategory(e),
        note: e.note,
      ),
    for (final i in data.incomes)
      _Tx(
        kind: 'income',
        id: i.id,
        date: i.date,
        amount: i.amount,
        account: _accountName(i.accountId),
        category: _incomeCategory(i),
        note: i.note,
      ),
    for (final t in data.transfers)
      _Tx(
        kind: 'transfer',
        id: t.id,
        date: t.date,
        amount: t.amount,
        account:
            '${_accountName(t.fromAccountId)} -> ${_accountName(t.toAccountId)}',
        category: 'Transfer',
        note: t.note,
      ),
    for (final l in data.loanEntries)
      _Tx(
        kind: l.kind == LoanEntryKind.borrow ? 'loan_borrow' : 'loan_repay',
        id: l.id,
        date: l.date,
        amount: l.amount,
        account: _accountName(l.accountId),
        category: 'Loan: ${_loanName(l.loanId)}',
        note: l.note,
      ),
  ];

  Currency _currencyArg(Object? v) {
    final code = _string(v)?.toUpperCase();
    if (code == null) return data.defaultCurrency;
    final c = Currency.values[code];
    if (c == null) throw ArgumentError('Unsupported currency $code.');
    return c;
  }

  static Money _average(List<Money> list, Currency c) => Money.rounded(
    (list.sum(c).amount / Decimal.fromInt(list.length)).toDecimal(
      scaleOnInfinitePrecision: 12,
    ),
    c,
  );

  static String? _string(Object? v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  static String? _lower(Object? v) => _string(v)?.toLowerCase();

  static int? _int(Object? v) => switch (v) {
    int i => i,
    num n => n.toInt(),
    String s => int.tryParse(s),
    _ => null,
  };

  static Decimal? _decimal(Object? v) => switch (v) {
    num n => Decimal.parse(n.toString()),
    String s => Decimal.tryParse(s.replaceAll(',', '')),
    _ => null,
  };

  static List<String> _stringList(Object? v) => v is List
      ? [
          for (final e in v)
            if (e is String) e,
        ]
      : const [];

  static DateTime? _date(Object? v) {
    final s = _string(v);
    if (s == null) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
    if (m == null) throw ArgumentError('Use YYYY-MM-DD dates, not "$s".');
    return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }
}

/// "2026-12-18" in local time.
String isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

/// "2026-12".
String isoMonth(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}';

String _two(int n) => n.toString().padLeft(2, '0');

/// The amount as a plain decimal string at the currency's scale.
String decimalText(Money m) => m.amount.toStringAsFixed(m.currency.scale);

/// [part] as a percentage of [whole], to one decimal (a display ratio).
num percent(Money part, Money whole) {
  if (whole.isZero) return 0;
  final p = MoneyCodec.round(
    (part.amount * Decimal.fromInt(100) / whole.amount).toDecimal(
      scaleOnInfinitePrecision: 12,
    ),
    scale: 1,
    mode: MoneyRounding.halfEven,
  );
  return num.parse(p.toString());
}

class _Tx {
  const _Tx({
    required this.kind,
    required this.id,
    required this.date,
    required this.amount,
    required this.account,
    required this.category,
    required this.note,
  });

  final String kind;
  final String id;
  final DateTime date;
  final Money amount;
  final String account;
  final String category;
  final String note;

  Map<String, Object?> toJson() => {
    'kind': kind,
    'id': id,
    'date': isoDay(date),
    'amount': decimalText(amount),
    'currency': amount.currency.code,
    'account': account,
    'category': category,
    'note': note,
  };
}
