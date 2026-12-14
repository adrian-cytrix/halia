import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:minimal_ui/minimal_host.dart' show MinimalShellInsets;

import '../icons.dart';
import '../widgets/adaptive.dart';
import 'routes.dart';

/// The five tabs with an add action for new expenses, incomes and
/// transfers: a bar along the bottom on phones, a rail on tablets, and on
/// a computer a sidebar that collapses to the rail and opens again.
class MainShell extends HookWidget {
  const MainShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const _items = [
    MinimalNavItem(LucideIcons.layoutDashboard, 'Home'),
    MinimalNavItem(LucideIcons.wallet, 'Wallet'),
    MinimalNavItem(LucideIcons.history, 'History'),
    MinimalNavItem(LucideIcons.chartLine, 'Invest'),
    MinimalNavItem(LucideIcons.settings, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    void go(int i) =>
        shell.goBranch(i, initialLocation: i == shell.currentIndex);
    final layout = navLayoutOf(context);
    if (layout == NavLayout.bottomBar) {
      final bar = MinimalNavigationBar.heightIn(
        MediaQuery.paddingOf(context).bottom,
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          MinimalShellInsets(allowance: bar, child: shell),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: MinimalNavigationBar(
              items: _items,
              selectedIndex: shell.currentIndex,
              onDestinationSelected: go,
              action: LucideIcons.plus,
              actionLabel: 'Add',
              actionAccent: true,
              onAction: () => showAddActions(context),
            ),
          ),
        ],
      );
    }
    final t = context.minimalTheme;
    final collapsed = useState(false);
    final wide = layout == NavLayout.sidebar;
    final Widget nav = wide && !collapsed.value
        ? MinimalNavigationDrawer(
            width: 232,
            header: Padding(
              padding: const EdgeInsets.fromLTRB(
                MinimalSpacing.s8,
                MinimalSpacing.s16,
                MinimalSpacing.s8,
                MinimalSpacing.s16,
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      'assets/brand/halia_logo_256.png',
                      width: 28,
                      height: 28,
                      errorBuilder: (_, _, _) => const SizedBox(width: 28),
                    ),
                  ),
                  const MinimalGap(MinimalSpacing.s8),
                  Expanded(
                    child: Text(
                      'Halia',
                      style: t.text.body.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  MinimalIconButton(
                    LucideIcons.panelLeftClose,
                    label: 'Collapse sidebar',
                    size: MinimalButtonSize.small,
                    onPressed: () => collapsed.value = true,
                  ),
                ],
              ),
            ),
            sections: const [MinimalNavigationSection(destinations: _items)],
            selectedIndex: shell.currentIndex,
            onDestinationSelected: go,
            footer: Padding(
              padding: const EdgeInsets.all(MinimalSpacing.s8),
              child: MinimalButton(
                'Add',
                icon: LucideIcons.plus,
                expand: true,
                onPressed: () => showAddActions(context),
              ),
            ),
          )
        : MinimalNavigationRail(
            destinations: _items,
            selectedIndex: shell.currentIndex,
            onDestinationSelected: go,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: MinimalSpacing.s12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // On a computer the rail is the collapsed sidebar.
                  if (wide) ...[
                    MinimalIconButton(
                      LucideIcons.panelLeftOpen,
                      label: 'Expand sidebar',
                      onPressed: () => collapsed.value = false,
                    ),
                    const MinimalGap(MinimalSpacing.s8),
                  ],
                  MinimalIconButton(
                    LucideIcons.plus,
                    label: 'Add',
                    onPressed: () => showAddActions(context),
                  ),
                ],
              ),
            ),
          );
    return ColoredBox(
      color: t.colors.background,
      child: SafeArea(
        right: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            nav,
            Expanded(
              child: MinimalShellInsets(
                allowance: 0,
                child: ReadableWidth(child: shell),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The add sheet shared by the tab bar and the dashboard.
Future<void> showAddActions(BuildContext context) => showMinimalActionSheet(
  context,
  title: 'Add',
  actions: [
    MinimalActionSheetAction(
      'Expense',
      icon: LucideIcons.arrowUpRight,
      onPressed: () => context.pushNamed(Routes.addExpense.name),
    ),
    MinimalActionSheetAction(
      'Income',
      icon: LucideIcons.arrowDownLeft,
      onPressed: () => context.pushNamed(Routes.addIncome.name),
    ),
    MinimalActionSheetAction(
      'Transfer',
      icon: LucideIcons.arrowLeftRight,
      onPressed: () => context.pushNamed(Routes.transfer.name),
    ),
    MinimalActionSheetAction(
      'Budget',
      icon: LucideIcons.target,
      onPressed: () => context.pushNamed(Routes.addBudget.name),
    ),
  ],
);
