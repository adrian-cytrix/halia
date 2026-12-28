import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../injection.dart';
import '../bloc/account/account_bloc.dart';
import '../bloc/assistant/assistant_bloc.dart';
import '../bloc/backup/backup_cubit.dart';
import '../bloc/budget/budget_bloc.dart';
import '../bloc/category/category_bloc.dart';
import '../bloc/category/category_event.dart';
import '../bloc/expense/expense_bloc.dart';
import '../bloc/income/income_bloc.dart';
import '../bloc/income/income_category_bloc.dart';
import '../bloc/receipt/receipt_scan_cubit.dart';
import '../bloc/savings/savings_bloc.dart';
import '../bloc/session/session_cubit.dart';
import '../bloc/settings/settings_bloc.dart';
import '../bloc/asset/asset_bloc.dart';
import '../bloc/attachment/attachment_bloc.dart';
import '../bloc/loan/loan_bloc.dart';
import '../bloc/mcp/mcp_server_cubit.dart';
import '../bloc/stocks/stocks_bloc.dart';
import '../bloc/transfer/transfer_bloc.dart';
import '../bloc/stocks/stocks_event.dart';
import '../core/failure_listener.dart';
import '../router/app_router.dart';
import '../theme/halia_theme.dart';

/// Root: opens the on-device database, then shows the app. There is no
/// sign-in; all data stays on this device.
class HaliaApp extends StatelessWidget {
  const HaliaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<SessionCubit>.value(
      value: getIt<SessionCubit>(),
      child: BlocBuilder<SessionCubit, SessionState>(
        builder: (context, session) => switch (session) {
          SessionOpening() => const _PlainApp(
            body: MinimalLoadingState(message: 'Opening Halia…'),
          ),
          SessionFailed(:final failure) => _PlainApp(
            body: MinimalErrorState(
              title: "Couldn't open your data on this device",
              message: failure.userMessage,
              onRetry: () => context.read<SessionCubit>().start(),
            ),
          ),
          SessionReady(:final notice) => HomeApp(notice: notice),
        },
      ),
    );
  }
}

/// A one-page app for the moments before the database is open.
class _PlainApp extends StatelessWidget {
  const _PlainApp({required this.body});

  final Widget body;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Halia',
      builder: (context, child) => MinimalTheme(
        data: HaliaTheme.of(
          'standard',
          MediaQuery.platformBrightnessOf(context),
        ),
        child: child!,
      ),
      home: MinimalScaffold(body: body),
    );
  }
}

/// Every data bloc (from the session scope) above one [MaterialApp.router],
/// so all routes see them, themed by the user's preset and appearance.
class HomeApp extends StatefulWidget {
  const HomeApp({super.key, this.notice, this.initialLocation = '/dashboard'});

  /// Shown once when the app appears.
  final String? notice;

  /// Test hook: where the router starts.
  final String initialLocation;

  @override
  State<HomeApp> createState() => _HomeAppState();
}

class _HomeAppState extends State<HomeApp> {
  late final GoRouter _router = buildAppRouter(
    initialLocation: widget.initialLocation,
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<SettingsBloc>(
          create: (_) => getIt<SettingsBloc>()..add(const LoadSettings()),
        ),
        // Starts the AI-apps server at launch when the user turned it on.
        BlocProvider<McpServerCubit>(
          lazy: false,
          create: (_) => getIt<McpServerCubit>()..load(),
        ),
        // Created on first use; the chat lasts until the app closes.
        BlocProvider<AssistantBloc>(
          create: (_) => getIt<AssistantBloc>()..add(const AssistantStarted()),
        ),
        BlocProvider<BudgetBloc>(
          create: (_) => getIt<BudgetBloc>()..add(const LoadBudgets()),
        ),
        BlocProvider<ExpenseBloc>(
          create: (_) => getIt<ExpenseBloc>()..add(const LoadAllExpenses()),
        ),
        BlocProvider<CategoryBloc>(
          create: (_) => getIt<CategoryBloc>()..add(const LoadCategories()),
        ),
        BlocProvider<IncomeBloc>(
          create: (_) => getIt<IncomeBloc>()..add(const LoadIncomes()),
        ),
        BlocProvider<IncomeCategoryBloc>(
          create: (_) =>
              getIt<IncomeCategoryBloc>()..add(const LoadIncomeCategories()),
        ),
        BlocProvider<AccountBloc>(
          create: (_) => getIt<AccountBloc>()..add(const LoadAccounts()),
        ),
        BlocProvider<LoanBloc>(
          create: (_) => getIt<LoanBloc>()..add(const LoadLoans()),
        ),
        BlocProvider<AssetBloc>(
          create: (_) => getIt<AssetBloc>()..add(const LoadAssets()),
        ),
        BlocProvider<SavingsBloc>(
          create: (_) => getIt<SavingsBloc>()..add(const LoadSavings()),
        ),
        BlocProvider<AttachmentBloc>(
          create: (_) => getIt<AttachmentBloc>()..add(const LoadAttachments()),
        ),
        BlocProvider<BackupCubit>(create: (_) => getIt<BackupCubit>()),
        BlocProvider<ReceiptScanCubit>(
          create: (_) => getIt<ReceiptScanCubit>(),
        ),
        BlocProvider<TransferBloc>(
          create: (_) => getIt<TransferBloc>()..add(const LoadTransfers()),
        ),
        BlocProvider<StocksBloc>(
          create: (_) => getIt<StocksBloc>()
            ..add(const LoadPortfolio())
            ..add(const LoadMarketMovers()),
        ),
      ],
      child: PriceRefreshOnReturn(
        child: HaliaRouterApp(router: _router, notice: widget.notice),
      ),
    );
  }
}

/// Fetches the holdings' prices again when the app comes back into view.
/// Phones keep it open in the background for days, and prices otherwise
/// load only at start-up.
class PriceRefreshOnReturn extends HookWidget {
  const PriceRefreshOnReturn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    useOnAppLifecycleStateChange((previous, current) {
      // Not on `resumed`: on a computer that is every click on the window.
      if (previous == AppLifecycleState.hidden &&
          current == AppLifecycleState.inactive) {
        context.read<StocksBloc>().add(const RefreshPortfolioPrices());
      }
    });
    return child;
  }
}

/// The themed router app: preset and appearance come from [SettingsBloc],
/// which must be provided above it. Tests pump it with mock blocs.
class HaliaRouterApp extends StatelessWidget {
  const HaliaRouterApp({super.key, required this.router, this.notice});

  final GoRouter router;

  /// Shown once when the app appears, such as how a restore went.
  final String? notice;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'Halia',
      routerConfig: router,
      theme: ThemeData(
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: minimalPageTransitions,
        ),
      ),
      builder: (context, child) => BlocBuilder<SettingsBloc, SettingsState>(
        buildWhen: (a, b) =>
            a.themePreset != b.themePreset || a.themeMode != b.themeMode,
        builder: (context, s) => MinimalTheme(
          data: HaliaTheme.of(
            s.themePreset,
            s.brightnessFor(MediaQuery.platformBrightnessOf(context)),
          ),
          child: MinimalToaster(
            child: _OpeningNotice(
              notice: notice,
              child: FailureListener(child: child!),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows [notice] as a snack bar once, after the first frame.
class _OpeningNotice extends HookWidget {
  const _OpeningNotice({required this.notice, required this.child});

  final String? notice;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    useEffect(() {
      if (notice case final text?) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) showMinimalSnackBar(context, text);
        });
      }
      return null;
    }, const []);
    return child;
  }
}
