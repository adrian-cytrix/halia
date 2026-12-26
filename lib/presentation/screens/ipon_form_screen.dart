import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/savings_challenge.dart';
import '../../domain/money/money.dart';
import '../bloc/savings/savings_bloc.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import '../router/routes.dart';
import '../widgets/ipon_boxes.dart';
import '../widgets/lookups.dart';
import '../widgets/toggle_rows.dart';
import 'ipon_screen.dart';

/// The first day of a new challenge: today, or the coming 1 January when the
/// year is nearly over.
DateTime defaultIponStart(DateTime now) => now.month == 12
    ? DateTime(now.year + 1)
    : DateTime(now.year, now.month, now.day);

/// Starts or edits an ipon challenge. Once a box is ticked only its name and
/// accounts can change.
class IponFormScreen extends HookWidget {
  const IponFormScreen({super.key, this.challengeId});

  /// Null for a new challenge.
  final String? challengeId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SavingsBloc>().state;
    final existing = challengeId == null
        ? null
        : (state is SavingsLoaded ? state.byId(challengeId!) : null);
    final accounts = watchAccounts(context);
    final defaultCurrency = watchDefaultCurrency(context);

    final firstStart = useMemoized(
      () => existing?.startOn ?? defaultIponStart(DateTime.now()),
    );
    final seed = useMemoized(
      () => existing?.seed ?? Random().nextInt(0x7fffffff),
    );
    final name = useTextEditingController(
      text: existing?.name ?? 'Ipon ${firstStart.year}',
    );
    final method = useState(existing?.method ?? SavingsMethod.up);
    final daily = useTextEditingController(
      text: existing?.daily?.amount.toString() ?? '20',
    );
    useListenable(daily);
    final start = useState(firstStart);
    final end = useState(existing?.endOn ?? DateTime(firstStart.year, 12, 31));
    final connect = useState(existing?.connected ?? true);
    final fromId = useState(existing?.fromAccountId ?? '');
    final toId = useState(existing?.toAccountId ?? '');
    final nameError = useState<String?>(null);
    final dailyError = useState<String?>(null);
    final pickError = useState<String?>(null);

    if (challengeId != null && existing == null) {
      return MinimalScaffold(
        topBar: const MinimalAppBar(title: 'Edit challenge'),
        body: state is SavingsLoading
            ? const MinimalLoadingState()
            : const MinimalEmptyState(
                icon: LucideIcons.piggyBank,
                title: 'This challenge no longer exists',
              ),
      );
    }

    final locked = existing != null && existing.ticks.isNotEmpty;
    final from = accountById(accounts, fromId.value);
    final to = accountById(accounts, toId.value);
    // The amounts are fixed in one currency once started.
    final currency = locked
        ? existing.currency
        : connect.value && from != null
        ? from.currency
        : existing?.currency ?? defaultCurrency;
    final sources = [
      for (final a in accounts)
        if (!locked || a.currency == currency) a,
    ];
    final targets = [
      for (final a in accounts)
        if (a.id != from?.id && a.currency == currency) a,
    ];
    final dailyAmount = Money.tryParse(daily.text, currency);

    SavingsChallenge build() => SavingsChallenge(
      id: existing?.id ?? const Uuid().v4(),
      name: name.text.trim(),
      method: method.value,
      currency: currency,
      startOn: start.value,
      endOn: end.value,
      daily: method.value == SavingsMethod.fixed ? dailyAmount : null,
      seed: seed,
      fromAccountId: connect.value ? from?.id ?? '' : '',
      toAccountId: connect.value ? to?.id ?? '' : '',
    );

    final draft = build();
    final lengthError = draft.slots < 1
        ? 'The last day must be after the first'
        : draft.slots > SavingsChallenge.maxDays
        ? 'A challenge can last up to a year'
        : null;

    void save() {
      nameError.value = name.text.trim().isEmpty ? 'Enter a name' : null;
      dailyError.value = method.value == SavingsMethod.fixed
          ? validateAmount(daily.text, currency)
          : null;
      pickError.value = connect.value && (from == null || to == null)
          ? 'Choose both accounts, or turn off Connect to Wallet'
          : null;
      if (nameError.value != null ||
          dailyError.value != null ||
          pickError.value != null ||
          lengthError != null) {
        return;
      }
      context.read<SavingsBloc>().add(SaveChallenge(build()));
      context.pop();
    }

    final t = context.minimalTheme;
    Widget note(String text, {bool error = false}) => Padding(
      padding: const EdgeInsets.only(top: MinimalSpacing.s4),
      child: Text(
        text,
        style: error
            ? t.text.caption.copyWith(color: t.colors.destructive)
            : t.text.caption,
      ),
    );

    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: existing == null ? 'New ipon challenge' : 'Edit challenge',
      ),
      body: MinimalForm(
        onSubmit: save,
        child: MinimalFormSection(
          children: [
            MinimalTextField(
              label: 'Name',
              controller: name,
              error: nameError.value,
              onChanged: (_) => nameError.value = null,
            ),
            if (locked)
              note(
                '${savingsMethodLabel(method.value)}, '
                '${formatDay(start.value)} to ${formatDay(end.value)}. The '
                'amounts and dates are fixed once a box is ticked.',
              )
            else ...[
              MinimalSelect<SavingsMethod>(
                label: 'How to save',
                value: method.value,
                options: [
                  for (final (m, hint) in const [
                    (SavingsMethod.up, '₱1, ₱2, ₱3, up to the last day'),
                    (SavingsMethod.down, 'Biggest first, ₱1 at the end'),
                    (SavingsMethod.draw, 'Every amount once, in mixed order'),
                    (SavingsMethod.pairs, '₱1, ₱365, ₱2, ₱364'),
                    (SavingsMethod.pick, 'Tick any amount you can that day'),
                    (SavingsMethod.fixed, '₱20, ₱50, ₱100 or your own'),
                  ])
                    MinimalSelectOption(
                      m,
                      savingsMethodLabel(m),
                      subtitle: hint.replaceAll(
                        '₱',
                        MoneyFormatter.symbolFor(currency),
                      ),
                    ),
                ],
                onChanged: (v) => method.value = v,
              ),
              if (method.value == SavingsMethod.fixed) ...[
                MinimalTextField(
                  key: const ValueKey('ipon-daily'),
                  label: 'Each day (${currency.code})',
                  controller: daily,
                  mono: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  error: dailyError.value,
                  onChanged: (_) => dailyError.value = null,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: MinimalSpacing.s4),
                  child: ToggleRows<String>(
                    items: const [
                      MinimalToggleItem('20', label: '20'),
                      MinimalToggleItem('50', label: '50'),
                      MinimalToggleItem('100', label: '100'),
                      MinimalToggleItem('200', label: '200'),
                      MinimalToggleItem('500', label: '500'),
                      MinimalToggleItem('1000', label: '1000'),
                    ],
                    selected: daily.text.trim(),
                    onSelected: (v) {
                      daily.text = v;
                      dailyError.value = null;
                    },
                  ),
                ),
              ],
              MinimalDatePicker(
                label: 'First day',
                value: start.value,
                mode: MinimalDatePickerMode.date,
                onChanged: (v) {
                  final year = start.value.year;
                  start.value = v;
                  end.value = DateTime(v.year, 12, 31);
                  if (name.text == 'Ipon $year') name.text = 'Ipon ${v.year}';
                },
              ),
              MinimalDatePicker(
                label: 'Last day',
                value: end.value,
                mode: MinimalDatePickerMode.date,
                onChanged: (v) => end.value = v,
              ),
              if (lengthError != null)
                note(lengthError, error: true)
              else
                note(_summary(draft)),
            ],
            MinimalSwitch(
              value: connect.value,
              onChanged: (v) {
                connect.value = v;
                pickError.value = null;
              },
              label: 'Connect to Wallet',
              showLabel: true,
            ),
            if (!connect.value)
              note('Ticks only keep count. No account balance changes.')
            else ...[
              MinimalSelect<String>(
                key: const ValueKey('ipon-from'),
                label: 'Take the money from',
                value: from?.id,
                prompt: 'Choose an account',
                options: [
                  for (final a in sources)
                    MinimalSelectOption(
                      a.id,
                      a.name,
                      subtitle: MoneyFormatter.format(a.balance),
                      icon: iconForAccountType(a.type),
                    ),
                ],
                onChanged: (v) {
                  final picked = accountById(accounts, v);
                  fromId.value = v;
                  if (to?.id == v || to?.currency != picked?.currency) {
                    toId.value = '';
                  }
                  pickError.value = null;
                },
              ),
              MinimalSelect<String>(
                key: ValueKey('ipon-to-${from?.id}'),
                label: 'Keep it in',
                value: targets.any((a) => a.id == to?.id) ? to!.id : null,
                prompt: targets.isEmpty
                    ? 'No other ${currency.code} account'
                    : 'Choose an account',
                options: [
                  for (final a in targets)
                    MinimalSelectOption(
                      a.id,
                      a.name,
                      subtitle: MoneyFormatter.format(a.balance),
                      icon: iconForAccountType(a.type),
                    ),
                ],
                onChanged: (v) {
                  toId.value = v;
                  pickError.value = null;
                },
              ),
              if (pickError.value case final e?) note(e, error: true),
              note(
                'Each tick is a transfer, not an expense. For a piggy bank, '
                'add a cash account for it.',
              ),
              MinimalButton(
                'New account',
                icon: LucideIcons.plus,
                variant: MinimalButtonVariant.secondary,
                onPressed: () => context.pushNamed(Routes.addAccount.name),
              ),
            ],
          ],
        ),
      ),
      footer: MinimalButton(
        existing == null ? 'Start challenge' : 'Save challenge',
        expand: true,
        onPressed: save,
      ),
    );
  }

  /// "₱66,795 in 365 days. Heaviest month: Dec 2027, ₱10,850."
  static String _summary(SavingsChallenge c) {
    final total = '${shortAmount(c.target)} in ${c.slots} days.';
    if (!c.byDay || c.method == SavingsMethod.fixed) return total;
    final top = c.months.reduce((a, b) => b.target > a.target ? b : a);
    return '$total Heaviest month: ${formatMonth(top.month)}, '
        '${shortAmount(top.target)}.';
  }
}
