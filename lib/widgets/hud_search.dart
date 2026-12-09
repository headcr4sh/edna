import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:material_ui/material_ui.dart';

/// The measures every search bar shares, so that the search of each page
/// sits in the same place and looks the same: comms, galaxy map, locker, ...
abstract final class HudSearch {
  /// The height of the field and of the [HudToolButton]s next to it.
  static const double height = 48;

  /// Around the search bar at the top of a page.
  static const EdgeInsets padding = EdgeInsets.fromLTRB(12, 12, 12, 4);

  /// Between the field and the buttons next to or below it, and between
  /// those buttons.
  static const double gap = 8;

  /// Between the field and the list of its matches below it.
  static const double resultsGap = 4;

  /// How far the corners are cut.
  static const double cut = 8;

  /// The glass behind fields and buttons: neither clear, which lets what is
  /// behind - the galaxy map - fight with the text, nor solid, which tears
  /// a hole in the HUD.
  static Color get fill => EdnaTheme.panelBg.withValues(alpha: 0.82);

  /// The frame of a panel of the search, e.g. the list of matches.
  static ShapeBorder get panelShape => HudCutBorder(
    cut: cut,
    side: BorderSide(color: EdnaTheme.panelBorder),
  );
}

/// The search field of a page: a magnifying glass, a hint and - once
/// something is typed - a button to clear it again.
class HudSearchField extends StatelessWidget {
  const HudSearchField({
    super.key,
    this.controller,
    required this.hintText,
    this.onChanged,
  });

  /// Without one, the field keeps its text itself and offers no clear button.
  final TextEditingController? controller;
  final String hintText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    InputBorder border(final Color color, {final bool glow = false}) =>
        HudCutInputBorder(
          cut: HudSearch.cut,
          glow: glow,
          borderSide: BorderSide(color: color),
        );
    Widget field(final TextEditingValue? value) => TextField(
      controller: controller,
      onChanged: onChanged,
      textAlignVertical: TextAlignVertical.center,
      decoration: InputDecoration(
        hintText: hintText,
        isDense: true,
        filled: true,
        fillColor: HudSearch.fill,
        hoverColor: accent.withValues(alpha: 0.06),
        constraints: const BoxConstraints.tightFor(height: HudSearch.height),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        prefixIcon: Icon(Icons.search, color: EdnaTheme.label),
        suffixIcon: value == null || value.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.clear),
                tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                onPressed: () {
                  controller!.clear();
                  onChanged?.call('');
                },
              ),
        border: border(EdnaTheme.panelBorder),
        enabledBorder: border(EdnaTheme.panelBorder),
        focusedBorder: border(accent, glow: true),
      ),
    );
    final listenable = controller;
    if (listenable == null) return field(null);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: listenable,
      builder: (final context, final value, _) => field(value),
    );
  }
}

/// A square button beside or below a [HudSearchField], framed and filled
/// like it: zoom, look up, ...
class HudToolButton extends StatelessWidget {
  const HudToolButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(final BuildContext context) => SizedBox.square(
    dimension: HudSearch.height,
    child: Material(
      color: HudSearch.fill,
      shape: HudCutBorder(
        cut: HudSearch.cut - 2,
        side: BorderSide(color: EdnaTheme.panelBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        icon: Icon(icon),
        color: EdnaTheme.orange,
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    ),
  );
}

/// A choice beside a [HudSearchField], framed, filled and as high as it: the
/// log stream of the debug page, ...
class HudDropdown<T> extends StatelessWidget {
  const HudDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.labelOf,
    required this.onChanged,
    this.icon,
  });

  final T value;
  final List<T> items;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;
  final IconData? icon;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    InputBorder border(final Color color, {final bool glow = false}) =>
        HudCutInputBorder(
          cut: HudSearch.cut,
          glow: glow,
          borderSide: BorderSide(color: color),
        );
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      dropdownColor: EdnaTheme.panelBg,
      iconEnabledColor: accent,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: HudSearch.fill,
        hoverColor: accent.withValues(alpha: 0.06),
        constraints: const BoxConstraints.tightFor(height: HudSearch.height),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        prefixIcon: icon == null ? null : Icon(icon, color: EdnaTheme.label),
        border: border(EdnaTheme.panelBorder),
        enabledBorder: border(EdnaTheme.panelBorder),
        focusedBorder: border(accent, glow: true),
      ),
      items: [
        for (final item in items)
          DropdownMenuItem<T>(
            value: item,
            child: Text(labelOf(item), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (final v) {
        if (v != null) onChanged(v);
      },
    );
  }
}
