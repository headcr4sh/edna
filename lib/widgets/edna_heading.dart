import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

/// How far up a heading is: a section of a page, a panel, a part of one.
enum HeadingLevel { section, panel, sub }

/// The heading of every section, panel and part of a panel: in capitals,
/// in the colour of the HUD, without a rule - see [EdnaTheme.sectionHeading]
/// and its siblings. A heading for screen readers, which can jump from one
/// to the next.
class EdnaHeading extends StatelessWidget {
  const EdnaHeading(
    this.title, {
    super.key,
    this.level = HeadingLevel.panel,
    this.icon,
    this.trailing,
  });

  final String title;
  final HeadingLevel level;
  final IconData? icon;

  /// Shown at the end of the line, e.g. a count or a button.
  final Widget? trailing;

  /// The style of headings of [level].
  static TextStyle styleOf(final HeadingLevel level) => switch (level) {
    HeadingLevel.section => EdnaTheme.sectionHeading,
    HeadingLevel.panel => EdnaTheme.panelHeading,
    HeadingLevel.sub => EdnaTheme.subHeading,
  };

  @override
  Widget build(final BuildContext context) {
    final style = styleOf(level);
    return Semantics(
      header: true,
      // Only with [trailing] does it take the whole width: it fits where
      // the width is unbounded too, in a row or a wrap.
      child: Row(
        mainAxisSize: trailing == null ? MainAxisSize.min : MainAxisSize.max,
        children: [
          if (icon case final icon?) ...[
            Icon(icon, color: style.color, size: style.fontSize! + 4),
            const SizedBox(width: 8),
          ],
          if (trailing == null)
            Flexible(child: Text(title.toUpperCase(), style: style))
          else
            Expanded(child: Text(title.toUpperCase(), style: style)),
          ?trailing,
        ],
      ),
    );
  }
}
