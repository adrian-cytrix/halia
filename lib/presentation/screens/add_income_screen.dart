import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/income.dart';
import '../bloc/attachment/attachment_bloc.dart';
import '../bloc/income/income_bloc.dart';
import '../widgets/lookups.dart';
import '../widgets/transaction_form.dart';

class AddIncomeScreen extends StatelessWidget {
  const AddIncomeScreen({super.key, this.loanId = '', this.note = ''});

  /// Set when started from a loan's screen.
  final String loanId;
  final String note;

  @override
  Widget build(BuildContext context) {
    return TransactionForm(
      title: 'New income',
      isExpense: false,
      presetLoanId: loanId,
      presetNote: note,
      categories: watchIncomeCategories(context),
      // Saves the income and credits the account in one transaction.
      onSave: (d, files) {
        final income = Income(
          id: const Uuid().v4(),
          amount: d.amount,
          categoryId: d.categoryId,
          date: d.date,
          note: d.note,
          accountId: d.accountId,
          loanId: d.loanId,
        );
        context.read<IncomeBloc>().add(AddIncome(income));
        if (files.added.isNotEmpty) {
          context.read<AttachmentBloc>().add(
            AddAttachments(income.id, files.added),
          );
        }
      },
    );
  }
}
