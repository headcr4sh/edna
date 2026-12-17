import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/focus_visible.dart';
import 'package:material_ui/material_ui.dart';

/// A row of a list the way the game lights one: under the pointer or with
/// the focus it turns solid orange and what is on it black, and a tap
/// anywhere on it does what the row is for, e.g. flip its [HudToggle] or
/// open its dropdown.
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
  void initState() {
    super.initState();
    FocusVisible.watch();
    FocusVisible.shown.addListener(_focusShown);
  }

  @override
  void dispose() {
    FocusVisible.shown.removeListener(_focusShown);
    super.dispose();
  }

  void _focusShown() {
    if (_focused) setState(() {});
  }

  @override
  Widget build(final BuildContext context) {
    final tappable = widget.onTap != null;
    final lit =
        tappable && (_hovered || (_focused && FocusVisible.shown.value));
    // The same widgets lit or not: a control which takes the focus lights
    // the row, and must not lose its state to that.
    final theme = Theme.of(context);
    Widget child = Theme(
      data: lit ? _litTheme(theme) : theme,
      child: IconTheme.merge(
        data: IconThemeData(color: lit ? HudRow.onLit : null),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: lit ? HudRow.onLit : null),
          child: widget.child,
        ),
      ),
    );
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
        // One node for screen readers: the row with its control.
        child: tappable ? MergeSemantics(child: child) : child,
      ),
    );
  }
}

/// Black buttons and sliders on the lit row; menus and tooltips which open
/// from it keep their own colours.
ThemeData _litTheme(final ThemeData theme) {
  const ink = WidgetStatePropertyAll<Color>(HudRow.onLit);
  final overlay = WidgetStatePropertyAll<Color>(
    HudRow.onLit.withValues(alpha: 0.12),
  );
  ButtonStyle style(final ButtonStyle? style) => (style ?? const ButtonStyle())
      .copyWith(foregroundColor: ink, iconColor: ink, overlayColor: overlay);
  return theme.copyWith(
    textButtonTheme: TextButtonThemeData(
      style: style(theme.textButtonTheme.style),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: style(theme.iconButtonTheme.style),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: style(theme.outlinedButtonTheme.style).copyWith(
        side: const WidgetStatePropertyAll(BorderSide(color: HudRow.onLit)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: (theme.filledButtonTheme.style ?? const ButtonStyle()).copyWith(
        backgroundColor: ink,
        foregroundColor: WidgetStatePropertyAll(theme.colorScheme.primary),
        overlayColor: WidgetStatePropertyAll(
          theme.colorScheme.primary.withValues(alpha: 0.12),
        ),
      ),
    ),
    sliderTheme: theme.sliderTheme.copyWith(
      activeTrackColor: HudRow.onLit,
      inactiveTrackColor: HudRow.onLit.withValues(alpha: 0.3),
      thumbColor: HudRow.onLit,
      overlayColor: HudRow.onLit.withValues(alpha: 0.12),
    ),
  );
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
