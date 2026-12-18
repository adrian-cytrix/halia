import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../bloc/asset/asset_bloc.dart';
import '../bloc/attachment/attachment_bloc.dart';
import '../bloc/expense/expense_bloc.dart';
import '../icons.dart';
import '../widgets/lookups.dart';
import '../widgets/transaction_form.dart';
import 'assets_screen.dart';
import '../widgets/side_sheet.dart';

class EditExpenseScreen extends StatelessWidget {
  const EditExpenseScreen({super.key, required this.expenseId});

  final String expenseId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ExpenseBloc>().state;
    final expense = state is ExpenseLoaded
        ? state.expenses.where((e) => e.id == expenseId).firstOrNull
        : null;
    if (expense == null) {
      return MinimalScaffold(
        topBar: MinimalAppBar(
          title: 'Expense',
          leading: sideSheetLeading(context),
        ),
        body: state is ExpenseLoaded
            ? const MinimalEmptyState(
                icon: LucideIcons.receipt,
                title: 'This expense no longer exists',
              )
            : const MinimalLoadingState(),
      );
    }
    final bloc = context.read<ExpenseBloc>();
    final categories = watchExpenseCategories(context);
    final asset = context.select<AssetBloc, int>((b) {
      final s = b.state;
      return s is AssetLoaded
          ? s.byId(assetIdForExpense(expenseId))?.usefulLifeMonths ?? 0
          : 0;
    });
    return TransactionForm(
      key: ValueKey(expense.id),
      title: 'Edit expense',
      isExpense: true,
      recordId: expense.id,
      categories: categories,
      initial: (
        amount: expense.amount,
        categoryId: expense.categoryId,
        accountId: expense.accountId,
        loanId: expense.loanId,
        paidByLender: expense.paidByLender,
        budgetId: expense.budgetId,
        date: expense.date,
        note: expense.note,
        assetLifeMonths: asset,
      ),
      // The repository refunds the old amount and charges the new one in
      // one transaction.
      onSave: (d, files) {
        final updated = expense.copyWith(
          amount: d.amount,
          categoryId: d.categoryId,
          accountId: d.accountId,
          loanId: d.loanId,
          paidByLender: d.paidByLender,
          budgetId: d.budgetId,
          date: d.date,
          note: d.note,
        );
        bloc.add(UpdateExpense(updated));
        applyAttachmentChanges(context, expense.id, files);
        syncExpenseAsset(
          context,
          updated,
          lifeMonths: d.assetLifeMonths,
          categoryName: categoryById(categories, d.categoryId).name,
        );
      },
      onDelete: () {
        bloc.add(DeleteExpense(expense.id));
        context.read<AttachmentBloc>().add(DeleteAttachmentsOf(expense.id));
        syncExpenseAsset(context, expense, lifeMonths: 0, categoryName: '');
      },
    );
  }
}
