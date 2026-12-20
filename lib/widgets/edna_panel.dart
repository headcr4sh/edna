import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:material_ui/material_ui.dart';

/// A block of a page - a square, lit tile - with an optional [title], see
/// [EdnaHeading].
///
/// A [Material], not a coloured box: list tiles in it show their ink - in a
/// coloured box they assert.
class EdnaPanel extends StatelessWidget {
  const EdnaPanel({
    super.key,
    this.title,
    this.trailing,
    this.collapsible = false,
    this.contentPadding,
    required this.children,
  });

  final String? title;

  /// Shown at the end of the line of the [title].
  final Widget? trailing;

  /// Whether the title can expand and collapse this panel's children.
  final bool collapsible;

  /// Extra space around the body, inside the heading's line.
  final EdgeInsetsGeometry? contentPadding;

  final List<Widget> children;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: EdnaTheme.panelBg.withValues(alpha: 0.78),
      shape: EdnaTheme.panelShape(),
      // The glow of the tile behind what is on it, not over it: painted over
      // children with layers of their own, it comes apart into bands.
      borderOnForeground: false,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: collapsible && title != null
            ? ExpansionTile(
                key: PageStorageKey(key ?? title!),
                title: _heading(title!),
                shape: const Border(),
                collapsedShape: const Border(),
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(
                  top: 4,
                ).add(contentPadding ?? EdgeInsets.zero),
                minTileHeight: 32,
                initiallyExpanded: true,
                maintainState: true,
                expandedAlignment: Alignment.topLeft,
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                iconColor: EdnaTheme.orange,
                collapsedIconColor: EdnaTheme.orange,
                children: children,
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title case final title?) ...[
                    _heading(title),
                    const SizedBox(height: 8),
                  ],
                  if (contentPadding case final padding?)
                    Padding(
                      padding: padding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: children,
                      ),
                    )
                  else
                    ...children,
                ],
              ),
      ),
    ),
  );

  Widget _heading(final String title) => EdnaHeading(title, trailing: trailing);
}
