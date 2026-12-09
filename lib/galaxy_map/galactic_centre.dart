import 'dart:math' as math;

import 'package:edna/galaxy_map/galaxy_model.dart' show galaxyLandmarks;
import 'package:edna/l10n/numbers.dart' show formatLightYears;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Sagittarius A*, the black hole at the centre of the galaxy.
final galacticCentre = galaxyLandmarks.firstWhere(
  (final s) => s.name == 'Sagittarius A*',
);

/// Sol, in the middle of the Bubble, where most of humanity lives.
final sol = galaxyLandmarks.firstWhere((final s) => s.name == 'Sol');

/// Colonia, the second home of humanity, 22,000 ly out.
final colonia = galaxyLandmarks.firstWhere((final s) => s.name == 'Colonia');

/// How far the point ([x], [y], [z]) is from Sagittarius A*, in ly.
double distanceToCentre(final double x, final double y, final double z) {
  final c = galacticCentre;
  final dx = x - c.x, dy = y - c.y, dz = z - c.z;
  return math.sqrt(dx * dx + dy * dy + dz * dz);
}

/// Whether a jump leads away from the centre of the galaxy - out to its rim,
/// where systems thin out and fuel gets scarce - or back in towards it.
enum CentreHeading {
  outward,
  inward,

  /// Neither, to speak of: along the rim, more or less.
  along;

  /// The heading of a change of [delta] ly of the distance to the centre on
  /// a jump of [jump] ly: a change below a tenth of the jump (and below a
  /// light year) counts as [along].
  static CentreHeading of(final double delta, {final double? jump}) {
    final threshold = math.max(1.0, 0.1 * (jump ?? 0));
    if (delta >= threshold) return outward;
    if (delta <= -threshold) return inward;
    return along;
  }
}

/// How much a jump from ([fx], [fy], [fz]) to ([tx], [ty], [tz]) changes the
/// distance to Sagittarius A*: positive outward, negative inward, in ly.
double centreDelta(
  final double fx,
  final double fy,
  final double fz,
  final double tx,
  final double ty,
  final double tz,
) => distanceToCentre(tx, ty, tz) - distanceToCentre(fx, fy, fz);

/// The colour of a [CentreHeading]: the HUD colour out into the unknown,
/// the colour of all being well back towards the populated centre.
Color centreHeadingColor(final CentreHeading heading) => switch (heading) {
  CentreHeading.outward => EdnaTheme.orange,
  CentreHeading.inward => EdnaTheme.ok,
  CentreHeading.along => EdnaTheme.label,
};

/// A small sign of how a jump of [jump] ly changes the distance to the
/// centre by [delta] ly: ▲ +38 ly outward, ▼ 12 ly inward. With [place],
/// the distance to that place instead, e.g. the Bubble.
class CentreDeltaChip extends StatelessWidget {
  const CentreDeltaChip({
    super.key,
    required this.delta,
    this.jump,
    this.place,
  });

  final double delta;
  final double? jump;

  /// What the distance is to, if not the galactic centre.
  final String? place;

  @override
  Widget build(final BuildContext context) {
    final heading = CentreHeading.of(delta, jump: jump);
    final color = centreHeadingColor(heading);
    final amount = formatLightYears(delta.abs());
    final signed = '${delta >= 0 ? '+' : '−'}$amount';
    final at = place;
    final (symbol, tooltip) = switch (heading) {
      CentreHeading.outward => (
        '▲',
        at == null
            ? tr('{distance} farther from the galactic centre', {
                'distance': amount,
              })
            : tr('{distance} farther from {place}', {
                'distance': amount,
                'place': at,
              }),
      ),
      CentreHeading.inward => (
        '▼',
        at == null
            ? tr('{distance} closer to the galactic centre', {
                'distance': amount,
              })
            : tr('{distance} closer to {place}', {
                'distance': amount,
                'place': at,
              }),
      ),
      CentreHeading.along => (
        '◆',
        at == null
            ? tr('About as far from the galactic centre ({distance})', {
                'distance': signed,
              })
            : tr('About as far from {place} ({distance})', {
                'distance': signed,
                'place': at,
              }),
      ),
    };
    return Tooltip(
      message: tooltip,
      child: Text(
        '$symbol $amount',
        style: TextStyle(
          fontFamily: EdnaTheme.fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
