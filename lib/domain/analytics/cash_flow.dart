import '../models/account.dart';
import '../models/expense.dart';
import '../models/income.dart';
import '../models/loan_entry.dart';
import '../models/stock_transaction.dart';
import '../models/transfer.dart';
import '../money/money.dart';

/// Income and spending in one calendar month.
class MonthFlow {
  const MonthFlow(this.month, this.income, this.spent);

  /// First day of the month.
  final DateTime month;
  final Money income;
  final Money spent;

  Money get net => income - spent;
}

/// Money in and out across all records in one currency: monthly totals,
/// running totals, income by source, and the account total day by day,
/// worked back from today's balances through every recorded movement.
class CashFlow {
  CashFlow({
    required List<Expense> expenses,
    required List<Income> incomes,
    required List<Account> accounts,
    List<Transfer> transfers = const [],
    List<StockTransaction> trades = const [],
    List<LoanEntry> loanEntries = const [],
    required this.currency,
    DateTime? now,
    DateTime? asOf,
  }) : realToday = _day(now ?? DateTime.now()),
       expenses = [
         for (final e in expenses)
           if (e.amount.currency == currency) e,
       ],
       incomes = [
         for (final i in incomes)
           if (i.amount.currency == currency) i,
       ],
       accounts = [
         for (final a in accounts)
           if (a.balance.currency == currency) a,
       ],
       _transfers = [
         for (final t in transfers)
           if (t.amount.currency == currency) t,
       ],
       _trades = [
         for (final t in trades)
           if (t.totalWithFees.currency == currency) t,
       ],
       _loanEntries = [
         for (final e in loanEntries)
           if (e.amount.currency == currency) e,
       ],
       today = _day(asOf ?? now ?? DateTime.now());

  final List<Expense> expenses;
  final List<Income> incomes;
  final List<Account> accounts;
  final List<Transfer> _transfers;
  final List<StockTransaction> _trades;
  final List<LoanEntry> _loanEntries;
  final Currency currency;

  /// The last day looked at: today, or the end of an earlier month or year.
  final DateTime today;

  /// The real today, whose balances the account totals are worked back from.
  final DateTime realToday;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  Money get zero => Money.zero(currency);

  /// The day of the earliest expense: when tracking of spending began.
  DateTime? get firstExpense {
    DateTime? first;
    for (final e in expenses) {
      final day = _day(e.date);
      if (first == null || day.isBefore(first)) first = day;
    }
    return first;
  }

  /// The day of the earliest income or expense; null with none.
  DateTime? get firstRecord {
    DateTime? first;
    for (final d in [
      for (final e in expenses) e.date,
      for (final i in incomes) i.date,
    ]) {
      final day = _day(d);
      if (first == null || day.isBefore(first)) first = day;
    }
    return first;
  }

  static bool _within(DateTime d, DateTime from, DateTime to) {
    final day = _day(d);
    return !day.isBefore(from) && !day.isAfter(to);
  }

  Money incomeBetween(DateTime from, DateTime to) => [
    for (final i in incomes)
      if (_within(i.date, from, to)) i.amount,
  ].sum(currency);

  Money spentBetween(DateTime from, DateTime to) => [
    for (final e in expenses)
      if (_within(e.date, from, to)) e.amount,
  ].sum(currency);

  /// The [count] months up to this one, oldest first, starting no earlier
  /// than the month of the first record.
  List<MonthFlow> months(int count) {
    final first = firstRecord;
    final out = <MonthFlow>[];
    for (var back = count - 1; back >= 0; back--) {
      final start = DateTime(today.year, today.month - back);
      if (first != null && start.isBefore(DateTime(first.year, first.month))) {
        continue;
      }
      final end = DateTime(start.year, start.month + 1, 0);
      out.add(
        MonthFlow(start, incomeBetween(start, end), spentBetween(start, end)),
      );
    }
    return out;
  }

  /// This year's months from January (or the first record) to this one.
  List<MonthFlow> get yearMonths =>
      months(today.month).where((m) => m.month.year == today.year).toList();

  /// Income per category between [from] and [to], largest first.
  List<MapEntry<String, Money>> incomeBySource(DateTime from, DateTime to) {
    final totals = <String, Money>{};
    for (final i in incomes) {
      if (!_within(i.date, from, to)) continue;
      totals[i.categoryId] = (totals[i.categoryId] ?? zero) + i.amount;
    }
    return totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  /// Spending per category between [from] and [to].
  Map<String, Money> spentByCategory(DateTime from, DateTime to) {
    final totals = <String, Money>{};
    for (final e in expenses) {
      if (!_within(e.date, from, to)) continue;
      totals[e.categoryId] = (totals[e.categoryId] ?? zero) + e.amount;
    }
    return totals;
  }

  /// Running income and spending for each day of this month up to today.
  ({List<double> income, List<double> spent}) runningThisMonth() {
    final income = <double>[];
    final spent = <double>[];
    var inSum = zero;
    var outSum = zero;
    for (var d = 1; d <= today.day; d++) {
      final day = DateTime(today.year, today.month, d);
      inSum += incomeBetween(day, day);
      outSum += spentBetween(day, day);
      income.add(inSum.toDouble());
      spent.add(outSum.toDouble());
    }
    return (income: income, spent: spent);
  }

  /// Today's total across the accounts.
  Money get balanceToday => [for (final a in accounts) a.balance].sum(currency);

  /// How much each day's records changed the account total.
  Map<DateTime, Money> _movementByDay() {
    final ids = {for (final a in accounts) a.id};
    final out = <DateTime, Money>{};
    void add(DateTime d, Money m) => out[_day(d)] = (out[_day(d)] ?? zero) + m;
    for (final i in incomes) {
      if (ids.contains(i.accountId)) add(i.date, i.amount);
    }
    for (final e in expenses) {
      if (ids.contains(e.accountId)) add(e.date, -e.amount);
    }
    for (final t in _transfers) {
      final from = ids.contains(t.fromAccountId);
      final to = ids.contains(t.toAccountId);
      if (from && !to) add(t.date, -t.amount);
      if (to && !from) add(t.date, t.amount);
    }
    for (final t in _trades) {
      if (!ids.contains(t.accountId)) continue;
      add(
        t.date,
        t.type == StockTransactionType.buy ? -t.totalWithFees : t.totalWithFees,
      );
    }
    for (final e in _loanEntries) {
      if (ids.contains(e.accountId)) add(e.date, e.signed);
    }
    return out;
  }

  /// The account total at the end of each day from [from] to [today],
  /// worked back from the real today's balances.
  List<(DateTime, Money)> dailyBalance(DateTime from) {
    final moves = _movementByDay();
    final out = <(DateTime, Money)>[];
    var balance = balanceToday;
    for (
      var d = realToday;
      !d.isBefore(from);
      d = DateTime(d.year, d.month, d.day - 1)
    ) {
      if (!d.isAfter(today)) out.add((d, balance));
      balance -= moves[d] ?? zero;
    }
    return out.reversed.toList();
  }

  /// [dailyBalance] from [from], starting after the last day whose total
  /// came out below zero: before then the records don't explain the
  /// balances (an opening balance typed in later, say).
  List<(DateTime, Money)> explainedBalance(DateTime from) {
    final days = dailyBalance(from);
    final lastBad = days.lastIndexWhere((d) => d.$2.isNegative);
    return lastBad < 0 ? days : days.sublist(lastBad + 1);
  }

  /// Average spending per day over the last [days] days, counting only
  /// days since the first record.
  Money? averageDailySpend({int days = 30}) {
    final first = firstRecord;
    if (first == null) return null;
    var from = DateTime(today.year, today.month, today.day - (days - 1));
    if (from.isBefore(first)) from = first;
    final n = today.difference(from).inDays + 1;
    if (n < 7) return null;
    final total = spentBetween(from, today);
    if (total.isZero) return null;
    return total.allocate(n).first;
  }

  /// Months before this one that were recorded from their 1st, newest
  /// first. The month of the first record counts only when that record is
  /// on the 1st.
  List<MonthFlow> get fullMonthsBefore {
    final first = firstExpense;
    if (first == null) return const [];
    return [
      for (final m in months(12).reversed)
        if (m.month != DateTime(today.year, today.month) &&
            !m.month.isBefore(DateTime(first.year, first.month)) &&
            !(m.month == DateTime(first.year, first.month) && first.day != 1))
          m,
    ];
  }

  /// The largest income dated in the last three days of last month, when
  /// it was at least half of last month's income: pay that lands just
  /// before the month turns.
  Income? lateIncomeLastMonth() {
    final start = DateTime(today.year, today.month - 1);
    final end = DateTime(today.year, today.month, 0);
    final total = incomeBetween(start, end);
    if (!total.isPositive) return null;
    Income? best;
    for (final i in incomes) {
      if (!_within(i.date, DateTime(end.year, end.month, end.day - 2), end)) {
        continue;
      }
      if (best == null || i.amount > best.amount) best = i;
    }
    if (best == null || best.amount.ratioTo(total) < 0.5) return null;
    return best;
  }
}
