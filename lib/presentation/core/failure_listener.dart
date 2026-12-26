import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/failures.dart';
import '../bloc/account/account_bloc.dart';
import '../bloc/asset/asset_bloc.dart';
import '../bloc/attachment/attachment_bloc.dart';
import '../bloc/budget/budget_bloc.dart';
import '../bloc/expense/expense_bloc.dart';
import '../bloc/income/income_bloc.dart';
import '../bloc/loan/loan_bloc.dart';
import '../bloc/savings/savings_bloc.dart';
import '../bloc/settings/settings_bloc.dart';
import '../bloc/stocks/stocks_bloc.dart';
import '../bloc/stocks/stocks_state.dart';
import '../bloc/transfer/transfer_bloc.dart';

/// Shows a toast for every failed write, from any data bloc, so screens
/// that close right after dispatching still surface errors.
class FailureListener extends StatelessWidget {
  const FailureListener({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    void show(BuildContext context, Failure? f) {
      if (f != null) showMinimalSnackBar(context, f.userMessage);
    }

    return MultiBlocListener(
      listeners: [
        BlocListener<AccountBloc, AccountState>(
          listener: (c, s) => show(c, s is AccountLoaded ? s.failure : null),
        ),
        BlocListener<ExpenseBloc, ExpenseState>(
          listener: (c, s) => show(c, s is ExpenseLoaded ? s.failure : null),
        ),
        BlocListener<IncomeBloc, IncomeState>(
          listener: (c, s) => show(c, s is IncomeLoaded ? s.failure : null),
        ),
        BlocListener<BudgetBloc, BudgetState>(
          listener: (c, s) => show(c, s is BudgetLoaded ? s.failure : null),
        ),
        BlocListener<LoanBloc, LoanState>(
          listener: (c, s) => show(c, s is LoanLoaded ? s.failure : null),
        ),
        BlocListener<AssetBloc, AssetState>(
          listener: (c, s) => show(c, s is AssetLoaded ? s.failure : null),
        ),
        BlocListener<SavingsBloc, SavingsState>(
          listener: (c, s) => show(c, s is SavingsLoaded ? s.failure : null),
        ),
        BlocListener<AttachmentBloc, AttachmentState>(
          listener: (c, s) => show(c, s is AttachmentLoaded ? s.failure : null),
        ),
        BlocListener<TransferBloc, TransferState>(
          listener: (c, s) => show(c, s is TransferLoaded ? s.failure : null),
        ),
        BlocListener<SettingsBloc, SettingsState>(
          listener: (c, s) => show(c, s.failure),
        ),
        BlocListener<StocksBloc, StocksState>(
          listenWhen: (a, b) => b.failure != null && a.failure != b.failure,
          listener: (c, s) => show(c, s.failure),
        ),
      ],
      child: child,
    );
  }
}
