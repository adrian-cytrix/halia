import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_host.dart' show MinimalChromeMetrics;
import 'package:minimal_ui/minimal_ui.dart';

import '../icons.dart';

import 'adaptive.dart';

/// The go_router [Page] for a record form (expense, income, trade).
///
/// From [Breakpoints.rail] up the form slides in from the right edge as a
/// side sheet over the dimmed page it was opened from, the way shadcn's
/// Sheet does: Escape, a tap on the dimmed page or the close button closes
/// it. On a phone it is a normal full-screen page.
class SideSheetPage<T> extends Page<T> {
  const SideSheetPage({required this.child, super.key, super.name});

  /// The form: a `MinimalScaffold` whose `MinimalAppBar` takes
  /// [sideSheetLeading] as its `leading`.
  final Widget child;

  /// How wide the sheet is: minimal_ui keeps form rows to a 320 px
  /// measure, and this is that measure plus the page's gutters, close to
  /// shadcn's own sheet.
  static const double width = 360;

  /// Whether a window this wide shows forms as a side sheet.
  static bool showsSheetAt(double width) => width >= Breakpoints.rail;

  @override
  Route<T> createRoute(BuildContext context) {
    if (!showsSheetAt(MediaQuery.sizeOf(context).width)) {
      return _FullPageRoute<T>(this);
    }
    final t = context.minimalTheme;
    return RawSideSheetRoute<T>(
      settings: this,
      width: width,
      barrierColor: t.overlay,
      barrierLabel: MinimalLocalizations.of(context).close,
      semanticLabel: name,
      dampingRatio: MinimalChromeMetrics.routeDamping,
      stiffness: MinimalChromeMetrics.sheetStiffness,
      builder: (context, sheet) => _SideSheetPanel(child: child),
    );
  }
}

/// [SideSheetPage] on a phone: a plain pushed page, as `MinimalPage` gives.
class _FullPageRoute<T> extends PageRoute<T>
    with MaterialRouteTransitionMixin<T> {
  _FullPageRoute(SideSheetPage<T> page) : super(settings: page);

  @override
  Widget buildContent(BuildContext context) =>
      (settings as SideSheetPage<T>).child;

  @override
  bool get maintainState => true;
}

/// Marks the widgets inside a side sheet, so a form's top bar shows a close
/// `x` rather than a back arrow.
class _InSideSheet extends InheritedWidget {
  const _InSideSheet({required super.child});

  @override
  bool updateShouldNotify(_InSideSheet oldWidget) => false;
}

/// The close `x` for a form's `MinimalAppBar.leading` when the form stands in
/// a side sheet; null (the bar's own back button) on a full page.
Widget? sideSheetLeading(BuildContext context) {
  if (context.getInheritedWidgetOfExactType<_InSideSheet>() == null) {
    return null;
  }
  return MinimalIconButton(
    LucideIcons.x,
    label: MinimalLocalizations.of(context).close,
    variant: MinimalIconButtonVariant.ghost,
    onPressed: () => Navigator.of(context).maybePop(),
  );
}

class _SideSheetPanel extends StatelessWidget {
  const _SideSheetPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final edge = BorderSide(color: t.colors.border);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.colors.background,
        border: rtl ? Border(right: edge) : Border(left: edge),
        boxShadow: t.shadowLg,
      ),
      child: ClipRect(child: _InSideSheet(child: child)),
    );
  }
}
