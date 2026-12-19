import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/account.dart';
import '../icons.dart';

/// The value of [WalletFilter] that means every wallet.
const allWallets = '';

/// Picks one wallet (account) to narrow a list or chart to, or
/// [allWallets].
class WalletFilter extends StatelessWidget {
  const WalletFilter({
    super.key,
    required this.accounts,
    required this.value,
    required this.onChanged,
  });

  final List<Account> accounts;

  /// An account id, or [allWallets].
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    // A wallet that was deleted while picked falls back to all wallets.
    final known = value == allWallets || accounts.any((a) => a.id == value);
    return MinimalSelect<String>(
      label: 'Wallet',
      value: known ? value : allWallets,
      options: [
        const MinimalSelectOption(
          allWallets,
          'All wallets',
          icon: LucideIcons.layers,
        ),
        for (final a in accounts)
          MinimalSelectOption(a.id, a.name, icon: iconForAccountType(a.type)),
      ],
      onChanged: onChanged,
    );
  }
}
