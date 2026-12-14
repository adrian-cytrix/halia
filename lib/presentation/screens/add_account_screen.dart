import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/account.dart';
import '../bloc/account/account_bloc.dart';
import '../widgets/account_form.dart';
import '../widgets/lookups.dart';

class AddAccountScreen extends StatelessWidget {
  const AddAccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AccountForm(
      title: 'New account',
      currency: watchDefaultCurrency(context),
      onSave: (d) => context.read<AccountBloc>().add(
        AddAccount(
          Account(
            id: const Uuid().v4(),
            name: d.name,
            type: d.type,
            balance: d.balance,
            iconKey: d.iconKey,
            colorHex: d.colorHex,
          ),
        ),
      ),
    );
  }
}
