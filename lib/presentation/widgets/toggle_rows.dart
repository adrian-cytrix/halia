import 'package:flutter/widgets.dart';
import 'package:minimal_ui/minimal_ui.dart';

/// A small single-choice toggle group that goes on to another row when it is
/// too wide: the group itself drops labels that don't fit.
class ToggleRows<T> extends StatelessWidget {
  const ToggleRows({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  final List<MinimalToggleItem<T>> items;

  /// The one on; null for none of [items].
  final T? selected;
  final ValueChanged<T> onSelected;

  /// Room for one short label, such as "15m", at the normal text size.
  static const _itemWidth = 45.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final width = MediaQuery.textScalerOf(context).scale(_itemWidth);
      final perRow = c.maxWidth.isFinite
          ? (c.maxWidth ~/ width).clamp(1, items.length)
          : items.length;
      return Wrap(
        spacing: MinimalSpacing.s4,
        runSpacing: MinimalSpacing.s4,
        children: [
          for (var i = 0; i < items.length; i += perRow)
            MinimalToggleGroup<T>(
              small: true,
              selected: {
                for (final item in items.skip(i).take(perRow))
                  if (item.value == selected) item.value,
              },
              items: items.skip(i).take(perRow).toList(),
              onChanged: (v) {
                if (v.isNotEmpty) onSelected(v.first);
              },
            ),
        ],
      );
    },
  );
}
