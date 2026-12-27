// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// InjectableConfigGenerator
// **************************************************************************

// ignore_for_file: type=lint
// coverage:ignore-file

// ignore_for_file: no_leading_underscores_for_library_prefixes

import 'package:cocoon/cocoon.dart' as _i816;
import 'package:flutter_secure_storage/flutter_secure_storage.dart' as _i558;
import 'package:get_it/get_it.dart' as _i174;
import 'package:http/http.dart' as _i519;
import 'package:injectable/injectable.dart' as _i526;

import 'data/assistant/http_ai_chat_client.dart' as _i763;
import 'data/assistant/local_mcp_server.dart' as _i813;
import 'data/assistant/repository_finance_snapshot_source.dart' as _i474;
import 'data/assistant/secure_assistant_settings_repository.dart' as _i566;
import 'data/cocoon/user_database.dart' as _i42;
import 'data/core/app_module.dart' as _i329;
import 'data/core/bitget_client.dart' as _i273;
import 'data/core/bitget_stream.dart' as _i399;
import 'data/core/dragonfi_client.dart' as _i873;
import 'data/core/file_picker_backup_dialogs.dart' as _i99;
import 'data/core/philstocks_client.dart' as _i269;
import 'data/core/session_gateway_impl.dart' as _i732;
import 'data/core/system_file_opener.dart' as _i404;
import 'data/receipts/http_ai_receipt_reader.dart' as _i646;
import 'data/receipts/ocr_receipt_text_reader.dart' as _i51;
import 'data/repositories/bitget_crypto_repository.dart' as _i779;
import 'data/repositories/cocoon_account_repository.dart' as _i874;
import 'data/repositories/cocoon_asset_repository.dart' as _i70;
import 'data/repositories/cocoon_attachment_repository.dart' as _i1030;
import 'data/repositories/cocoon_backup_repository.dart' as _i1032;
import 'data/repositories/cocoon_budget_repository.dart' as _i280;
import 'data/repositories/cocoon_category_repositories.dart' as _i714;
import 'data/repositories/cocoon_expense_repository.dart' as _i730;
import 'data/repositories/cocoon_income_repository.dart' as _i444;
import 'data/repositories/cocoon_loan_repository.dart' as _i10;
import 'data/repositories/cocoon_reconciliation_repository.dart' as _i400;
import 'data/repositories/cocoon_savings_repository.dart' as _i366;
import 'data/repositories/cocoon_settings_repository.dart' as _i939;
import 'data/repositories/cocoon_stock_repository.dart' as _i704;
import 'data/statements/pdf_statement_reader.dart' as _i420;
import 'domain/clock.dart' as _i302;
import 'domain/repositories/account_repository.dart' as _i241;
import 'domain/repositories/asset_repository.dart' as _i449;
import 'domain/repositories/assistant_repository.dart' as _i106;
import 'domain/repositories/attachment_repository.dart' as _i620;
import 'domain/repositories/backup_dialogs.dart' as _i644;
import 'domain/repositories/backup_repository.dart' as _i537;
import 'domain/repositories/budget_repository.dart' as _i694;
import 'domain/repositories/category_repository.dart' as _i615;
import 'domain/repositories/crypto_repository.dart' as _i439;
import 'domain/repositories/expense_repository.dart' as _i176;
import 'domain/repositories/income_repository.dart' as _i940;
import 'domain/repositories/loan_repository.dart' as _i1073;
import 'domain/repositories/receipt_text_reader.dart' as _i411;
import 'domain/repositories/reconciliation_repository.dart' as _i16;
import 'domain/repositories/savings_repository.dart' as _i230;
import 'domain/repositories/session_gateway.dart' as _i954;
import 'domain/repositories/settings_repository.dart' as _i175;
import 'domain/repositories/statement_file_reader.dart' as _i765;
import 'domain/repositories/stock_repository.dart' as _i729;
import 'presentation/bloc/account/account_bloc.dart' as _i559;
import 'presentation/bloc/asset/asset_bloc.dart' as _i997;
import 'presentation/bloc/assistant/assistant_bloc.dart' as _i885;
import 'presentation/bloc/attachment/attachment_bloc.dart' as _i590;
import 'presentation/bloc/backup/backup_cubit.dart' as _i655;
import 'presentation/bloc/budget/budget_bloc.dart' as _i673;
import 'presentation/bloc/category/category_bloc.dart' as _i117;
import 'presentation/bloc/expense/expense_bloc.dart' as _i479;
import 'presentation/bloc/income/income_bloc.dart' as _i109;
import 'presentation/bloc/income/income_category_bloc.dart' as _i123;
import 'presentation/bloc/ledger/ledger_bloc.dart' as _i478;
import 'presentation/bloc/ledger/statement_import_cubit.dart' as _i126;
import 'presentation/bloc/loan/loan_bloc.dart' as _i535;
import 'presentation/bloc/mcp/mcp_server_cubit.dart' as _i502;
import 'presentation/bloc/receipt/receipt_scan_cubit.dart' as _i1041;
import 'presentation/bloc/savings/savings_bloc.dart' as _i32;
import 'presentation/bloc/session/session_cubit.dart' as _i255;
import 'presentation/bloc/settings/settings_bloc.dart' as _i718;
import 'presentation/bloc/stocks/chart_drawings_cubit.dart' as _i631;
import 'presentation/bloc/stocks/chart_indicators_cubit.dart' as _i809;
import 'presentation/bloc/stocks/chart_intervals_cubit.dart' as _i982;
import 'presentation/bloc/stocks/crypto_market_cubit.dart' as _i116;
import 'presentation/bloc/stocks/market_heatmap_cubit.dart' as _i134;
import 'presentation/bloc/stocks/stock_chart_cubit.dart' as _i675;
import 'presentation/bloc/stocks/stocks_bloc.dart' as _i473;
import 'presentation/bloc/transfer/transfer_bloc.dart' as _i217;

extension GetItInjectableX on _i174.GetIt {
  // initializes the registration of main-scope dependencies inside of GetIt
  _i174.GetIt init({
    String? environment,
    _i526.EnvironmentFilter? environmentFilter,
  }) {
    final gh = _i526.GetItHelper(this, environment, environmentFilter);
    final appModule = _$AppModule();
    gh.lazySingleton<_i42.UserDatabase>(() => _i42.UserDatabase());
    gh.lazySingleton<_i519.Client>(() => appModule.httpClient);
    gh.lazySingleton<_i302.Clock>(() => appModule.clock);
    gh.lazySingleton<_i558.FlutterSecureStorage>(() => appModule.secureStorage);
    gh.lazySingleton<_i399.SocketOpener>(() => _i399.SocketOpener());
    gh.lazySingleton<_i765.StatementFileReader>(
      () => _i420.PdfStatementReader(),
    );
    gh.lazySingleton<_i106.AiChatClient>(
      () => _i763.HttpAiChatClient(gh<_i519.Client>()),
    );
    gh.lazySingleton<_i954.SessionGateway>(
      () => _i732.GetItSessionGateway(gh<_i42.UserDatabase>()),
    );
    gh.lazySingleton<_i411.AiReceiptReader>(
      () => _i646.HttpAiReceiptReader(gh<_i519.Client>()),
    );
    gh.lazySingleton<_i620.FileOpener>(() => _i404.SystemFileOpener());
    gh.lazySingleton<_i106.AssistantSettingsRepository>(
      () => _i566.SecureAssistantSettingsRepository(
        gh<_i558.FlutterSecureStorage>(),
      ),
    );
    gh.lazySingleton<_i644.BackupDialogs>(() => _i99.FilePickerBackupDialogs());
    gh.lazySingleton<_i273.BitgetClient>(
      () => _i273.BitgetClient(gh<_i519.Client>()),
    );
    gh.lazySingleton<_i873.DragonFiClient>(
      () => _i873.DragonFiClient(gh<_i519.Client>()),
    );
    gh.lazySingleton<_i269.PhilstocksClient>(
      () => _i269.PhilstocksClient(gh<_i519.Client>()),
    );
    gh.lazySingleton<_i411.ReceiptTextReader>(
      () => _i51.OcrReceiptTextReader(),
    );
    gh.factory<_i134.MarketHeatmapCubit>(
      () => _i134.MarketHeatmapCubit(gh<_i729.StockRepository>()),
    );
    gh.factory<_i631.ChartDrawingsCubit>(
      () => _i631.ChartDrawingsCubit(gh<_i175.SettingsRepository>()),
    );
    gh.factory<_i809.ChartIndicatorsCubit>(
      () => _i809.ChartIndicatorsCubit(gh<_i175.SettingsRepository>()),
    );
    gh.factory<_i982.ChartIntervalsCubit>(
      () => _i982.ChartIntervalsCubit(gh<_i175.SettingsRepository>()),
    );
    gh.factory<_i126.StatementImportCubit>(
      () => _i126.StatementImportCubit(
        gh<_i765.StatementFileReader>(),
        gh<_i411.ReceiptTextReader>(),
        gh<_i411.AiReceiptReader>(),
        gh<_i106.AssistantSettingsRepository>(),
        gh<_i302.Clock>(),
      ),
    );
    gh.lazySingleton<_i255.SessionCubit>(
      () => _i255.SessionCubit(gh<_i954.SessionGateway>()),
    );
    gh.lazySingleton<_i399.BitgetStream>(
      () => _i399.BitgetStream(
        gh<_i273.BitgetClient>(),
        gh<_i399.SocketOpener>(),
      ),
    );
    gh.factory<_i1041.ReceiptScanCubit>(
      () => _i1041.ReceiptScanCubit(
        gh<_i411.ReceiptTextReader>(),
        gh<_i411.AiReceiptReader>(),
        gh<_i106.AssistantSettingsRepository>(),
        gh<_i302.Clock>(),
      ),
    );
    gh.lazySingleton<_i439.CryptoRepository>(
      () => _i779.BitgetCryptoRepository(
        gh<_i273.BitgetClient>(),
        gh<_i399.BitgetStream>(),
        gh<_i302.Clock>(),
      ),
    );
    gh.factory<_i675.StockChartCubit>(
      () => _i675.StockChartCubit(
        gh<_i729.StockRepository>(),
        gh<_i439.CryptoRepository>(),
        gh<_i302.Clock>(),
      ),
    );
    gh.factory<_i116.CryptoMarketCubit>(
      () => _i116.CryptoMarketCubit(gh<_i439.CryptoRepository>()),
    );
    return this;
  }

  // initializes the registration of session-scope dependencies inside of GetIt
  _i174.GetIt initSessionScope({_i174.ScopeDisposeFunc? dispose}) {
    return _i526.GetItHelper(this).initScope(
      'session',
      dispose: dispose,
      init: (_i526.GetItHelper gh) {
        gh.lazySingleton<_i615.IncomeCategoryRepository>(
          () => _i714.CocoonIncomeCategoryRepository(gh<_i816.Cocoon>()),
        );
        gh.lazySingleton<_i176.ExpenseRepository>(
          () => _i730.CocoonExpenseRepository(
            gh<_i816.Cocoon>(),
            gh<_i302.Clock>(),
          ),
        );
        gh.factory<_i479.ExpenseBloc>(
          () => _i479.ExpenseBloc(gh<_i176.ExpenseRepository>()),
        );
        gh.lazySingleton<_i449.AssetRepository>(
          () =>
              _i70.CocoonAssetRepository(gh<_i816.Cocoon>(), gh<_i302.Clock>()),
        );
        gh.lazySingleton<_i694.BudgetRepository>(
          () => _i280.CocoonBudgetRepository(
            gh<_i816.Cocoon>(),
            gh<_i302.Clock>(),
          ),
        );
        gh.lazySingleton<_i620.AttachmentRepository>(
          () => _i1030.CocoonAttachmentRepository(
            gh<_i816.Cocoon>(),
            gh<_i42.UserDatabase>(),
            gh<_i302.Clock>(),
          ),
        );
        gh.lazySingleton<_i230.SavingsRepository>(
          () => _i366.CocoonSavingsRepository(
            gh<_i816.Cocoon>(),
            gh<_i302.Clock>(),
          ),
        );
        gh.lazySingleton<_i729.StockRepository>(
          () => _i704.CocoonStockRepository(
            gh<_i816.Cocoon>(),
            gh<_i302.Clock>(),
            gh<_i873.DragonFiClient>(),
            gh<_i269.PhilstocksClient>(),
          ),
        );
        gh.lazySingleton<_i241.AccountRepository>(
          () => _i874.CocoonAccountRepository(
            gh<_i816.Cocoon>(),
            gh<_i302.Clock>(),
          ),
        );
        gh.factory<_i123.IncomeCategoryBloc>(
          () => _i123.IncomeCategoryBloc(gh<_i615.IncomeCategoryRepository>()),
        );
        gh.lazySingleton<_i615.CategoryRepository>(
          () => _i714.CocoonCategoryRepository(gh<_i816.Cocoon>()),
        );
        gh.lazySingleton<_i175.SettingsRepository>(
          () => _i939.CocoonSettingsRepository(gh<_i816.Cocoon>()),
        );
        gh.lazySingleton<_i16.ReconciliationRepository>(
          () => _i400.CocoonReconciliationRepository(
            gh<_i816.Cocoon>(),
            gh<_i302.Clock>(),
          ),
        );
        gh.factory<_i590.AttachmentBloc>(
          () => _i590.AttachmentBloc(
            gh<_i620.AttachmentRepository>(),
            gh<_i620.FileOpener>(),
          ),
        );
        gh.factory<_i718.SettingsBloc>(
          () => _i718.SettingsBloc(gh<_i175.SettingsRepository>()),
        );
        gh.lazySingleton<_i1073.LoanRepository>(
          () =>
              _i10.CocoonLoanRepository(gh<_i816.Cocoon>(), gh<_i302.Clock>()),
        );
        gh.lazySingleton<_i940.IncomeRepository>(
          () => _i444.CocoonIncomeRepository(
            gh<_i816.Cocoon>(),
            gh<_i302.Clock>(),
          ),
        );
        gh.factory<_i117.CategoryBloc>(
          () => _i117.CategoryBloc(gh<_i615.CategoryRepository>()),
        );
        gh.lazySingleton<_i537.BackupRepository>(
          () => _i1032.CocoonBackupRepository(
            gh<_i816.Cocoon>(),
            gh<_i42.UserDatabase>(),
            gh<_i644.BackupDialogs>(),
            gh<_i302.Clock>(),
          ),
        );
        gh.factory<_i473.StocksBloc>(
          () => _i473.StocksBloc(gh<_i729.StockRepository>()),
        );
        gh.lazySingleton<_i106.FinanceSnapshotSource>(
          () => _i474.RepositoryFinanceSnapshotSource(
            gh<_i302.Clock>(),
            gh<_i175.SettingsRepository>(),
            gh<_i241.AccountRepository>(),
            gh<_i176.ExpenseRepository>(),
            gh<_i940.IncomeRepository>(),
            gh<_i1073.LoanRepository>(),
            gh<_i694.BudgetRepository>(),
            gh<_i449.AssetRepository>(),
            gh<_i729.StockRepository>(),
            gh<_i615.CategoryRepository>(),
            gh<_i615.IncomeCategoryRepository>(),
          ),
        );
        gh.lazySingleton<_i106.LocalMcpHost>(
          () => _i813.LocalMcpServer(gh<_i106.FinanceSnapshotSource>()),
          dispose: _i813.disposeLocalMcpServer,
        );
        gh.factory<_i997.AssetBloc>(
          () => _i997.AssetBloc(gh<_i449.AssetRepository>()),
        );
        gh.factory<_i673.BudgetBloc>(
          () => _i673.BudgetBloc(gh<_i694.BudgetRepository>()),
        );
        gh.factory<_i885.AssistantBloc>(
          () => _i885.AssistantBloc(
            gh<_i106.AssistantSettingsRepository>(),
            gh<_i106.AiChatClient>(),
            gh<_i106.FinanceSnapshotSource>(),
          ),
        );
        gh.factory<_i32.SavingsBloc>(
          () => _i32.SavingsBloc(gh<_i230.SavingsRepository>()),
        );
        gh.factory<_i559.AccountBloc>(
          () => _i559.AccountBloc(gh<_i241.AccountRepository>()),
        );
        gh.factory<_i217.TransferBloc>(
          () => _i217.TransferBloc(gh<_i241.AccountRepository>()),
        );
        gh.factory<_i655.BackupCubit>(
          () => _i655.BackupCubit(gh<_i537.BackupRepository>()),
        );
        gh.factory<_i535.LoanBloc>(
          () => _i535.LoanBloc(gh<_i1073.LoanRepository>()),
        );
        gh.factory<_i109.IncomeBloc>(
          () => _i109.IncomeBloc(gh<_i940.IncomeRepository>()),
        );
        gh.factory<_i478.LedgerBloc>(
          () => _i478.LedgerBloc(
            gh<_i241.AccountRepository>(),
            gh<_i176.ExpenseRepository>(),
            gh<_i940.IncomeRepository>(),
            gh<_i1073.LoanRepository>(),
            gh<_i729.StockRepository>(),
            gh<_i16.ReconciliationRepository>(),
            gh<_i302.Clock>(),
          ),
        );
        gh.factory<_i502.McpServerCubit>(
          () => _i502.McpServerCubit(
            gh<_i106.AssistantSettingsRepository>(),
            gh<_i106.LocalMcpHost>(),
          ),
        );
      },
    );
  }
}

class _$AppModule extends _i329.AppModule {}
