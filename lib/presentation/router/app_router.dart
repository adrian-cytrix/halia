import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/money/money.dart';
import '../../injection.dart';
import '../../domain/stocks/chart_market.dart';
import '../bloc/stocks/chart_drawings_cubit.dart';
import '../bloc/stocks/chart_indicators_cubit.dart';
import '../bloc/stocks/chart_intervals_cubit.dart';
import '../bloc/stocks/crypto_market_cubit.dart';
import '../bloc/stocks/market_heatmap_cubit.dart';
import '../bloc/stocks/stock_chart_cubit.dart';
import '../bloc/ledger/ledger_bloc.dart';
import '../bloc/ledger/statement_import_cubit.dart';
import '../screens/account_ledger_screen.dart';
import '../screens/add_account_screen.dart';
import '../screens/add_budget_screen.dart';
import '../screens/add_expense_screen.dart';
import '../screens/add_income_screen.dart';
import '../screens/analytics_screen.dart';
import '../screens/assistant_screen.dart';
import '../screens/assistant_settings_screen.dart';
import '../screens/budget_details_screen.dart';
import '../screens/budgets_screen.dart';
import '../screens/dashboard_screen.dart';
import '../screens/edit_account_screen.dart';
import '../screens/edit_expense_screen.dart';
import '../screens/edit_income_screen.dart';
import '../screens/edit_transfer_screen.dart';
import '../screens/history_screen.dart';
import '../screens/ipon_form_screen.dart';
import '../screens/ipon_screen.dart';
import '../../domain/models/loan_entry.dart';
import '../screens/link_loan_records_screen.dart';
import '../screens/loan_entry_screen.dart';
import '../screens/asset_sale_screen.dart';
import '../screens/assets_screen.dart';
import '../screens/loans_screen.dart';
import '../screens/manage_categories_screen.dart';
import '../screens/reconcile_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/cash_dividend_screen.dart';
import '../screens/connect_ai_apps_screen.dart';
import '../screens/stock_chart_screen.dart';
import '../screens/stock_trade_screen.dart';
import '../screens/stocks_screen.dart';
import '../screens/transfer_screen.dart';
import '../screens/wallet_screen.dart';
import '../widgets/adaptive.dart';
import '../widgets/side_sheet.dart';
import 'main_shell.dart';
import 'record_preset.dart';
import 'routes.dart';

/// The app's routes. Built once per open session (see `HomeApp`).
///
/// The five tabs live in a [StatefulShellRoute]; forms and detail pages are
/// top-level so they cover the tab bar.
GoRouter buildAppRouter({String initialLocation = '/dashboard'}) {
  // Pages pushed over the tabs keep a readable width on desktop.
  GoRoute page(Routes r, Widget Function(GoRouterState s) build) => GoRoute(
    path: r.path,
    name: r.name,
    builder: (_, s) => ReadableWidth(child: build(s)),
  );

  // Record forms slide in from the right on wider windows.
  GoRoute sheet(Routes r, Widget Function(GoRouterState s) build) => GoRoute(
    path: r.path,
    name: r.name,
    pageBuilder: (_, s) =>
        SideSheetPage<void>(key: s.pageKey, name: r.name, child: build(s)),
  );

  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      page(Routes.addAccount, (_) => const AddAccountScreen()),
      page(
        Routes.editAccount,
        (s) => EditAccountScreen(accountId: s.pathParameters['accountId']!),
      ),
      page(Routes.accountLedger, (s) {
        final id = s.pathParameters['accountId']!;
        return BlocProvider(
          create: (_) => getIt<LedgerBloc>()..add(LoadLedger(id)),
          child: AccountLedgerScreen(accountId: id),
        );
      }),
      page(Routes.reconcile, (s) {
        final id = s.pathParameters['accountId']!;
        return MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) => getIt<LedgerBloc>()..add(LoadLedger(id)),
            ),
            BlocProvider(create: (_) => getIt<StatementImportCubit>()),
          ],
          child: ReconcileScreen(
            accountId: id,
            endingDate: DateTime.tryParse(s.uri.queryParameters['date'] ?? ''),
          ),
        );
      }),
      page(
        Routes.transfer,
        (s) => TransferScreen(
          preset: RecordPreset.fromQuery(s.uri.queryParameters),
        ),
      ),
      page(
        Routes.editTransfer,
        (s) => EditTransferScreen(transferId: s.pathParameters['transferId']!),
      ),
      sheet(
        Routes.addExpense,
        (s) => AddExpenseScreen(
          loanId: s.uri.queryParameters['loan'] ?? '',
          preset: RecordPreset.fromQuery(s.uri.queryParameters),
        ),
      ),
      sheet(
        Routes.editExpense,
        (s) => EditExpenseScreen(expenseId: s.pathParameters['expenseId']!),
      ),
      sheet(
        Routes.addIncome,
        (s) => AddIncomeScreen(
          loanId: s.uri.queryParameters['loan'] ?? '',
          preset: RecordPreset.fromQuery(s.uri.queryParameters),
        ),
      ),
      sheet(
        Routes.editIncome,
        (s) => EditIncomeScreen(incomeId: s.pathParameters['incomeId']!),
      ),
      page(Routes.loans, (_) => const LoansScreen()),
      page(Routes.addLoan, (_) => const AddLoanScreen()),
      page(
        Routes.loan,
        (s) => LoanDetailsScreen(loanId: s.pathParameters['loanId']!),
      ),
      page(
        Routes.editLoan,
        (s) => EditLoanScreen(loanId: s.pathParameters['loanId']!),
      ),
      page(
        Routes.linkLoanRecords,
        (s) => LinkLoanRecordsScreen(loanId: s.pathParameters['loanId']!),
      ),
      page(
        Routes.payLoan,
        (s) => AddLoanEntryScreen(
          loanId: s.pathParameters['loanId']!,
          kind: LoanEntryKind.repay,
        ),
      ),
      page(
        Routes.borrowOnLoan,
        (s) => AddLoanEntryScreen(
          loanId: s.pathParameters['loanId']!,
          kind: LoanEntryKind.borrow,
        ),
      ),
      page(
        Routes.editLoanEntry,
        (s) => EditLoanEntryScreen(entryId: s.pathParameters['entryId']!),
      ),
      page(Routes.assets, (_) => const AssetsScreen()),
      page(Routes.addAsset, (_) => const AssetFormScreen()),
      page(
        Routes.asset,
        (s) => AssetDetailsScreen(assetId: s.pathParameters['assetId']!),
      ),
      page(
        Routes.editAsset,
        (s) => AssetFormScreen(assetId: s.pathParameters['assetId']),
      ),
      page(
        Routes.sellAsset,
        (s) => AssetSaleScreen(assetId: s.pathParameters['assetId']!),
      ),
      page(Routes.addIpon, (_) => const IponFormScreen()),
      page(
        Routes.iponChallenge,
        (s) =>
            IponChallengeScreen(challengeId: s.pathParameters['challengeId']!),
      ),
      page(
        Routes.editIpon,
        (s) => IponFormScreen(challengeId: s.pathParameters['challengeId']),
      ),
      page(Routes.budgets, (_) => const BudgetsScreen()),
      page(Routes.addBudget, (_) => const AddBudgetScreen()),
      page(
        Routes.budget,
        (s) => BudgetDetailsScreen(budgetId: s.pathParameters['budgetId']!),
      ),
      page(
        Routes.editBudget,
        (s) => EditBudgetScreen(budgetId: s.pathParameters['budgetId']!),
      ),
      page(Routes.analytics, (_) => const AnalyticsScreen()),
      page(Routes.assistant, (_) => const AssistantScreen()),
      page(Routes.assistantSettings, (_) => const AssistantSettingsScreen()),
      page(Routes.connectAiApps, (_) => const ConnectAiAppsScreen()),
      sheet(
        Routes.trade,
        (s) => StockTradeScreen(
          initialSymbol: s.uri.queryParameters['symbol'],
          initialPrice: Decimal.tryParse(s.uri.queryParameters['price'] ?? ''),
          initialIsBuy: s.uri.queryParameters['side'] != 'sell',
        ),
      ),
      sheet(
        Routes.cashDividend,
        (s) =>
            CashDividendScreen(initialSymbol: s.uri.queryParameters['symbol']),
      ),
      sheet(
        Routes.editTrade,
        (s) => StockTradeScreen(editingTradeId: s.pathParameters['tradeId']),
      ),
      for (final (route, market) in [
        (Routes.stockChart, ChartMarket.pse),
        (Routes.cryptoChart, ChartMarket.crypto),
      ])
        page(route, (s) {
          final symbol = s.pathParameters['symbol']!.toUpperCase();
          return MultiBlocProvider(
            providers: [
              BlocProvider(
                create: (_) =>
                    getIt<StockChartCubit>()..load(symbol, market: market),
              ),
              BlocProvider(
                create: (_) => getIt<ChartIndicatorsCubit>()..load(),
              ),
              BlocProvider(
                create: (_) => getIt<ChartDrawingsCubit>()..load(symbol),
              ),
              // Lazy: only a coin's chart has the interval picker.
              BlocProvider(create: (_) => getIt<ChartIntervalsCubit>()..load()),
            ],
            child: StockChartScreen(symbol: symbol, market: market),
          );
        }),
      page(
        Routes.expenseCategories,
        (_) => const ManageCategoriesScreen(kind: CategoryKind.expense),
      ),
      page(
        Routes.incomeCategories,
        (_) => const ManageCategoriesScreen(kind: CategoryKind.income),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(shell: shell),
        branches: [
          for (final (route, screen) in <(Routes, Widget)>[
            (Routes.dashboard, const DashboardScreen()),
            (Routes.wallet, const WalletScreen()),
            (Routes.history, const HistoryScreen()),
            (
              Routes.stocks,
              // Each is created when its tab first reads it.
              MultiBlocProvider(
                providers: [
                  BlocProvider(create: (_) => getIt<MarketHeatmapCubit>()),
                  BlocProvider(create: (_) => getIt<CryptoMarketCubit>()),
                ],
                child: const StocksScreen(),
              ),
            ),
            (Routes.settings, const SettingsScreen()),
          ])
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: route.path,
                  name: route.name,
                  builder: (_, _) => screen,
                ),
              ],
            ),
        ],
      ),
    ],
  );
}
