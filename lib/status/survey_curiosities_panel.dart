import 'package:edna/exploration/survey_curiosities.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/body_details.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

/// Groups measurements for the same body or pair. Both bodies open their
/// usual scan details, even when the orbital diagram is collapsed.
class SurveyCuriositiesPanel extends StatelessWidget {
  const SurveyCuriositiesPanel({
    super.key,
    required this.system,
    required this.findings,
    required this.surveyById,
  });

  final String system;
  final List<SurveyCuriosity> findings;
  final Map<int, SurveyBody> surveyById;

  @override
  Widget build(BuildContext context) {
    final groups = <(SystemBody, SystemBody?), List<SurveyCuriosity>>{};
    for (final f in findings) {
      (groups[(f.body, f.other)] ??= []).add(f);
    }
    return EdnaPanel(
      key: const ValueKey('survey-curiosities'),
      title: tr('Astronomical curiosities'),
      collapsible: true,
      trailing: Text(
        formatNumber(findings.length),
        style: TextStyle(color: EdnaTheme.orange),
      ),
      children: [
        LayoutBuilder(
          builder: (context, bounds) {
            const gap = 16.0;
            final width = groups.length > 1 && bounds.maxWidth >= 740
                ? (bounds.maxWidth - gap) / 2
                : bounds.maxWidth;
            return Wrap(
              spacing: gap,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final group in groups.values)
                  SizedBox(
                    width: width,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 96,
                          child: Column(
                            children: [
                              _link(group.first.body),
                              if (group.first.other case final other?)
                                _link(other),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final f in group) _description(context, f),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  String _name(SystemBody body) => body.name.startsWith('$system ')
      ? body.name.substring(system.length + 1)
      : body.name == system && body.kind == BodyKind.star
      ? tr('Arrival star')
      : body.name;

  Widget _link(SystemBody b) => BodyDetails(
    body: b,
    name: b.name,
    survey: surveyById[b.id],
    child: Row(
      children: [
        BodyGlyph(
          kind: b.kind,
          subType: b.subType,
          hasAtmosphere: b.hasSurfaceAtmosphere,
          landable: b.landable == true,
          rings: b.rings,
          size: 30,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _name(b),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              if (b.knownToEdsm && !b.scannedByPlayer)
                Text(
                  tr('EDSM'),
                  style: const TextStyle(
                    fontSize: EdnaTheme.fontTiny,
                    color: EdnaTheme.textMediumEmphasis,
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _description(BuildContext context, SurveyCuriosity f) {
    final n = f.value;
    String distance() => n! < 1
        ? '${formatNumber((n * 1000).round())} m'
        : '${formatDecimal(n, digits: 1)} km';
    final (label, detail) = switch (f.kind) {
      CuriosityKind.contact => (
        tr('Possible surface contact'),
        tr('≈ {distance} overlap at closest approach', {
          'distance': distance(),
        }),
      ),
      CuriosityKind.crossing => (
        tr('Possible close encounter'),
        tr('Paths allow contact. Timing unknown.'),
      ),
      CuriosityKind.extremeSpin => (
        tr('Extreme spin'),
        tr('Equatorial acceleration ≈ {factor}× surface gravity', {
          'factor': formatDecimal(n!),
        }),
      ),
      CuriosityKind.closeApproach => (
        tr('Close approach'),
        tr('≈ {distance} between surfaces', {'distance': distance()}),
      ),
      CuriosityKind.giantSky => (
        tr('Giant in the sky'),
        tr('{body} spans up to ≈ {angle}°', {
          'body': _name(f.other!),
          'angle': formatDecimal(n!, digits: 1),
        }),
      ),
      CuriosityKind.ringGap || CuriosityKind.ringEdge => (
        f.kind == CuriosityKind.ringGap
            ? tr('Moon in a ring gap')
            : tr('Near a ring edge'),
        tr('Radial clearance ≈ {distance}', {'distance': distance()}),
      ),
      CuriosityKind.fastOrbitAndRotation => (
        tr('Fast orbit and rotation'),
        _period(n!),
      ),
      CuriosityKind.fastOrbit => (tr('Fast orbit'), _period(n!)),
      CuriosityKind.fastRotation => (tr('Fast rotation'), _period(n!)),
      CuriosityKind.eccentric => (
        tr('Highly eccentric orbit'),
        'e = ${formatDecimal(n!, digits: 6)}',
      ),
      CuriosityKind.sideways => (
        tr('Extreme axial tilt'),
        '${formatDecimal(n!)}°',
      ),
      CuriosityKind.highGravity => (
        tr('High-gravity landing'),
        '${formatDecimal(n!)} g',
      ),
      CuriosityKind.hotSurface => (
        tr('Extreme surface heat'),
        '${formatNumber(n!.round())} K',
      ),
      CuriosityKind.tiny => (
        tr('Tiny world'),
        tr('Radius {distance}', {'distance': distance()}),
      ),
      CuriosityKind.vastRings => (
        tr('Vast rings'),
        tr('Outer radius {distance}', {'distance': distance()}),
      ),
      CuriosityKind.ringedMoon => (tr('Ringed moon'), null),
      CuriosityKind.ringedEarth => (tr('Ringed Earth-like world'), null),
      CuriosityKind.ringedWater => (tr('Ringed water world'), null),
      CuriosityKind.ringedAmmonia => (tr('Ringed ammonia world'), null),
      CuriosityKind.nestedMoon => (tr('Moon of a moon of a moon'), null),
    };
    final highlight = switch (f.kind) {
      CuriosityKind.contact ||
      CuriosityKind.crossing ||
      CuriosityKind.extremeSpin => EdnaTheme.warn,
      _ => EdnaTheme.orange,
    };
    return Text.rich(
      TextSpan(
        text: label,
        style: TextStyle(color: highlight, fontWeight: FontWeight.bold),
        children: [
          if (detail != null)
            TextSpan(
              text: ' · $detail',
              style: const TextStyle(
                color: EdnaTheme.textHighEmphasis,
                fontWeight: FontWeight.normal,
              ),
            ),
        ],
      ),
      style: Theme.of(context).textTheme.bodyMedium,
    );
  }
}

String _period(double seconds) {
  if (seconds < 60) return '${formatDecimal(seconds)} s';
  final duration = Duration(seconds: seconds.round());
  if (duration.inHours > 0) return formatDuration(duration);
  return tr('{minutes} min {seconds} s', {
    'minutes': duration.inMinutes,
    'seconds': duration.inSeconds % 60,
  });
}
