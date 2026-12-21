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
    this.header,
    this.animateBody = false,
    this.collapsible = false,
    this.contentPadding,
    required this.children,
  });

  final String? title;

  /// Shown at the end of the line of the [title].
  final Widget? trailing;

  /// A full-width header with its own interaction and layout.
  final Widget? header;

  /// Animates size changes of the body when using a custom [header].
  final bool animateBody;

  /// Whether the title can expand and collapse this panel's children.
  final bool collapsible;

  /// Extra space around the body, inside the heading's line.
  final EdgeInsetsGeometry? contentPadding;

  final List<Widget> children;

  /// Space after the panel, including when its body is collapsed.
  static const bottomSpacing = 12.0;
  static const _padding = EdgeInsets.fromLTRB(12, 10, 12, 12);

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: bottomSpacing),
    child: Material(
      color: EdnaTheme.panelBg.withValues(alpha: 0.78),
      shape: EdnaTheme.panelShape(),
      // The glow of the tile behind what is on it, not over it: painted over
      // children with layers of their own, it comes apart into bands.
      borderOnForeground: false,
      clipBehavior: Clip.antiAlias,
      child: header != null
          ? _withHeader(header!)
          : collapsible && title != null
          ? ExpansionTile(
              key: PageStorageKey(key ?? title!),
              title: _heading(title!),
              shape: const Border(),
              collapsedShape: const Border(),
              tilePadding: _padding.copyWith(top: 0, bottom: 0),
              childrenPadding: _padding
                  .copyWith(top: 4)
                  .add(contentPadding ?? EdgeInsets.zero),
              minTileHeight: 32,
              initiallyExpanded: true,
              maintainState: true,
              expandedAlignment: Alignment.topLeft,
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              iconColor: EdnaTheme.orange,
              collapsedIconColor: EdnaTheme.orange,
              children: children,
            )
          : Padding(
              padding: _padding,
              child: Column(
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

  Widget _withHeader(final Widget header) {
    final body = children.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: _padding
                .copyWith(top: 4)
                .add(contentPadding ?? EdgeInsets.zero),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (animateBody)
          AnimatedSize(
            alignment: Alignment.topCenter,
            duration: kThemeAnimationDuration,
            child: body,
          )
        else
          body,
      ],
    );
  }

  Widget _heading(final String title) => EdnaHeading(title, trailing: trailing);
}
