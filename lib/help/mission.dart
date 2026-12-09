import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart' show HudFx;
import 'package:edna/theme/hud_shapes.dart' show HudCutBorder;
import 'package:material_ui/material_ui.dart';

/// What E.D.N.A. wants to be: a part of the Elite Dangerous ecosystem, built
/// on the work of the tools and communities before it.
class EdnaMission extends StatelessWidget {
  const EdnaMission({super.key, this.onShowLinks});

  /// Opens the links to the ecosystem, if there is a place to show them.
  final VoidCallback? onShowLinks;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    const body = TextStyle(
      fontSize: 14,
      height: 1.5,
      color: EdnaTheme.textHighEmphasis,
    );
    return Container(
      key: const ValueKey('edna-mission'),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: ShapeDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.16),
            accent.withValues(alpha: 0.04),
          ],
        ),
        shape: HudCutBorder(
          cut: 14,
          side: BorderSide(color: accent.withValues(alpha: 0.7), width: 1.5),
        ),
        shadows: HudFx.bloom(accent, strength: 0.5),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Standing on the shoulders of giants').toUpperCase(),
            style: TextStyle(
              fontFamily: EdnaTheme.fontFamily,
              fontSize: 18,
              letterSpacing: 2,
              fontWeight: FontWeight.w700,
              color: accent,
              shadows: HudFx.textBloom(accent),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            tr(
              'E.D.N.A. aims to blend into the Elite Dangerous ecosystem, not '
              'to replace any part of it. It shares what it learns through '
              'EDDN, EDSM and Inara, asks Spansh and others for what it does '
              'not know, and points commanders in trouble to the Fuel Rats '
              'and the Hull Seals.',
            ),
            style: body,
          ),
          const SizedBox(height: 8),
          Text(
            tr(
              'We are inspired by great tools such as EDDI, '
              'EDMarketConnector, EDDiscovery and Elite Observatory, and by '
              'the community developers of EDCD, whose work made all of this '
              'possible. Thank you, commanders. o7',
            ),
            style: body,
          ),
          if (onShowLinks != null) ...[
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: OutlinedButton.icon(
                key: const ValueKey('edna-mission-links'),
                onPressed: onShowLinks,
                icon: const Icon(Icons.link),
                label: Text(tr('Explore the ecosystem')),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
