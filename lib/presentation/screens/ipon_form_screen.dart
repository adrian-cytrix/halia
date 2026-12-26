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
    final newId = useMemoized(() => const Uuid().v4());
    final seed = useMemoized(
      () => existing?.seed ?? Random().nextInt(0x7fffffff),
    );
    final name = useTextEditingController(
      text: existing?.name ?? 'Ipon challenge',
    );
    final method = useState(existing?.method ?? SavingsMethod.up);
    final frequency = useState(existing?.frequency ?? SavingsFrequency.daily);
    final amount = useTextEditingController(
      text: '${existing?.amount.amount ?? 1}',
    );
    final step = useTextEditingController(
      text: '${existing?.step.amount ?? 1}',
    );
    useListenable(Listenable.merge([amount, step]));
    final start = useState(firstStart);
    final end = useState(existing?.endOn ?? DateTime(firstStart.year, 12, 31));
    final connect = useState(existing?.connected ?? true);
    final fromId = useState(existing?.fromAccountId ?? '');
    final toId = useState(existing?.toAccountId ?? '');
    final nameError = useState<String?>(null);
    final amountError = useState<String?>(null);
    final stepError = useState<String?>(null);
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

    final thisYear = DateTime.now().year;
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
    final sameEachTime = method.value == SavingsMethod.fixed;

    Money? typed(TextEditingController field) =>
        validateAmount(field.text, currency) == null
        ? Money.parse(field.text, currency)
        : null;

    final draft = SavingsChallenge(
      id: existing?.id ?? newId,
      name: name.text.trim(),
      method: method.value,
      currency: currency,
      frequency: frequency.value,
      startOn: start.value,
      endOn: end.value,
      amount: typed(amount),
      step: typed(step),
      seed: seed,
      fromAccountId: connect.value ? from?.id ?? '' : '',
      toAccountId: connect.value ? to?.id ?? '' : '',
    );

    final datesError = draft.days < 1
        ? 'The last day must be after the first'
        : draft.days > SavingsChallenge.maxDays
        ? 'A challenge can last up to five years'
        : draft.slots < 1
        ? 'No saving day falls between those dates'
        : null;

    void save() {
      nameError.value = name.text.trim().isEmpty ? 'Enter a name' : null;
      amountError.value = validateAmount(amount.text, currency);
      stepError.value = sameEachTime
          ? null
          : validateAmount(step.text, currency);
      pickError.value = connect.value && (from == null || to == null)
          ? 'Choose both accounts, or turn off Connect to Wallet'
          : null;
      if (nameError.value != null ||
          amountError.value != null ||
          stepError.value != null ||
          pickError.value != null ||
          datesError != null) {
        return;
      }
      context.read<SavingsBloc>().add(SaveChallenge(draft));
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
                '${savingsFrequencyLabel(frequency.value).toLowerCase()}, '
                '${formatDay(start.value)} to ${formatDay(end.value)}. The '
                'amounts and dates are fixed once a box is ticked.',
              )
            else ...[
              MinimalSelect<SavingsFrequency>(
                label: 'How often',
                value: frequency.value,
                options: [
                  for (final f in SavingsFrequency.values)
                    MinimalSelectOption(f, savingsFrequencyLabel(f)),
                ],
                onChanged: (v) => frequency.value = v,
              ),
              if (_when(frequency.value, start.value) case final days?)
                note(days),
              MinimalSelect<SavingsMethod>(
                label: 'Order',
                value: method.value,
                options: [
                  for (final m in SavingsMethod.values)
                    MinimalSelectOption(m, savingsMethodLabel(m)),
                ],
                onChanged: (v) => method.value = v,
              ),
              if (_example(draft) case final example?) note(example),
              MinimalTextField(
                key: const ValueKey('ipon-amount'),
                label: sameEachTime
                    ? 'Amount each time (${currency.code})'
                    : 'Smallest amount (${currency.code})',
                controller: amount,
                mono: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                error: amountError.value,
                onChanged: (_) => amountError.value = null,
              ),
              if (sameEachTime)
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
                    selected: amount.text.trim(),
                    onSelected: (v) {
                      amount.text = v;
                      amountError.value = null;
                    },
                  ),
                )
              else
                MinimalTextField(
                  key: const ValueKey('ipon-step'),
                  label: 'Difference between amounts (${currency.code})',
                  controller: step,
                  mono: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  error: stepError.value,
                  onChanged: (_) => stepError.value = null,
                ),
              Padding(
                padding: const EdgeInsets.only(top: MinimalSpacing.s8),
                child: ToggleRows<int>(
                  items: [
                    for (var y = thisYear; y < thisYear + 5; y++)
                      MinimalToggleItem(y, label: '$y'),
                  ],
                  selected:
                      end.value == DateTime(end.value.year, 12, 31) &&
                          start.value == _startIn(end.value.year)
                      ? end.value.year
                      : null,
                  onSelected: (y) {
                    start.value = _startIn(y);
                    end.value = DateTime(y, 12, 31);
                  },
                ),
              ),
              MinimalDatePicker(
                label: 'First day',
                value: start.value,
                mode: MinimalDatePickerMode.date,
                onChanged: (v) {
                  start.value = DateTime(v.year, v.month, v.day);
                  if (end.value.isBefore(v)) {
                    end.value = DateTime(v.year, 12, 31);
                  }
                },
              ),
              MinimalDatePicker(
                label: 'Last day',
                value: end.value,
                mode: MinimalDatePickerMode.date,
                onChanged: (v) => end.value = DateTime(v.year, v.month, v.day),
              ),
              if (datesError != null)
                note(datesError, error: true)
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
                'Each tick is a transfer, not an expense. A transfer you make '
                'to that account ticks the boxes it covers. For a piggy bank, '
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

  /// The first day for year [y]: 1 January, or today in the current year.
  static DateTime _startIn(int y) {
    final now = DateTime.now();
    return y == now.year ? DateTime(now.year, now.month, now.day) : DateTime(y);
  }

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  /// Which days [f] falls on; null for every day.
  static String? _when(SavingsFrequency f, DateTime start) => switch (f) {
    SavingsFrequency.daily => null,
    SavingsFrequency.weekly =>
      'On ${_weekdays[start.weekday - 1]}s, '
          'like the first day',
    SavingsFrequency.everyTwoWeeks =>
      'Every second ${_weekdays[start.weekday - 1]}, from the first day',
    SavingsFrequency.twiceMonthly =>
      'On the 15th and the last day of the month',
    SavingsFrequency.monthly =>
      start.day > 28
          ? 'On day ${start.day}, or the last day of a shorter month'
          : 'On day ${start.day}, like the first day',
  };

  /// The first amounts in order: "₱1, ₱365, ₱2, ₱364…".
  static String? _example(SavingsChallenge c) {
    if (c.method == SavingsMethod.pick) return 'Tick any amount, any time';
    if (c.slots < 1) return null;
    if (c.method == SavingsMethod.fixed) {
      return '${shortAmount(c.amount)} each time';
    }
    final first = [
      for (var s = 1; s <= min(4, c.slots); s++) shortAmount(c.planned(s)),
    ].join(', ');
    return c.slots > 4 ? '$first…' : first;
  }

  /// "₱66,795 in all, 365 times from ₱1 to ₱365. Heaviest month: Dec 2027,
  /// ₱10,850."
  static String _summary(SavingsChallenge c) {
    final total = '${shortAmount(c.target)} in all, ${c.slots} times';
    if (c.method == SavingsMethod.fixed) {
      return '$total ${shortAmount(c.amount)}.';
    }
    final biggest = c.amount + c.step.times(Decimal.fromInt(c.slots - 1));
    final range =
        '$total from ${shortAmount(c.amount)} to ${shortAmount(biggest)}.';
    if (!c.byDay) return range;
    final top = c.months.reduce((a, b) => b.target > a.target ? b : a);
    return '$range Heaviest month: ${formatMonth(top.month)}, '
        '${shortAmount(top.target)}.';
  }
}
