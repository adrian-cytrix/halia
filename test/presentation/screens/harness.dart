import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:halia/domain/models/account.dart';
import 'package:halia/domain/models/attachment.dart';
import 'package:halia/domain/models/budget_goal.dart';
import 'package:halia/domain/models/expense.dart';
import 'package:halia/domain/models/income.dart';
import 'package:halia/domain/models/loan.dart';
import 'package:halia/domain/models/personal_asset.dart';
import 'package:halia/domain/models/transfer.dart';
import 'package:halia/domain/money/money.dart';
import 'package:halia/presentation/app/halia_app.dart';
import 'package:halia/presentation/bloc/account/account_bloc.dart';
import 'package:halia/presentation/bloc/asset/asset_bloc.dart';
import 'package:halia/presentation/bloc/assistant/assistant_bloc.dart';
import 'package:halia/presentation/bloc/attachment/attachment_bloc.dart';
import 'package:halia/presentation/bloc/backup/backup_cubit.dart';
import 'package:halia/presentation/bloc/budget/budget_bloc.dart';
import 'package:halia/presentation/bloc/category/category_bloc.dart';
import 'package:halia/presentation/bloc/category/category_event.dart';
import 'package:halia/presentation/bloc/category/category_state.dart';
import 'package:halia/presentation/bloc/expense/expense_bloc.dart';
import 'package:halia/presentation/bloc/income/income_bloc.dart';
import 'package:halia/presentation/bloc/income/income_category_bloc.dart';
import 'package:halia/presentation/bloc/loan/loan_bloc.dart';
import 'package:halia/presentation/bloc/mcp/mcp_server_cubit.dart';
import 'package:halia/presentation/bloc/receipt/receipt_scan_cubit.dart';
import 'package:halia/presentation/bloc/savings/savings_bloc.dart';
import 'package:halia/presentation/bloc/session/session_cubit.dart';
import 'package:halia/presentation/bloc/settings/settings_bloc.dart';
import 'package:halia/presentation/bloc/stocks/stocks_bloc.dart';
import 'package:halia/presentation/bloc/stocks/stocks_event.dart';
import 'package:halia/presentation/bloc/stocks/stocks_state.dart';
import 'package:halia/presentation/bloc/transfer/transfer_bloc.dart';
import 'package:halia/presentation/router/app_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class MockSettingsBloc extends MockBloc<SettingsEvent, SettingsState>
    implements SettingsBloc {}

class MockBudgetBloc extends MockBloc<BudgetEvent, BudgetState>
    implements BudgetBloc {}

class MockLoanBloc extends MockBloc<LoanEvent, LoanState> implements LoanBloc {}

class MockExpenseBloc extends MockBloc<ExpenseEvent, ExpenseState>
    implements ExpenseBloc {}

class MockIncomeBloc extends MockBloc<IncomeEvent, IncomeState>
    implements IncomeBloc {}

class MockCategoryBloc extends MockBloc<CategoryEvent, CategoryState>
    implements CategoryBloc {}

class MockIncomeCategoryBloc
    extends MockBloc<IncomeCategoryEvent, IncomeCategoryState>
    implements IncomeCategoryBloc {}

class MockAccountBloc extends MockBloc<AccountEvent, AccountState>
    implements AccountBloc {}

class MockStocksBloc extends MockBloc<StocksEvent, StocksState>
    implements StocksBloc {}

class MockTransferBloc extends MockBloc<TransferEvent, TransferState>
    implements TransferBloc {}

class MockAssetBloc extends MockBloc<AssetEvent, AssetState>
    implements AssetBloc {}

class MockSavingsBloc extends MockBloc<SavingsEvent, SavingsState>
    implements SavingsBloc {}

class MockBackupCubit extends MockCubit<BackupState> implements BackupCubit {}

class MockAttachmentBloc extends MockBloc<AttachmentEvent, AttachmentState>
    implements AttachmentBloc {}

class MockAssistantBloc extends MockBloc<AssistantEvent, AssistantState>
    implements AssistantBloc {}

class MockMcpServerCubit extends MockCubit<McpServerState>
    implements McpServerCubit {}

class MockReceiptScanCubit extends MockCubit<ReceiptScanState>
    implements ReceiptScanCubit {}

class MockSessionCubit extends MockCubit<SessionState>
    implements SessionCubit {}

Money php(String v) => Money.parse(v, Currency.php);

final today = DateTime.now();

final wallet = Account(
  id: 'a1',
  name: 'Wallet',
  type: AccountType.wallet,
  balance: php('1000'),
  iconKey: 'wallet',
  colorHex: 0xFF2E7D32,
);

final food = BudgetGoal(
  id: 'b1',
  name: 'Food',
  targetAmount: php('500'),
  spent: php('120.50'),
  startDate: DateTime(today.year, today.month),
  endDate: DateTime(today.year, today.month + 1, 0),
);

final lunch = Expense(
  id: 'e1',
  amount: php('120.50'),
  categoryId: 'c1',
  date: today,
  note: 'Lunch',
  budgetId: 'b1',
  accountId: 'a1',
);

final salary = Income(
  id: 'i1',
  amount: php('2000'),
  categoryId: 'salary',
  date: today,
  accountId: 'a1',
);

final savings = Account(
  id: 'a2',
  name: 'Savings',
  type: AccountType.bank,
  balance: php('300'),
  iconKey: 'bank',
  colorHex: 0xFF1565C0,
);

final toSavings = Transfer(
  id: 't1',
  fromAccountId: 'a1',
  toAccountId: 'a2',
  amount: php('300'),
  date: today,
  note: 'Payday',
);

final gemma = Loan(
  id: 'l1',
  name: 'Gemma',
  opening: php('8000'),
  openingDate: DateTime(2026, 10, 1),
  repaid: php('2000'),
  dueDay: 15,
);

final sam = Loan(
  id: 'l2',
  name: 'Sam',
  opening: php('0'),
  openingDate: DateTime(2026, 11, 12),
  added: php('1000'),
  repaid: php('1000'),
);

final laptop = PersonalAsset(
  id: 'as1',
  name: 'Laptop',
  cost: php('22290'),
  acquiredOn: DateTime(2026, 4, 18),
  usefulLifeMonths: 36,
);

final lunchReceipt = Attachment(
  id: 'f1',
  ownerId: 'e1',
  fileName: 'lunch-receipt.pdf',
  sizeBytes: 48213,
  addedAt: today,
  path: '/nowhere/f1.pdf',
);

/// Every bloc the app provides, mocked, with loaded data by default.
class Harness {
  final settings = MockSettingsBloc();
  final budgets = MockBudgetBloc();
  final expenses = MockExpenseBloc();
  final incomes = MockIncomeBloc();
  final categories = MockCategoryBloc();
  final incomeCategories = MockIncomeCategoryBloc();
  final accounts = MockAccountBloc();
  final stocks = MockStocksBloc();
  final transfers = MockTransferBloc();
  final loans = MockLoanBloc();
  final assets = MockAssetBloc();
  final ipon = MockSavingsBloc();
  final attachments = MockAttachmentBloc();
  final backup = MockBackupCubit();
  final assistant = MockAssistantBloc();
  final mcp = MockMcpServerCubit();
  final session = MockSessionCubit();
  final receipts = MockReceiptScanCubit();

  static void registerFallbacks() {
    registerFallbackValue(const LoadSettings());
    registerFallbackValue(const LoadBudgets());
    registerFallbackValue(const LoadAllExpenses());
    registerFallbackValue(const LoadIncomes());
    registerFallbackValue(const LoadCategories());
    registerFallbackValue(const LoadIncomeCategories());
    registerFallbackValue(const LoadAccounts());
    registerFallbackValue(const LoadPortfolio());
    registerFallbackValue(const LoadTransfers());
    registerFallbackValue(const LoadLoans());
    registerFallbackValue(const LoadAssets());
    registerFallbackValue(const LoadSavings());
    registerFallbackValue(const LoadAttachments());
    registerFallbackValue(const AssistantStarted());
  }

  Harness({String themeMode = 'light'}) {
    when(() => settings.state)
        .thenReturn(SettingsState(themeMode: themeMode, loaded: true));
    when(() => budgets.state).thenReturn(BudgetLoaded([food]));
    when(() => expenses.state).thenReturn(ExpenseLoaded([lunch]));
    when(() => incomes.state).thenReturn(IncomeLoaded([salary]));
    when(() => categories.state).thenReturn(const CategoryLoading());
    when(() => incomeCategories.state)
        .thenReturn(const IncomeCategoryLoading());
    when(() => accounts.state).thenReturn(AccountLoaded([wallet, savings]));
    when(() => stocks.state).thenReturn(StocksState());
    when(() => transfers.state).thenReturn(TransferLoaded([toSavings]));
    when(() => loans.state).thenReturn(LoanLoaded([gemma, sam]));
    when(() => assets.state).thenReturn(AssetLoaded([laptop]));
    when(() => ipon.state).thenReturn(const SavingsLoaded([]));
    when(() => attachments.state).thenReturn(AttachmentLoaded([lunchReceipt]));
    when(() => backup.state).thenReturn(const BackupIdle());
    when(() => assistant.state).thenReturn(const AssistantState(loaded: true));
    when(() => mcp.state).thenReturn(const McpServerState(loaded: true));
    when(() => session.state).thenReturn(const SessionReady());
    when(() => receipts.state).thenReturn(const ReceiptScanIdle());
    when(() => session.deleteLocalData()).thenAnswer((_) async {});
  }

  late GoRouter router;

  /// Pumps the real router at [location] on a phone-sized screen.
  Future<void> pump(
    WidgetTester tester, {
    String location = '/dashboard',
    double textScale = 1,
    bool settle = true,
    Size size = const Size(390, 844),
    String? notice,
  }) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    router = buildAppRouter(initialLocation: location);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider<SettingsBloc>.value(value: settings),
          BlocProvider<BudgetBloc>.value(value: budgets),
          BlocProvider<ExpenseBloc>.value(value: expenses),
          BlocProvider<IncomeBloc>.value(value: incomes),
          BlocProvider<CategoryBloc>.value(value: categories),
          BlocProvider<IncomeCategoryBloc>.value(value: incomeCategories),
          BlocProvider<AccountBloc>.value(value: accounts),
          BlocProvider<StocksBloc>.value(value: stocks),
          BlocProvider<TransferBloc>.value(value: transfers),
          BlocProvider<LoanBloc>.value(value: loans),
          BlocProvider<AssetBloc>.value(value: assets),
          BlocProvider<SavingsBloc>.value(value: ipon),
          BlocProvider<AttachmentBloc>.value(value: attachments),
          BlocProvider<BackupCubit>.value(value: backup),
          BlocProvider<AssistantBloc>.value(value: assistant),
          BlocProvider<McpServerCubit>.value(value: mcp),
          BlocProvider<ReceiptScanCubit>.value(value: receipts),
        ],
        child: HaliaRouterApp(router: router, notice: notice),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  /// Pushes [name] over the dashboard, so the screen can pop back.
  Future<void> push(
    WidgetTester tester,
    String name, {
    Map<String, String> pathParameters = const {},
    Map<String, String> queryParameters = const {},
  }) async {
    unawaited(
      router.pushNamed(
        name,
        pathParameters: pathParameters,
        queryParameters: queryParameters,
      ),
    );
    await tester.pumpAndSettle();
  }
}
