import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/account.dart';
import '../../domain/money/money.dart';
import '../bloc/account/account_bloc.dart';
import '../bloc/asset/asset_bloc.dart';
import '../widgets/private_amounts.dart';
import '../icons.dart';
import '../router/routes.dart';
import '../theme/halia_theme.dart';
import '../widgets/lookups.dart';
import 'ipon_screen.dart';

class WalletScreen extends StatelessWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AccountBloc>().state;
    final currency = watchDefaultCurrency(context);
    void add() => context.pushNamed(Routes.addAccount.name);

    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: 'Wallet',
        actions: [
          const HideAmountsButton(),
          MinimalIconButton(
            LucideIcons.handCoins,
            label: 'Loans',
            onPressed: () => context.pushNamed(Routes.loans.name),
          ),
          MinimalIconButton(
            LucideIcons.laptop,
            label: 'Personal assets',
            onPressed: () => context.pushNamed(Routes.assets.name),
          ),
          MinimalIconButton(
            LucideIcons.arrowLeftRight,
            label: 'Transfer',
            onPressed: () => context.pushNamed(Routes.transfer.name),
          ),
          MinimalIconButton(
            LucideIcons.plus,
            label: 'New account',
            onPressed: add,
          ),
        ],
      ),
      body: switch (state) {
        AccountLoading() => const MinimalLoadingState(),
        AccountError(:final failure) => MinimalErrorState(
          title: "Couldn't load accounts",
          message: failure.userMessage,
          onRetry: () => context.read<AccountBloc>().add(const LoadAccounts()),
        ),
        AccountLoaded(:final accounts) when accounts.isEmpty =>
          MinimalEmptyState(
            icon: LucideIcons.wallet,
            title: 'No accounts yet',
            body: 'Add your bank, e-wallet or cash to start tracking.',
            actionLabel: 'Add account',
            onAction: add,
          ),
        AccountLoaded(:final accounts) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MinimalStatRow(
              children: [
                MinimalStat(
                  label: 'Total in ${currency.code}',
                  large: true,
                  // Accounts in other currencies are listed but not summed.
                  value: context.amount(
                    accounts
                        .where((a) => a.currency == currency)
                        .map((a) => a.balance)
                        .sum(currency),
                  ),
                ),
                MinimalStat(label: 'Accounts', value: '${accounts.length}'),
              ],
            ),
            MinimalSectionHeader('Accounts', count: '${accounts.length}'),
            MinimalListSection(
              children: [
                for (final a in accounts)
                  MinimalListTile(
                    title: a.name,
                    subtitle: accountTypeLabel(a.type),
                    icon: iconForKey(a.iconKey),
                    iconColor: HaliaTheme.user(a.colorHex),
                    meta: context.amount(a.balance),
                    chevron: true,
                    // A bank account opens on its ledger, which has Edit.
                    onTap: () => context.pushNamed(
                      a.type == AccountType.bank
                          ? Routes.accountLedger.name
                          : Routes.editAccount.name,
                      pathParameters: {'accountId': a.id},
                    ),
                  ),
              ],
            ),
            const IponWalletSection(),
            const _AssetsLink(),
          ],
        ),
      },
    );
  }
}

/// A row under the accounts that opens Personal assets, with their net
/// value today, so the page is easy to find.
class _AssetsLink extends StatelessWidget {
  const _AssetsLink();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AssetBloc>().state;
    final now = DateTime.now();
    final assets = state is AssetLoaded
        ? [
            for (final a in state.assets)
              if (!a.soldBy(now)) a,
          ]
        : const [];
    final currency = watchDefaultCurrency(context);
    final net = assets
        .where((a) => a.cost.currency == currency)
        .map((a) => a.netOn(now) as Money)
        .sum(currency);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MinimalSectionHeader('Things you own'),
        MinimalListSection(
          children: [
            MinimalListTile(
              title: 'Personal assets',
              subtitle: assets.isEmpty
                  ? 'Laptop, fridge and more, with depreciation'
                  : '${assets.length} '
                        '${assets.length == 1 ? 'item' : 'items'} · net value',
              icon: LucideIcons.laptop,
              meta: assets.isEmpty ? null : context.amount(net),
              chevron: true,
              onTap: () => context.pushNamed(Routes.assets.name),
            ),
          ],
        ),
      ],
    );
  }
}
