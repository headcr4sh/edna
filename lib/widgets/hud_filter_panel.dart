import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:edna/widgets/hud_row.dart';
import 'package:edna/widgets/hud_search.dart';
import 'package:edna/widgets/hud_toggle.dart';
import 'package:material_ui/material_ui.dart';

/// The filters of a page, dropped from the filter button at the end of its
/// search bar, see [HudFilterOverlay]: a framed panel with a title, a close
/// button and [children] - [HudFilterSection]s and [HudFilterToggle]s - as
/// the galaxy map lists its layers.
class HudFilterPanel extends StatelessWidget {
  const HudFilterPanel({
    super.key,
    required this.children,
    required this.onClose,
  });

  final List<Widget> children;
  final VoidCallback onClose;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface.withValues(alpha: 0.96),
      shape: HudBorder(side: EdnaTheme.frameSide()),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Icon(Icons.filter_list, size: 20),
              ),
              Expanded(child: EdnaHeading(tr('Filters'))),
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: tr('Close'),
                onPressed: onClose,
              ),
            ],
          ),
          EdnaTheme.rowGap,
          Flexible(
            child: SingleChildScrollView(
              primary: false,
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The heading of a group of filters in a [HudFilterPanel].
class HudFilterSection extends StatelessWidget {
  const HudFilterSection(this.title, {super.key});

  final String title;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 12, 12, 3),
    child: Text(
      title,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: EdnaTheme.orange,
        letterSpacing: 0.8,
      ),
    ),
  );
}

/// A filter of a [HudFilterPanel]: a row with a [HudToggle], which a tap
/// anywhere on it flips, and an optional [hint] below its [label].
class HudFilterToggle extends StatelessWidget {
  const HudFilterToggle({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
    this.leading,
  });

  final String label;
  final String? hint;

  /// Before [label], e.g. the colour of a category.
  final Widget? leading;
  final bool value;

  /// Null disables the filter.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(final BuildContext context) {
    final onChanged = this.onChanged;
    return HudRow(
      onTap: onChanged == null ? null : () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
        child: Builder(
          builder: (final context) {
            final text = Theme.of(context).textTheme;
            final lit = HudRow.isLit(context);
            final colour = lit
                ? HudRow.onLit
                : onChanged == null
                ? EdnaTheme.textDisabled
                : null;
            return Row(
              children: [
                if (leading case final leading?)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: leading,
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: text.bodyMedium?.copyWith(color: colour),
                      ),
                      if (hint case final hint?)
                        Text(
                          hint,
                          style: text.bodySmall?.copyWith(
                            color: lit ? HudRow.onLit : null,
                          ),
                        ),
                    ],
                  ),
                ),
                HudToggle(value: value, shrinkWrap: true, onChanged: onChanged),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// [child], the content of a page below its search bar, with the
/// [HudFilterPanel] of [filters] over it while [open]: at the right, below
/// the filter button. A tap beside the panel closes it.
class HudFilterOverlay extends StatelessWidget {
  const HudFilterOverlay({
    super.key,
    required this.open,
    required this.filters,
    required this.onClose,
    required this.child,
  });

  final bool open;
  final List<Widget> filters;
  final VoidCallback onClose;
  final Widget child;

  static const double _width = 320;

  @override
  Widget build(final BuildContext context) => LayoutBuilder(
    builder: (final context, final constraints) {
      final side = HudSearch.padding.right;
      return Stack(
        children: [
          Positioned.fill(child: child),
          if (open) ...[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onClose,
              ),
            ),
            Positioned(
              top: HudSearch.resultsGap,
              right: side,
              bottom: side,
              width: (constraints.maxWidth - 2 * side).clamp(0, _width),
              child: Align(
                alignment: Alignment.topRight,
                child: HudFilterPanel(onClose: onClose, children: filters),
              ),
            ),
          ],
        ],
      );
    },
  );
}
