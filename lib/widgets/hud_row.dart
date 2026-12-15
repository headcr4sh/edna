import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

/// A row of a list the way the game lights one: under the pointer or with
/// the focus it turns solid orange and what is on it black, and a tap
/// anywhere on it does what the row is for, e.g. flip its [HudToggle].
class HudRow extends StatefulWidget {
  const HudRow({super.key, required this.child, this.onTap, this.color});

  final Widget child;

  /// Null leaves the row dark: there is nothing to select.
  final VoidCallback? onTap;

  /// The light of the row, the accent colour of the HUD by default.
  final Color? color;

  /// The colour of what is drawn on a lit row.
  static const Color onLit = EdnaTheme.bgBlack;

  /// Whether the row around [context] is lit.
  static bool isLit(final BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HudRowScope>()?.lit ?? false;

  /// Whether the row around [context] reacts to taps, so the controls on it
  /// need no focus of their own.
  static bool isTappable(final BuildContext context) =>
      context.getInheritedWidgetOfExactType<_HudRowScope>()?.tappable ?? false;

  @override
  State<HudRow> createState() => _HudRowState();
}

class _HudRowState extends State<HudRow> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(final BuildContext context) {
    final tappable = widget.onTap != null;
    final lit = tappable && (_hovered || _focused);
    Widget child = widget.child;
    if (lit) {
      child = IconTheme.merge(
        data: const IconThemeData(color: HudRow.onLit),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: HudRow.onLit),
          child: child,
        ),
      );
    }
    child = _HudRowScope(lit: lit, tappable: tappable, child: child);
    return Material(
      color: lit ? widget.color ?? EdnaTheme.orange : Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        onHover: (hovered) => setState(() => _hovered = hovered),
        onFocusChange: (focused) => setState(() => _focused = focused),
        hoverColor: Colors.transparent,
        focusColor: Colors.transparent,
        highlightColor: Colors.transparent,
        splashColor: HudRow.onLit.withValues(alpha: 0.15),
        // One node for screen readers: the row with its toggle.
        child: tappable ? MergeSemantics(child: child) : child,
      ),
    );
  }
}

class _HudRowScope extends InheritedWidget {
  const _HudRowScope({
    required this.lit,
    required this.tappable,
    required super.child,
  });

  final bool lit;
  final bool tappable;

  @override
  bool updateShouldNotify(final _HudRowScope old) =>
      old.lit != lit || old.tappable != tappable;
}
