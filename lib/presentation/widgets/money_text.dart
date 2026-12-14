import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/money/money.dart';
import 'private_amounts.dart';

/// An amount in mono tabular figures, coloured by sign.
///
/// [signed] shows "+" for positive amounts and colours them as gains;
/// [lead] uses the larger `figure` style for a line's leading total.
class MoneyText extends StatelessWidget {
  const MoneyText(
    this.money, {
    super.key,
    this.signed = false,
    this.lead = false,
    this.giant = false,
  });

  final Money money;
  final bool signed;
  final bool lead;
  final bool giant;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final color = money.isZero
        ? t.colors.mutedForeground
        : money.isNegative
        ? t.colors.destructive
        : signed
        ? t.colors.success
        : t.colors.foreground;
    final base = giant
        ? t.text.giant
        : lead
        ? t.text.figure
        : t.text.mono;
    return Text(
      context.amount(money, signed: signed),
      style: base.copyWith(color: color),
      textAlign: TextAlign.end,
    );
  }
}
