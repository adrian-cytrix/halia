import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/savings_challenge.dart';
import '../bloc/savings/savings_bloc.dart';
import '../icons.dart';
import '../router/routes.dart';
import '../widgets/ipon_boxes.dart';
import '../widgets/lookups.dart';
import '../widgets/private_amounts.dart';

String savingsMethodLabel(SavingsMethod m) => switch (m) {
  SavingsMethod.up => 'Going up (paakyat)',
  SavingsMethod.down => 'Going down (pababa)',
  SavingsMethod.draw => 'Drawn (bunutan)',
  SavingsMethod.pairs => 'Small and big (magkapares)',
  SavingsMethod.pick => 'You pick (ikaw ang pumili)',
  SavingsMethod.fixed => 'Same amount',
};

String savingsFrequencyLabel(SavingsFrequency f) => switch (f) {
  SavingsFrequency.daily => 'Every day',
  SavingsFrequency.weekly => 'Every week',
  SavingsFrequency.everyTwoWeeks => 'Every 2 weeks',
  SavingsFrequency.twiceMonthly => 'Twice a month',
  SavingsFrequency.monthly => 'Every month',
};

/// "8 of 31 days", "2 of 4 times".
String _of(SavingsChallenge c, int ticked, int all) {
  final what = !c.byDay
      ? 'amounts'
      : c.frequency == SavingsFrequency.daily
      ? 'days'
      : 'times';
  return '$ticked of $all $what';
}

String _progress(SavingsChallenge c) => _of(c, c.ticks.length, c.slots);

void _openChallenge(BuildContext context, SavingsChallenge c) =>
    context.pushNamed(
      Routes.iponChallenge.name,
      pathParameters: {'challengeId': c.id},
    );

/// What a challenge asks for today, or next, in a few words.
String _todayLine(BuildContext context, SavingsChallenge c, DateTime today) {
  if (c.isDone) return 'Finished';
  if (!c.byDay) return 'Pick any amount left';
  final slot = c.slotOn(today);
  if (slot != null) {
    return c.ticks.containsKey(slot)
        ? 'Today done'
        : 'Today: ${context.amount(c.planned(slot))}';
  }
  final next = c.nextSlot(today);
  return next == null
      ? 'Ended ${formatDay(c.endOn)}'
      : '${formatDay(c.dayOf(next))}: ${context.amount(c.planned(next))}';
}

/// Rows of challenges, each with today's amount and what is saved.
class _ChallengeList extends StatelessWidget {
  const _ChallengeList(this.challenges);

  final List<SavingsChallenge> challenges;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    return MinimalListSection(
      children: [
        for (final c in challenges)
          MinimalListTile(
            title: c.name,
            subtitle: '${_todayLine(context, c, today)} · ${_progress(c)}',
            icon: LucideIcons.piggyBank,
            meta: context.amount(c.saved),
            chevron: true,
            onTap: () => _openChallenge(context, c),
          ),
      ],
    );
  }
}

/// One challenge: totals, the month's calendar to tick, and every month.
class IponChallengeScreen extends HookWidget {
  const IponChallengeScreen({super.key, required this.challengeId});

  final String challengeId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SavingsBloc>().state;
    final c = state is SavingsLoaded ? state.byId(challengeId) : null;
    // The month shown; null until the user moves off today's.
    final picked = useState<int?>(null);
    if (c == null) {
      return MinimalScaffold(
        topBar: const MinimalAppBar(title: 'Ipon challenge'),
        body: state is SavingsLoading
            ? const MinimalLoadingState()
            : const MinimalEmptyState(
                icon: LucideIcons.piggyBank,
                title: 'This challenge no longer exists',
              ),
      );
    }
    final today = DateTime.now();
    final todaySlot = c.byDay ? c.slotOn(today) : null;
    final next = c.nextSlot(today);

    void toggle(int slot) => context.read<SavingsBloc>().add(
      TickSavings(c.id, slot, ticked: !c.ticks.containsKey(slot)),
    );

    Future<void> delete() async {
      final sure =
          await showMinimalDialog<bool>(
            context,
            builder: (_) => const MinimalDialog(
              title: 'Delete this challenge?',
              message:
                  'Its ticks are removed. Transfers it already made stay in '
                  'History, and no balance changes.',
              confirmLabel: 'Delete',
              cancelLabel: 'Keep',
              destructive: true,
            ),
          ) ??
          false;
      if (sure && context.mounted) {
        context.read<SavingsBloc>().add(DeleteChallenge(c.id));
        context.pop();
      }
    }

    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: c.name,
        subtitle: c.method == SavingsMethod.fixed
            ? '${shortAmount(c.amount)} ${savingsFrequencyLabel(c.frequency).toLowerCase()}'
            // Without the Filipino word, to fit a phone.
            : savingsMethodLabel(c.method).split(' (').first,
        actions: [
          const HideAmountsButton(),
          MinimalIconButton(
            LucideIcons.pencil,
            label: 'Edit challenge',
            onPressed: () => context.pushNamed(
              Routes.editIpon.name,
              pathParameters: {'challengeId': c.id},
            ),
          ),
          MinimalIconButton(
            LucideIcons.trash2,
            label: 'Delete challenge',
            onPressed: delete,
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MinimalStatRow(
            children: [
              MinimalStat(label: 'Saved', value: context.amount(c.saved)),
              MinimalStat(label: 'Left', value: context.amount(c.left)),
              if (c.byDay)
                MinimalStat(
                  label: todaySlot != null || next == null
                      ? 'Today'
                      : 'Next, ${formatDay(c.dayOf(next))}',
                  value: switch (todaySlot ?? next) {
                    null => 'None',
                    final s when c.ticks.containsKey(s) => 'Done',
                    final s => context.amount(c.planned(s)),
                  },
                )
              else
                MinimalStat(
                  label: 'Amounts left',
                  value: '${c.slots - c.ticks.length}',
                ),
            ],
          ),
          Padding(
            padding: MinimalInsets.horizontal16Vertical12,
            child: MinimalMeter(
              label: today.isBefore(c.startOn)
                  ? 'Starts ${formatDay(c.startOn)}'
                  : 'Until ${formatDay(c.endOn)}',
              value: c.ticks.length / c.slots,
              valueLabel: _progress(c),
            ),
          ),
          _WalletLink(c),
          if (c.byDay)
            _Calendar(
              c,
              index: picked.value ?? _currentMonth(c, today),
              today: today,
              onMonth: (i) => picked.value = i,
              onToggle: toggle,
            )
          else ...[
            const MinimalSectionHeader('Tick an amount'),
            Padding(
              padding: MinimalInsets.horizontal16,
              child: IponAmountGrid(challenge: c, onToggle: toggle),
            ),
          ],
          const MinimalGap(MinimalSpacing.s24),
        ],
      ),
    );
  }

  static int _currentMonth(SavingsChallenge c, DateTime today) {
    if (today.isBefore(c.startOn)) return 0;
    final i = c.months.indexWhere(
      (m) => !m.month.isBefore(DateTime(today.year, today.month)),
    );
    return i < 0 ? c.months.length - 1 : i;
  }
}

/// The two accounts a tick moves money between, or how to connect them.
class _WalletLink extends StatelessWidget {
  const _WalletLink(this.challenge);

  final SavingsChallenge challenge;

  @override
  Widget build(BuildContext context) {
    final accounts = watchAccounts(context);
    final from = accountById(accounts, challenge.fromAccountId);
    final to = accountById(accounts, challenge.toAccountId);
    final (title, subtitle) = !challenge.connected
        ? (
            'Not connected to Wallet',
            'Ticks only keep count. Tap to choose accounts.',
          )
        : from == null || to == null
        ? (
            'Choose the accounts again',
            'One of them was deleted, so ticks can’t move money.',
          )
        : ('${from.name} to ${to.name}', 'Each tick moves the money');
    return MinimalListSection(
      children: [
        MinimalListTile(
          title: title,
          subtitle: subtitle,
          icon: LucideIcons.arrowLeftRight,
          meta: challenge.connected && to != null
              ? context.amount(to.balance)
              : null,
          chevron: true,
          onTap: () => context.pushNamed(
            Routes.editIpon.name,
            pathParameters: {'challengeId': challenge.id},
          ),
        ),
      ],
    );
  }
}

class _Calendar extends StatelessWidget {
  const _Calendar(
    this.challenge, {
    required this.index,
    required this.today,
    required this.onMonth,
    required this.onToggle,
  });

  final SavingsChallenge challenge;
  final int index;
  final DateTime today;
  final ValueChanged<int> onMonth;
  final ValueChanged<int> onToggle;

  /// Wide enough for the calendar and the months side by side.
  static const _sideBySide = 860.0;

  @override
  Widget build(BuildContext context) {
    final c = challenge;
    final months = c.months;
    final m = months[index];
    final t = context.minimalTheme;
    final count = m.lastSlot - m.firstSlot + 1;

    final calendar = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: MinimalInsets.horizontal16Vertical12,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(formatMonth(m.month), style: t.text.h3),
                    Text(
                      '${context.amount(m.saved)} of '
                      '${context.amount(m.target)} · '
                      '${_of(c, m.ticked, count)}',
                      style: t.text.caption,
                    ),
                  ],
                ),
              ),
              MinimalIconButton(
                LucideIcons.chevronLeft,
                label: 'Previous month',
                onPressed: index == 0 ? null : () => onMonth(index - 1),
              ),
              MinimalIconButton(
                LucideIcons.chevronRight,
                label: 'Next month',
                onPressed: index == months.length - 1
                    ? null
                    : () => onMonth(index + 1),
              ),
            ],
          ),
        ),
        Padding(
          padding: MinimalInsets.horizontal16,
          child: IponMonthGrid(
            challenge: c,
            month: m,
            today: today,
            onToggle: onToggle,
          ),
        ),
      ],
    );

    final table = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MinimalSectionHeader('Every month'),
        MinimalTable(
          columns: const [
            MinimalColumn('Month'),
            MinimalColumn('Target', numeric: true),
            MinimalColumn('Saved', numeric: true),
            MinimalColumn('Done', numeric: true),
          ],
          rows: [
            for (final (i, x) in months.indexed)
              MinimalTableRow([
                MinimalCell(formatMonth(x.month), strong: i == index),
                MinimalCell(context.amount(x.target)),
                MinimalCell(context.amount(x.saved)),
                MinimalCell('${x.ticked}/${x.lastSlot - x.firstSlot + 1}'),
              ], onPressed: () => onMonth(i)),
            MinimalTableRow([
              const MinimalCell('Total', strong: true),
              MinimalCell(context.amount(c.target), strong: true),
              MinimalCell(context.amount(c.saved), strong: true),
              MinimalCell('${c.ticks.length}/${c.slots}', strong: true),
            ]),
          ],
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, box) => box.maxWidth < _sideBySide
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [calendar, table],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: calendar),
                Expanded(child: table),
              ],
            ),
    );
  }
}

/// The Wallet page's section for ipon challenges.
class IponWalletSection extends StatelessWidget {
  const IponWalletSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SavingsBloc>().state;
    void add() => context.pushNamed(Routes.addIpon.name);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MinimalSectionHeader(
          'Ipon challenge',
          trailing: MinimalIconButton(
            LucideIcons.plus,
            label: 'New ipon challenge',
            size: MinimalButtonSize.small,
            onPressed: add,
          ),
        ),
        switch (state) {
          SavingsLoading() => const SizedBox.shrink(),
          SavingsError(:final failure) => MinimalListSection(
            children: [
              MinimalListTile(
                title: "Couldn't load your challenges",
                subtitle: '${failure.userMessage} Tap to try again.',
                icon: LucideIcons.piggyBank,
                onTap: () =>
                    context.read<SavingsBloc>().add(const LoadSavings()),
              ),
            ],
          ),
          SavingsLoaded(:final challenges) when challenges.isEmpty =>
            MinimalListSection(
              children: [
                MinimalListTile(
                  title: 'Start an ipon challenge',
                  subtitle: 'Save a little each day and tick it off',
                  icon: LucideIcons.piggyBank,
                  chevron: true,
                  onTap: add,
                ),
              ],
            ),
          SavingsLoaded(:final challenges) => _ChallengeList(challenges),
        },
      ],
    );
  }
}
