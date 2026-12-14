import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/money/money.dart';
import '../bloc/settings/settings_bloc.dart';
import '../format/money_formatter.dart';
import '../icons.dart';

/// What a hidden amount shows instead of its digits.
const kHiddenAmount = '*****';

extension PrivateAmounts on BuildContext {
  /// Whether amounts are masked; rebuilds the caller when it changes.
  bool get amountsHidden =>
      select<SettingsBloc, bool>((b) => b.state.hideAmounts);

  /// [money] formatted, or "₱*****" while amounts are hidden.
  String amount(Money money, {bool signed = false}) => amountsHidden
      ? '${MoneyFormatter.symbolFor(money.currency)}$kHiddenAmount'
      : MoneyFormatter.format(money, signed: signed);
}

/// [money] formatted, or "₱*****" when [hidden]. For text built ahead
/// of time (chart read-outs, tooltips), where [PrivateAmounts.amount]
/// can't be called.
String maskAmount(Money money, bool hidden, {bool signed = false}) => hidden
    ? '${MoneyFormatter.symbolFor(money.currency)}$kHiddenAmount'
    : MoneyFormatter.format(money, signed: signed);

/// The eye button that hides or shows amounts.
class HideAmountsButton extends StatelessWidget {
  const HideAmountsButton({super.key});

  @override
  Widget build(BuildContext context) {
    final hidden = context.amountsHidden;
    return MinimalIconButton(
      hidden ? LucideIcons.eyeOff : LucideIcons.eye,
      label: hidden ? 'Show amounts' : 'Hide amounts',
      onPressed: () =>
          context.read<SettingsBloc>().add(SetHideAmounts(!hidden)),
    );
  }
}
