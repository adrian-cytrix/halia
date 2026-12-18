import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/expense.dart';
import '../bloc/attachment/attachment_bloc.dart';
import '../bloc/expense/expense_bloc.dart';
import 'assets_screen.dart';
import '../widgets/lookups.dart';
import '../widgets/transaction_form.dart';

class AddExpenseScreen extends StatelessWidget {
  const AddExpenseScreen({super.key, this.loanId = '', this.note = ''});

  /// Set when started from a loan's screen.
  final String loanId;
  final String note;

  @override
  Widget build(BuildContext context) {
    final categories = watchExpenseCategories(context);
    return TransactionForm(
      title: 'New expense',
      isExpense: true,
      presetLoanId: loanId,
      presetNote: note,
      categories: categories,
      // Saves the expense and debits the account in one transaction.
      onSave: (d, files) {
        final expense = Expense(
          id: const Uuid().v4(),
          amount: d.amount,
          categoryId: d.categoryId,
          date: d.date,
          note: d.note,
          budgetId: d.budgetId,
          accountId: d.accountId,
          loanId: d.loanId,
          paidByLender: d.paidByLender,
        );
        context.read<ExpenseBloc>().add(AddExpense(expense));
        if (files.added.isNotEmpty) {
          context.read<AttachmentBloc>().add(
            AddAttachments(expense.id, files.added),
          );
        }
        syncExpenseAsset(
          context,
          expense,
          lifeMonths: d.assetLifeMonths,
          categoryName: categoryById(categories, d.categoryId).name,
        );
      },
    );
  }
}
