import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../theme/halia_theme.dart';

/// A labelled row of the user colours ([HaliaTheme.userColors]); the chosen
/// one carries a foreground ring.
class ColorSwatches extends StatelessWidget {
  const ColorSwatches({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    return Padding(
      padding: MinimalInsets.horizontal12Vertical8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.text.label),
          const MinimalGap(MinimalSpacing.s8),
          Wrap(
            spacing: MinimalSpacing.s8,
            runSpacing: MinimalSpacing.s8,
            children: [
              for (final c in HaliaTheme.userColors)
                Semantics(
                  button: true,
                  selected: c == value,
                  label: 'Colour ${HaliaTheme.userColors.indexOf(c) + 1}',
                  child: MinimalPressable(
                    onPressed: () => onChanged(c),
                    child: SizedBox.square(
                      dimension: MinimalSpacing.s32,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: HaliaTheme.user(c),
                          shape: CircleBorder(
                            side: c == value
                                ? BorderSide(
                                    color: t.colors.foreground,
                                    width: MinimalSpacing.s2,
                                  )
                                : BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
