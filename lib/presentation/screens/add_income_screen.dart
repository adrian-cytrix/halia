import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/income.dart';
import '../bloc/attachment/attachment_bloc.dart';
import '../bloc/income/income_bloc.dart';
import '../router/record_preset.dart';
import '../widgets/lookups.dart';
import '../widgets/transaction_form.dart';

class AddIncomeScreen extends StatelessWidget {
  const AddIncomeScreen({
    super.key,
    this.loanId = '',
    this.preset = const RecordPreset(),
  });

  /// Set when started from a loan's screen.
  final String loanId;

  /// Fields filled in ahead, e.g. from a bank statement line.
  final RecordPreset preset;

  @override
  Widget build(BuildContext context) {
    return TransactionForm(
      title: 'New income',
      isExpense: false,
      presetLoanId: loanId,
      preset: preset,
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
