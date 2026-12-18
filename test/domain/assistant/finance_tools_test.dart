import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/assistant/finance_snapshot.dart';
import 'package:halia/domain/assistant/finance_tools.dart';
import 'package:halia/domain/money/money.dart';

import 'finance_fixture.dart';

void main() {
  late FinanceTools tools;

  setUp(() => tools = FinanceTools(sampleSnapshot()));

  test('every spec has a handler, and unknown tools are refused', () {
    for (final spec in FinanceTools.specs) {
      expect(() => tools.run(spec.name, const {}), returnsNormally);
    }
    expect(() => tools.run('query_sql', const {}), throwsArgumentError);
  });

  group('get_overview', () {
    test('totals cover the default currency only', () {
      final o = tools.overview();
      final totals = o['totals'] as Map;
      expect(totals['in_accounts'], '5250.50');
      expect(totals['loans_owed'], '6000.00');
      // 36,000 over 36 months, 6 whole months used.
      expect(totals['personal_assets_net'], '30000.00');
      expect(totals['net_worth_excluding_stocks'], '29250.50');
      expect((o['accounts'] as List).first, {
        'name': 'GoTyme',
        'type': 'bank',
        'currency': 'PHP',
        'balance': '5000.00',
      });
    });

    test('this month stops at today', () {
      final month = tools.overview()['this_month'] as Map;
      expect(month['from'], '2026-12-01');
      expect(month['to'], '2026-12-18');
      expect(month['income'], '20012.40');
      // e5 is dated tomorrow, so it is not counted.
      expect(month['spent'], '500.25');
      expect(month['left_over'], '19512.15');
    });

    test('an empty book has no dates and zero totals', () {
      final empty = FinanceTools(
        FinanceSnapshot(
          now: DateTime(2026, 12, 18),
          defaultCurrency: Currency.php,
        ),
      ).overview();
      expect((empty['records'] as Map)['first_date'], isNull);
      expect((empty['totals'] as Map)['in_accounts'], '0.00');
    });
  });

  group('search_transactions', () {
    test('lists every kind, newest first', () {
      final r = tools.searchTransactions(const {});
      expect(r['total_matches'], 10);
      final first = (r['transactions'] as List).first as Map;
      expect(first['id'], 'e5');
    });

    test('filters by kind, dates, text and amount', () {
      final r = tools.searchTransactions(const {
        'kinds': ['expense'],
        'from': '2026-12-01',
        'to': '2026-12-18',
        'min_amount': 100,
        'order': 'largest',
      });
      final ids = [for (final t in r['transactions'] as List) (t as Map)['id']];
      expect(ids, ['e3', 'e1']);

      final text = tools.searchTransactions(const {'text': 'jolli'});
      expect(text['total_matches'], 1);
    });

    test('shows transfers and loan repayments with readable names', () {
      final r = tools.searchTransactions(const {
        'kinds': ['transfer', 'loan_repay'],
        'order': 'oldest',
      });
      final rows = (r['transactions'] as List).cast<Map>();
      expect(rows[0]['account'], 'GoTyme -> Cash');
      expect(rows[1]['category'], 'Loan: Gemma');
      expect(rows[1]['amount'], '2000.00');
    });

    test('pages with limit and offset', () {
      final r = tools.searchTransactions(const {'limit': 3, 'offset': 9});
      expect(r['returned'], 1);
      expect(r['total_matches'], 10);
    });

    test('rejects a malformed date', () {
      expect(
        () => tools.searchTransactions(const {'from': '12/01/2026'}),
        throwsArgumentError,
      );
    });
  });

  group('summarize', () {
    test('this month by category, with shares that add up', () {
      final r = tools.summarize(const {});
      expect(r['total'], '500.25');
      final groups = (r['groups'] as List).cast<Map>();
      expect(groups.map((g) => g['category']), ['Food', 'Transport']);
      expect(groups[0]['total'], '450.00');
      expect(groups[0]['share_percent'], 90);
      expect(groups[0]['average'], '225.00');
      expect(groups[0]['largest'], '300.00');
      expect(groups[1]['share_percent'], 10);
    });

    test('income by month over a range', () {
      final r = tools.summarize(const {
        'kind': 'income',
        'from': '2026-11-01',
        'to': '2026-12-31',
        'group_by': 'month',
      });
      final groups = (r['groups'] as List).cast<Map>();
      expect(groups.map((g) => g['month']), ['2026-11', '2026-12']);
      expect(groups[1]['total'], '20012.40');
    });

    test('weekday groups run Monday to Sunday', () {
      final r = tools.summarize(const {
        'from': '2026-11-01',
        'to': '2026-12-31',
        'group_by': 'weekday',
      });
      final days = [for (final g in r['groups'] as List) (g as Map)['weekday']];
      expect(days, ['Tue', 'Wed', 'Thu', 'Fri', 'Sat']);
    });

    test('an empty period gives no groups', () {
      final r = tools.summarize(const {
        'from': '2020-01-01',
        'to': '2020-01-31',
      });
      expect(r['groups'], isEmpty);
      expect(r['total'], '0.00');
    });
  });

  test('cash_flow gives monthly net and savings rate', () {
    final months = (tools.cashFlow(const {})['months'] as List).cast<Map>();
    expect(months.map((m) => m['month']), ['2026-11', '2026-12']);
    expect(months[0]['net'], '17000.00');
    expect(months[0]['savings_rate_percent'], 94.4);
  });

  test('budgets, loans, assets and portfolio', () {
    expect(
      (tools.budgets()['budgets'] as List).single,
      containsPair('remaining', '2550.00'),
    );
    expect(
      (tools.loans()['loans'] as List).single,
      containsPair('remaining', '6000.00'),
    );
    expect(
      (tools.assets()['assets'] as List).single,
      containsPair('months_used', 6),
    );
    final p = tools.portfolio();
    final bdo = (p['holdings'] as List).single as Map;
    expect(bdo['shares'], 100);
    expect(bdo['average_cost'], '140.5000');
    expect(bdo['cost_basis'], '14050.00');
    expect(bdo['dividends'], '12.40');
    expect(p['closed_positions'], isEmpty);
  });
}
