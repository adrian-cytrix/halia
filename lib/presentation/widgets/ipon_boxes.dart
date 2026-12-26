import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/savings_challenge.dart';
import '../../domain/money/money.dart';
import '../format/money_formatter.dart';
import '../icons.dart';
import 'lookups.dart';
import 'private_amounts.dart';

/// "₱361", or "₱20.50" when there are centavos to show.
String shortAmount(Money m) {
  final text = MoneyFormatter.format(m);
  return m.amount.isInteger ? text.split('.').first : text;
}

const _gap = MinimalSpacing.s4;

/// A month of a challenge as a calendar, Sunday first; tap a day to tick it.
class IponMonthGrid extends StatelessWidget {
  const IponMonthGrid({
    super.key,
    required this.challenge,
    required this.month,
    required this.today,
    required this.onToggle,
  });

  final SavingsChallenge challenge;
  final SavingsMonth month;

  final DateTime today;
  final ValueChanged<int> onToggle;

  static const _weekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    // Empty places before the first day; Sunday is 7 in Dart.
    final lead = month.month.weekday % 7;
    final count = DateTime(month.month.year, month.month.month + 1, 0).day;
    final weeks = ((lead + count) / 7).ceil();
    return Column(
      children: [
        Row(
          children: [
            for (final d in _weekdays)
              Expanded(
                child: Text(
                  d,
                  textAlign: TextAlign.center,
                  style: t.text.caption,
                ),
              ),
          ],
        ),
        const MinimalGap(MinimalSpacing.s8),
        for (var w = 0; w < weeks; w++)
          Padding(
            padding: const EdgeInsets.only(bottom: _gap),
            child: Row(
              spacing: _gap,
              children: [
                for (var d = 0; d < 7; d++)
                  Expanded(child: _at(context, w * 7 + d - lead, count)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _at(BuildContext context, int i, int count) {
    if (i < 0 || i >= count) return const SizedBox.shrink();
    final day = DateTime(month.month.year, month.month.month, i + 1);
    final slot = challenge.slotOn(day);
    if (slot == null) return _PlainDay(day.day);
    return _Box(
      challenge: challenge,
      slot: slot,
      corner: '${day.day}',
      label: formatDay(day),
      today: slot == challenge.slotOn(today),
      missed: day.isBefore(DateTime(today.year, today.month, today.day)),
      onToggle: onToggle,
    );
  }
}

/// A day with nothing to save.
class _PlainDay extends StatelessWidget {
  const _PlainDay(this.day);

  final int day;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    return Container(
      height: _Box._height,
      padding: const EdgeInsets.all(MinimalSpacing.s4),
      child: Text(
        '$day',
        textScaler: TextScaler.noScaling,
        style: t.text.caption.copyWith(color: t.colors.textTertiary),
      ),
    );
  }
}

/// Every amount of a "you pick" challenge, to tick in any order.
class IponAmountGrid extends StatelessWidget {
  const IponAmountGrid({
    super.key,
    required this.challenge,
    required this.onToggle,
  });

  final SavingsChallenge challenge;
  final ValueChanged<int> onToggle;

  static const _minWidth = 56.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final perRow = ((c.maxWidth + _gap) ~/ (_minWidth + _gap)).clamp(1, 15);
      final width = (c.maxWidth - _gap * (perRow - 1)) / perRow;
      return Wrap(
        spacing: _gap,
        runSpacing: _gap,
        children: [
          for (var slot = 1; slot <= challenge.slots; slot++)
            SizedBox(
              // Down a hair, so rounding never pushes one to the next row.
              width: width - 0.01,
              child: _Box(
                challenge: challenge,
                slot: slot,
                label: 'Box $slot',
                onToggle: onToggle,
              ),
            ),
        ],
      );
    },
  );
}

class _Box extends StatelessWidget {
  const _Box({
    required this.challenge,
    required this.slot,
    required this.label,
    required this.onToggle,
    this.corner,
    this.today = false,
    this.missed = false,
  });

  final SavingsChallenge challenge;
  final int slot;
  final String label;
  final String? corner;
  final bool today;

  /// Its day has passed; shown while it isn't ticked.
  final bool missed;
  final ValueChanged<int> onToggle;

  static const _height = 56.0;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final tick = challenge.ticks[slot];
    final ticked = tick != null;
    final ink = ticked ? t.colors.primaryForeground : t.colors.foreground;
    final amount = context.amountsHidden
        ? '•••'
        : shortAmount(tick?.amount ?? challenge.planned(slot));
    final shape = t.shapes.small.copyWith(
      side: BorderSide(
        color: today ? t.colors.primary : t.colors.border,
        width: today ? MinimalSpacing.s2 : 1,
      ),
    );
    return MinimalPressable(
      onPressed: () => onToggle(slot),
      checked: ticked,
      semanticLabel: !ticked && missed
          ? '$label, $amount, missed'
          : '$label, $amount',
      shape: shape,
      face: ticked ? t.colors.primary : null,
      ink: ticked ? ink : null,
      child: ExcludeSemantics(
        child: Container(
          height: _height,
          padding: const EdgeInsets.all(MinimalSpacing.s4),
          decoration: ShapeDecoration(
            color: ticked ? t.colors.primary : t.colors.card,
            shape: shape,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (corner case final day?)
                    Text(
                      day,
                      textScaler: TextScaler.noScaling,
                      style: t.text.caption.copyWith(
                        color: ticked
                            ? ink
                            : missed
                            ? t.colors.destructive
                            : t.colors.mutedForeground,
                      ),
                    ),
                  const Spacer(),
                  if (ticked) Icon(LucideIcons.check, size: 14, color: ink),
                ],
              ),
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      amount,
                      style: t.text.mono.copyWith(color: ink),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
