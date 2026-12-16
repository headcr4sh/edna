import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:material_ui/material_ui.dart';

/// The heading of a section of a long page, see [EdnaHeading], and what the
/// section is about below it.
class HudSectionHeading extends StatelessWidget {
  const HudSectionHeading({
    super.key,
    required this.icon,
    required this.title,
    this.intro,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? intro;

  /// Shown at the end of the line of the [title], e.g. a count.
  final Widget? trailing;

  @override
  Widget build(final BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          EdnaHeading(
            title,
            level: HeadingLevel.section,
            icon: icon,
            trailing: trailing,
          ),
          if (intro != null) ...[
            const SizedBox(height: 6),
            Text(
              intro!,
              style: const TextStyle(
                fontSize: EdnaTheme.fontBody,
                color: EdnaTheme.textMediumEmphasis,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
