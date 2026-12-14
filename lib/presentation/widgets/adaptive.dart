import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

/// Window widths where the layout changes. Under [rail] the phone layout
/// (bottom bar); from [rail] a rail of icons at the side; from [sidebar] a
/// sidebar with labels.
abstract final class Breakpoints {
  static const double rail = 640;
  static const double sidebar = 1100;

  /// The widest a page's content gets; wider windows centre it.
  static const double content = 1200;
}

enum NavLayout { bottomBar, rail, sidebar }

NavLayout navLayoutOf(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  if (w >= Breakpoints.sidebar) return NavLayout.sidebar;
  if (w >= Breakpoints.rail) return NavLayout.rail;
  return NavLayout.bottomBar;
}

/// Keeps a page at a readable width in a wide window: centred, with the
/// space either side in the sunken ground and a hairline down each edge.
/// On a phone it is the page as it is.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth <= Breakpoints.content + 48) return child;
        final t = context.minimalTheme;
        final edge = BorderSide(color: t.colors.border);
        return ColoredBox(
          color: t.colors.sunken,
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: t.colors.background,
                border: Border(left: edge, right: edge),
              ),
              child: SizedBox(
                width: Breakpoints.content,
                height: c.maxHeight,
                child: MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(size: Size(Breakpoints.content, c.maxHeight)),
                  child: child,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
