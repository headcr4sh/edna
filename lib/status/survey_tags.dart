import 'package:edna/exploration/bio_catalogue.dart';
import 'package:edna/exploration/survey_curiosities.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:material_ui/material_ui.dart';

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.colour, {this.icon});

  final String text;
  final Color colour;
  final IconData? icon;

  @override
  Widget build(final BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    decoration: BoxDecoration(
      border: EdnaTheme.frame(color: colour),
      borderRadius: BorderRadius.circular(3),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 12, color: colour),
          const SizedBox(width: 3),
        ],
        Text(
          text,
          softWrap: false,
          style: TextStyle(fontSize: EdnaTheme.fontSmall, color: colour),
        ),
      ],
    ),
  );
}

Widget bioTag(SurveyBody body) {
  final candidates = body.possibleSpecies;
  final predictedGenera = {for (final c in candidates) c.genus};
  final confirmed = <String>[];
  final unknown = <String>[];
  for (final signal in body.genuses) {
    if (signal.speciesName case final name?) {
      confirmed.add(name);
    } else if (!predictedGenera.contains(bioSymbol(signal.id))) {
      unknown.add('${signal.name} · ${tr('Unknown species')}');
    }
  }
  return _signalTag(
    _Tag(
      tr('{count} bio', {'count': body.bio}),
      EdnaTheme.ok,
      icon: Icons.biotech,
    ),
    title: tr('Biological signals'),
    confirmedLabel: tr('Detected signals'),
    confirmed: confirmed,
    unknown: unknown,
    predicted: [for (final candidate in candidates) candidate.name],
  );
}

List<Widget> surveyTags(SurveyBody b, SystemBody? details) => [
  for (final signal in b.surfaceSignals)
    _Tag(
      '${signal.label} · ${formatNumber(signal.count)}',
      EdnaTheme.warn,
      icon: Icons.radar,
    ),
  for (final finding in b.curiosities) _curiosityTag(finding),
  if (b.terraformable) _Tag(tr('Terraformable'), EdnaTheme.ok),
  if (b.landable == true) _Tag(tr('Landable'), EdnaTheme.orange),
  if (b.bio > 0) bioTag(b),
  if (b.hasGeology) _geoTag(b, details),
  if (!b.star && b.wasMapped == false)
    _Tag(tr('First to map'), EdnaTheme.orange, icon: Icons.flag),
];

Widget _geoTag(SurveyBody body, SystemBody? details) {
  final tag = _Tag(
    body.geo > 0
        ? tr('{count} geo', {'count': body.geo})
        : tr('Geological signals'),
    EdnaTheme.warn,
    icon: Icons.landscape,
  );
  return _signalTag(
    tag,
    title: tr('Geological signals'),
    confirmedLabel: tr('Codex logged'),
    confirmed: [for (final name in body.geologicalFeatures.values) tr(name)],
    predicted: [
      for (final feature in body.possibleGeology(details))
        tr(feature.entry.name),
    ],
  );
}

Widget _signalTag(
  _Tag tag, {
  required String title,
  required String confirmedLabel,
  required List<String> confirmed,
  List<String> unknown = const [],
  required List<String> predicted,
}) {
  if (confirmed.isEmpty && unknown.isEmpty && predicted.isEmpty) return tag;
  final groups = [
    if (confirmed.isNotEmpty || unknown.isNotEmpty)
      (
        label: confirmedLabel,
        rows: [
          for (final name in confirmed)
            (name, Icon(Icons.check, color: EdnaTheme.ok, size: 14)),
          for (final name in unknown)
            (name, Icon(Icons.question_mark, color: EdnaTheme.warn, size: 14)),
        ],
      ),
    if (predicted.isNotEmpty)
      (
        label: tr('Predicted from body data'),
        rows: [
          for (final name in predicted)
            (name, Icon(Icons.square, color: EdnaTheme.orange, size: 5)),
        ],
      ),
  ];
  return RawTooltip(
    semanticsTooltip: [
      title,
      for (final group in groups) ...[
        group.label,
        for (final (name, _) in group.rows) name,
      ],
    ].join('\n'),
    ignorePointer: true,
    positionDelegate: (p) => positionDependentBox(
      size: p.overlaySize,
      childSize: p.tooltipSize,
      target: p.target,
      verticalOffset: p.targetSize.height / 2,
      margin: 0,
      preferBelow: false,
    ),
    tooltipBuilder: (context, animation) {
      final panel = Material(
        color: EdnaTheme.panelBg,
        shape: EdnaTheme.panelShape(color: EdnaTheme.orange, holo: false),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EdnaHeading(title, icon: tag.icon),
              for (final group in groups) ...[
                SizedBox(height: group == groups.first ? 2 : 8),
                Text(
                  group.label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: EdnaTheme.textMediumEmphasis,
                  ),
                ),
                EdnaTheme.rowGap,
                for (final (name, icon) in group.rows)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      SizedBox(width: 14, child: icon),
                      Flexible(child: Text(name)),
                    ],
                  ),
              ],
            ],
          ),
        ),
      );
      // Before mapping, the list of habitat matches can exceed the viewport.
      return FadeTransition(
        opacity: animation,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: FittedBox(fit: BoxFit.scaleDown, child: panel),
        ),
      );
    },
    child: tag,
  );
}

extension CuriosityText on CuriosityKind {
  String get label => switch (this) {
    CuriosityKind.contact => tr('Possible surface contact'),
    CuriosityKind.crossing => tr('Possible close encounter'),
    CuriosityKind.extremeSpin => tr('Extreme spin'),
    CuriosityKind.closeApproach => tr('Close approach'),
    CuriosityKind.giantSky => tr('Giant in the sky'),
    CuriosityKind.ringGap => tr('Moon in a ring gap'),
    CuriosityKind.ringEdge => tr('Near a ring edge'),
    CuriosityKind.fastOrbitAndRotation => tr('Fast orbit and rotation'),
    CuriosityKind.fastOrbit => tr('Fast orbit'),
    CuriosityKind.fastRotation => tr('Fast rotation'),
    CuriosityKind.eccentric ||
    CuriosityKind.eccentricLandable => tr('Highly eccentric orbit'),
    CuriosityKind.sideways => tr('Extreme axial tilt'),
    CuriosityKind.highGravity => tr('High-gravity landing'),
    CuriosityKind.hotSurface => tr('Extreme surface heat'),
    CuriosityKind.tiny => tr('Tiny world'),
    CuriosityKind.vastRings => tr('Vast rings'),
    CuriosityKind.ringedMoon => tr('Ringed moon'),
    CuriosityKind.ringedEarth => tr('Ringed Earth-like world'),
    CuriosityKind.ringedWater => tr('Ringed water world'),
    CuriosityKind.ringedAmmonia => tr('Ringed ammonia world'),
    CuriosityKind.nestedMoon => tr('Nested moon'),
  };
}

Widget _curiosityTag(SurveyCuriosity f) {
  final n = f.value;
  String distance() => n! < 1
      ? '${formatNumber((n * 1000).round())} m'
      : '${formatDecimal(n, digits: 1)} km';
  final detail = switch (f.kind) {
    CuriosityKind.contact => tr('≈ {distance} overlap at closest approach', {
      'distance': distance(),
    }),
    CuriosityKind.crossing => tr('Paths allow contact. Timing unknown.'),
    CuriosityKind.extremeSpin => tr(
      'Equatorial acceleration ≈ {factor}× surface gravity',
      {'factor': formatDecimal(n!)},
    ),
    CuriosityKind.closeApproach => tr('≈ {distance} between surfaces', {
      'distance': distance(),
    }),
    CuriosityKind.giantSky => tr('{body} spans up to ≈ {angle}°', {
      'body': f.other!.name,
      'angle': formatDecimal(n!, digits: 1),
    }),
    CuriosityKind.ringGap || CuriosityKind.ringEdge => tr(
      'Radial clearance ≈ {distance}',
      {'distance': distance()},
    ),
    CuriosityKind.fastOrbitAndRotation ||
    CuriosityKind.fastOrbit ||
    CuriosityKind.fastRotation => _period(n!),
    CuriosityKind.eccentric ||
    CuriosityKind.eccentricLandable => 'e = ${formatDecimal(n!, digits: 6)}',
    CuriosityKind.sideways => '${formatDecimal(n!)}°',
    CuriosityKind.highGravity => '${formatDecimal(n!)} g',
    CuriosityKind.hotSurface => '${formatNumber(n!.round())} K',
    CuriosityKind.tiny => tr('Radius {distance}', {'distance': distance()}),
    CuriosityKind.vastRings => tr('Outer radius {distance}', {
      'distance': distance(),
    }),
    CuriosityKind.nestedMoon => '${tr('Planetary ancestors')} · ${n!.round()}',
    _ => null,
  };
  final highlight = switch (f.kind) {
    CuriosityKind.contact ||
    CuriosityKind.crossing ||
    CuriosityKind.extremeSpin => EdnaTheme.warn,
    _ => EdnaTheme.info,
  };

  final tag = _Tag(f.kind.label, highlight);
  if (detail == null) return tag;
  final other = f.other;
  return Tooltip(
    preferBelow: false,
    message: other != null && f.kind != CuriosityKind.giantSky
        ? '${other.name} · $detail'
        : detail,
    child: tag,
  );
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
