import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../bloc/attachment/attachment_bloc.dart';
import '../bloc/income/income_bloc.dart';
import '../icons.dart';
import '../widgets/lookups.dart';
import '../widgets/transaction_form.dart';
import '../widgets/side_sheet.dart';

class EditIncomeScreen extends StatelessWidget {
  const EditIncomeScreen({super.key, required this.incomeId});

  final String incomeId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<IncomeBloc>().state;
    final income = state is IncomeLoaded
        ? state.incomes.where((e) => e.id == incomeId).firstOrNull
        : null;
    if (income == null) {
      return MinimalScaffold(
        topBar: MinimalAppBar(
          title: 'Income',
          leading: sideSheetLeading(context),
        ),
        body: state is IncomeLoaded
            ? const MinimalEmptyState(
                icon: LucideIcons.banknote,
                title: 'This income no longer exists',
              )
            : const MinimalLoadingState(),
      );
    }
    final bloc = context.read<IncomeBloc>();
    return TransactionForm(
      key: ValueKey(income.id),
      title: 'Edit income',
      isExpense: false,
      recordId: income.id,
      categories: watchIncomeCategories(context),
      initial: (
        amount: income.amount,
        categoryId: income.categoryId,
        accountId: income.accountId,
        loanId: income.loanId,
        paidByLender: false,
        assetLifeMonths: 0,
        budgetId: '',
        date: income.date,
        note: income.note,
      ),
      onSave: (d, files) {
        bloc.add(
          UpdateIncome(
            income.copyWith(
              amount: d.amount,
              categoryId: d.categoryId,
              accountId: d.accountId,
              loanId: d.loanId,
              date: d.date,
              note: d.note,
            ),
          ),
        );
        applyAttachmentChanges(context, income.id, files);
      },
      onDelete: () {
        bloc.add(DeleteIncome(income.id));
        context.read<AttachmentBloc>().add(DeleteAttachmentsOf(income.id));
      },
    );
  }
}
