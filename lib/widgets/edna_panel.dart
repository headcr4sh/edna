import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

/// A framed block of a page, with an optional orange [title].
///
/// A [Material], not a coloured box: list tiles in it show their ink - in a
/// coloured box they assert.
class EdnaPanel extends StatelessWidget {
  const EdnaPanel({
    super.key,
    this.title,
    this.trailing,
    this.collapsible = false,
    required this.children,
  });

  final String? title;

  /// Shown at the end of the line of the [title].
  final Widget? trailing;

  /// Whether the title can expand and collapse this panel's children.
  final bool collapsible;

  final List<Widget> children;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: EdnaTheme.panelBg.withValues(alpha: 0.78),
      shape: EdnaTheme.panelShape(),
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
                childrenPadding: const EdgeInsets.only(top: 4),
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
                  ...children,
                ],
              ),
      ),
    ),
  );

  // A heading for screen readers, which can jump from one to the next. As
  // the game heads its tiles: in capitals, over a thin rule.
  Widget _heading(final String title) => Semantics(
    header: true,
    child: Container(
      padding: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: EdnaTheme.orange.withValues(alpha: 0.7),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: TextStyle(
                fontFamily: EdnaTheme.fontFamily,
                color: EdnaTheme.orange,
                letterSpacing: 0.8,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    ),
  );
}
