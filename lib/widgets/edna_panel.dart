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
      color: EdnaTheme.panelBg,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: EdnaTheme.panelBorder),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title!,
                      style: TextStyle(
                        color: EdnaTheme.orange,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 6),
            ],
            ...children,
          ],
        ),
      ),
    ),
  );
}
