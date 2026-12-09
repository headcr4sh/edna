import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart';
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
    required this.children,
  });

  final String? title;

  /// Shown at the end of the line of the [title].
  final Widget? trailing;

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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              Row(
                children: [
                  Container(
                    width: 3,
                    height: 14,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: EdnaTheme.orange,
                      boxShadow: HudFx.bloom(EdnaTheme.orange, strength: 0.7),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      title!,
                      style: TextStyle(
                        color: EdnaTheme.orange,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                        shadows: HudFx.textBloom(
                          EdnaTheme.orange,
                          strength: 0.6,
                        ),
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 8),
            ],
            ...children,
          ],
        ),
      ),
    ),
  );
}
