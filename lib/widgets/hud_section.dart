import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart' show HudFx;
import 'package:material_ui/material_ui.dart';

/// The heading of a section of a long page: an icon and a lit title over a
/// rule, and what the section is about below it.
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
    final accent = EdnaTheme.orange;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Row(
              children: [
                Icon(icon, color: accent, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title.toUpperCase(),
                    style: TextStyle(
                      fontFamily: EdnaTheme.fontFamily,
                      fontSize: 15,
                      letterSpacing: 2,
                      fontWeight: FontWeight.w700,
                      color: accent,
                      shadows: HudFx.textBloom(accent),
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          const SizedBox(height: 6),
          Container(height: 1, color: accent.withValues(alpha: 0.4)),
          if (intro != null) ...[
            const SizedBox(height: 6),
            Text(
              intro!,
              style: const TextStyle(
                fontSize: 13,
                color: EdnaTheme.textMediumEmphasis,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
