import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/transfer.dart';
import '../bloc/transfer/transfer_bloc.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import '../widgets/lookups.dart';

/// A recorded transfer: change its date and note, or delete it. Amount and
/// accounts are fixed; to change them, delete it and make a new one.
class EditTransferScreen extends StatelessWidget {
  const EditTransferScreen({super.key, required this.transferId});

  final String transferId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<TransferBloc>().state;
    final transfer = state is TransferLoaded
        ? state.transfers.where((t) => t.id == transferId).firstOrNull
        : null;
    if (transfer == null) {
      return MinimalScaffold(
        topBar: const MinimalAppBar(title: 'Transfer'),
        body: state is TransferLoaded
            ? const MinimalEmptyState(
                icon: LucideIcons.arrowLeftRight,
                title: 'This transfer no longer exists',
              )
            : const MinimalLoadingState(),
      );
    }
    return _TransferForm(key: ValueKey(transfer.id), transfer: transfer);
  }
}

class _TransferForm extends HookWidget {
  const _TransferForm({super.key, required this.transfer});

  final Transfer transfer;

  @override
  Widget build(BuildContext context) {
    final t = transfer;
    final date = useState(t.date);
    final note = useTextEditingController(text: t.note);
    final accounts = watchAccounts(context);
    final fromName =
        accountById(accounts, t.fromAccountId)?.name ?? 'Deleted account';
    final toName =
        accountById(accounts, t.toAccountId)?.name ?? 'Deleted account';
    final known = !t.amount.isZero;
    final amount = MoneyFormatter.format(t.amount);
    final bloc = context.read<TransferBloc>();

    void save() {
      bloc.add(
        UpdateTransferDetails(t.id, date: date.value, note: note.text.trim()),
      );
      context.pop();
    }

    Future<void> delete() async {
      final ok = await showMinimalDialog<bool>(
        context,
        builder: (_) => MinimalDialog(
          title: 'Delete this transfer?',
          message: t.isRecovered
              ? 'It is removed from History. No balance changes.'
              : '$amount goes back from $toName to $fromName.',
          confirmLabel: 'Delete',
          cancelLabel: 'Keep',
          destructive: true,
        ),
      );
      if ((ok ?? false) && context.mounted) {
        bloc.add(DeleteTransfer(t.id));
        context.pop();
      }
    }

    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: 'Transfer',
        actions: [
          MinimalIconButton(
            LucideIcons.trash2,
            label: 'Delete',
            onPressed: delete,
          ),
        ],
      ),
      body: MinimalForm(
        onSubmit: save,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MinimalListSection(
              children: [
                MinimalListTile(title: 'From', meta: fromName, dense: true),
                MinimalListTile(title: 'To', meta: toName, dense: true),
                MinimalListTile(
                  title: 'Amount',
                  meta: known ? amount : 'Not recorded',
                  dense: true,
                ),
              ],
            ),
            MinimalFormSection(
              footer: t.isRecovered
                  ? 'Made before transfers were recorded. Your balances '
                        'already include it.'
                  : 'To change the amount or accounts, delete this transfer '
                        'and make a new one.',
              children: [
                MinimalDatePicker(
                  label: 'Date',
                  value: date.value,
                  mode: MinimalDatePickerMode.date,
                  last: DateTime.now(),
                  onChanged: (v) => date.value = v,
                ),
                MinimalTextField(
                  label: 'Note',
                  hint: 'Optional',
                  controller: note,
                ),
              ],
            ),
          ],
        ),
      ),
      footer: MinimalButton('Save', expand: true, onPressed: save),
    );
  }
}
