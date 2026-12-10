import 'dart:async' show unawaited;

import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart' show HudCutBorder;
import 'package:material_ui/material_ui.dart';

/// The issue tracker of E.D.N.A. on GitHub.
const ednaIssuesUrl = 'https://github.com/headcr4sh/edna/issues';

/// Where to report a bug, ask for a feature or for a change of the links,
/// books and podcasts: the issue tracker.
class EdnaFeedback extends StatelessWidget {
  const EdnaFeedback({super.key});

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    return Container(
      key: const ValueKey('edna-feedback'),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: ShapeDecoration(
        color: accent.withValues(alpha: 0.05),
        shape: HudCutBorder(
          cut: 10,
          side: BorderSide(color: accent.withValues(alpha: 0.4)),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.feedback_outlined, size: 20, color: accent),
              const SizedBox(width: 8),
              Text(
                tr('Bugs, wishes and requests').toUpperCase(),
                style: TextStyle(
                  fontFamily: EdnaTheme.fontFamily,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            tr(
              'Found a bug, missing a feature, or want something changed - '
              'your podcast added to the links or taken off them, your book '
              'linked to another bookstore, a description corrected? Open an '
              'issue on GitHub, where you can follow what becomes of it. A '
              'GitHub account is needed.',
            ),
            style: const TextStyle(height: 1.5),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              key: const ValueKey('edna-feedback-issues'),
              onPressed: () => unawaited(openLink(Uri.parse(ednaIssuesUrl))),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: Text(tr('Open the issue tracker')),
            ),
          ),
        ],
      ),
    );
  }
}
