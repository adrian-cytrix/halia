import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../bloc/account/account_bloc.dart';
import '../icons.dart';
import '../widgets/account_form.dart';
import '../widgets/lookups.dart';

class EditAccountScreen extends StatelessWidget {
  const EditAccountScreen({super.key, required this.accountId});

  final String accountId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AccountBloc>().state;
    final account = accountById(watchAccounts(context), accountId);
    if (account == null) {
      return MinimalScaffold(
        topBar: const MinimalAppBar(title: 'Account'),
        body: state is AccountLoaded
            ? const MinimalEmptyState(
                icon: LucideIcons.wallet,
                title: 'This account no longer exists',
              )
            : const MinimalLoadingState(),
      );
    }
    final bloc = context.read<AccountBloc>();
    return AccountForm(
      key: ValueKey(account.id),
      title: 'Edit account',
      currency: account.currency,
      initial: (
        name: account.name,
        type: account.type,
        balance: account.balance,
        iconKey: account.iconKey,
        colorHex: account.colorHex,
      ),
      onSave: (d) => bloc.add(
        UpdateAccount(
          account.copyWith(
            name: d.name,
            type: d.type,
            balance: d.balance,
            iconKey: d.iconKey,
            colorHex: d.colorHex,
          ),
        ),
      ),
      onDelete: () => bloc.add(DeleteAccount(account.id)),
    );
  }
}
