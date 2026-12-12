import 'dart:math' as math;

import 'package:edna/exploration/bio_signal_details.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/body_value.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

/// A hover card for a body, also openable by tap or keyboard.
class BodyDetails extends StatelessWidget {
  const BodyDetails({
    super.key,
    required this.body,
    required this.name,
    this.survey,
    required this.child,
  });

  final SystemBody body;
  final String name;
  final SurveyBody? survey;
  final Widget child;

  @override
  Widget build(final BuildContext context) {
    return RawTooltip(
      semanticsTooltip: null,
      enableTapToDismiss: false,
      hoverDelay: const Duration(milliseconds: 275),
      dismissDelay: const Duration(milliseconds: 250),
      triggerMode: TooltipTriggerMode.manual,
      positionDelegate: _position,
      tooltipBuilder: (final context, final animation) => FadeTransition(
        opacity: animation,
        child: LayoutBuilder(
          builder: (final context, final constraints) {
            final wide = constraints.maxWidth >= 640;
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth:
                    (wide
                            ? (constraints.maxWidth - 104) / 2
                            : constraints.maxWidth - 16)
                        .clamp(0, 440),
                maxHeight:
                    (wide
                            ? constraints.maxHeight - 16
                            : constraints.maxHeight / 2 - 48)
                        .clamp(0, 550),
              ),
              child: _BodyCard(body: body, name: name, survey: survey),
            );
          },
        ),
      ),
      child: Semantics(
        label: name,
        excludeSemantics: true,
        button: true,
        onTap: () => _open(context),
        child: InkWell(onTap: () => _open(context), child: child),
      ),
    );
  }

  void _open(final BuildContext context) {
    RawTooltip.dismissAllToolTips();
    showDialog<void>(
      context: context,
      builder: (final context) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 660),
          child: _BodyCard(
            body: body,
            name: name,
            survey: survey,
            onClose: () => Navigator.pop(context),
          ),
        ),
      ),
    );
  }

  static Offset _position(final TooltipPositionContext p) {
    const margin = 8.0;
    final left = p.target.dx - p.targetSize.width / 2;
    final right = p.target.dx + p.targetSize.width / 2;
    final top = p.target.dy - p.targetSize.height / 2;
    final bottom = p.target.dy + p.targetSize.height / 2;
    final maxX = math.max(
      margin,
      p.overlaySize.width - p.tooltipSize.width - margin,
    );
    final maxY = math.max(
      margin,
      p.overlaySize.height - p.tooltipSize.height - margin,
    );
    if (right <= maxX || left >= p.tooltipSize.width + margin) {
      return Offset(
        right <= maxX ? right : left - p.tooltipSize.width,
        (p.target.dy - p.tooltipSize.height / 2).clamp(margin, maxY),
      );
    }
    return Offset(
      (p.target.dx - p.tooltipSize.width / 2).clamp(margin, maxX),
      (bottom <= maxY ? bottom : top - p.tooltipSize.height).clamp(
        margin,
        maxY,
      ),
    );
  }
}

class _BodyCard extends StatefulWidget {
  const _BodyCard({
    required this.body,
    required this.name,
    this.survey,
    this.onClose,
  });

  final SystemBody body;
  final String name;
  final SurveyBody? survey;
  final VoidCallback? onClose;

  @override
  State<_BodyCard> createState() => _BodyCardState();
}

class _BodyCardState extends State<_BodyCard> {
  final _scroll = ScrollController(keepScrollOffset: false);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context);
    final b = widget.body;
    final survey = widget.survey;
    final hasGeology =
        survey != null &&
        (survey.geo > 0 || survey.geologicalFeatures.isNotEmpty);
    final scan =
        survey?.scanValue ??
        estimateScanValue(b, firstDiscovered: b.wasDiscovered == false);
    final mapping =
        survey?.mapValue ??
        estimateMappingValue(
          b,
          firstMapped: (survey?.wasMapped ?? b.wasMapped) == false,
        );
    final status = [
      if (b.isMainStar) tr('Arrival star'),
      if (b.wasDiscovered == false) tr('First discovered by you'),
      if (survey?.mapped == true) tr('Mapped'),
      if (survey?.wasMapped == false) tr('First to map'),
    ];
    return Material(
      key: const ValueKey('orbit-body-details'),
      color: EdnaTheme.panelBg,
      shape: EdnaTheme.panelShape(color: EdnaTheme.orange, holo: false),
      elevation: 12,
      clipBehavior: Clip.antiAlias,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: Scrollbar(
          controller: _scroll,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(14, 12, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.name,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: EdnaTheme.orange,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (b.subType case final type?)
                            Text(tr(type), style: theme.textTheme.bodyMedium),
                        ],
                      ),
                    ),
                    if (widget.onClose != null)
                      IconButton(
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).closeButtonTooltip,
                        onPressed: widget.onClose,
                        icon: const Icon(Icons.close),
                      ),
                  ],
                ),
                if (status.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      status.join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: EdnaTheme.ok,
                      ),
                    ),
                  ),
                _Facts(
                  title: tr('Estimated cartographics payout'),
                  facts: [
                    if (scan != null) (tr('Scan value'), _credits(scan)),
                    if (mapping != null && scan != null)
                      (
                        tr('Scan + efficient mapping'),
                        _credits(scan + mapping),
                      ),
                  ],
                ),
                if (survey != null && survey.bio > 0) ...[
                  _SectionTitle(tr('Biological signals')),
                  BioSignalDetails(body: survey, inlineStatus: true),
                ],
                if (survey != null && survey.surfaceSignals.isNotEmpty)
                  _Facts(
                    title: tr('Noteworthy surface signals'),
                    facts: [
                      for (final signal in survey.surfaceSignals)
                        (signal.label, formatNumber(signal.count)),
                    ],
                  ),
                if (hasGeology)
                  _Facts(
                    title: tr('Geological signals'),
                    facts: [
                      if (survey.geo > 0)
                        (tr('Detected signals'), formatNumber(survey.geo)),
                      if (b.volcanism case final value?)
                        (tr('Volcanism'), tr(value)),
                      if (survey.geologicalFeatures.isNotEmpty)
                        (
                          tr('Codex logged'),
                          survey.geologicalFeatures.values.join('\n'),
                        ),
                    ],
                  ),
                _Facts(
                  title: tr('Physical properties'),
                  facts: _physicalFacts(b, showVolcanism: !hasGeology),
                ),
                _Facts(title: tr('Orbit and rotation'), facts: _orbitFacts(b)),
                _Facts(
                  title: tr('Atmospheric composition'),
                  facts: _percentages(b.atmosphereComposition),
                ),
                _Facts(
                  title: tr('Solid composition'),
                  facts: _percentages(b.solidComposition),
                ),
                _Facts(
                  title: tr('Materials'),
                  facts: _percentages(b.materials),
                ),
                if (b.rings.isNotEmpty) ...[
                  _SectionTitle(tr('Rings and belts')),
                  for (final ring in b.rings) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(ring.name, style: theme.textTheme.bodyMedium),
                    ),
                    _Facts(
                      facts: [
                        if (ring.type case final type?) (tr('Type'), tr(type)),
                        if (ring.mapped case final mapped?)
                          (
                            tr('Mapping status'),
                            mapped ? tr('Mapped') : tr('Not mapped'),
                          ),
                        if (ring.massMt case final mass?)
                          (tr('Mass'), '${_number(mass)} Mt'),
                        if (ring.innerRadiusKm case final radius?)
                          (tr('Inner radius'), '${_number(radius)} km'),
                        if (ring.outerRadiusKm case final radius?)
                          (tr('Outer radius'), '${_number(radius)} km'),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(final BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 10, bottom: 3),
    padding: const EdgeInsets.only(top: 6),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: EdnaTheme.panelBorder)),
    ),
    child: Text(
      title,
      style: Theme.of(
        context,
      ).textTheme.labelLarge?.copyWith(color: EdnaTheme.orange),
    ),
  );
}

class _Facts extends StatelessWidget {
  const _Facts({this.title, required this.facts});

  final String? title;
  final List<(String, String)> facts;

  @override
  Widget build(final BuildContext context) {
    if (facts.isEmpty) return const SizedBox.shrink();
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(letterSpacing: 0.3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title case final title?) _SectionTitle(title),
        for (final (label, value) in facts)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 4,
                  child: Text(
                    label,
                    style: style?.copyWith(color: EdnaTheme.textMediumEmphasis),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 5,
                  child: Text(
                    value,
                    style: style?.copyWith(color: EdnaTheme.textHighEmphasis),
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

List<(String, String)> _physicalFacts(
  final SystemBody b, {
  required final bool showVolcanism,
}) => [
  if (b.spectralClass case final value?) (tr('Spectral class'), value),
  if (b.luminosity case final value?) (tr('Luminosity'), value),
  if (b.absoluteMagnitude case final value?)
    (tr('Absolute magnitude'), _number(value)),
  if (b.isScoopable case final value?) (tr('Fuel scoop'), _yesNo(value)),
  if (b.ageMillionYears case final value?)
    (tr('Age'), tr('{value} million years', {'value': _number(value)})),
  if (b.solarMasses case final value?)
    (tr('Mass'), tr('{value} solar masses', {'value': _number(value)})),
  if (b.earthMasses case final value?)
    (tr('Mass'), tr('{value} Earth masses', {'value': _number(value)})),
  if (b.solarRadii case final value?)
    (tr('Radius'), tr('{value} solar radii', {'value': _number(value)})),
  if (b.radiusKm case final value?) (tr('Radius'), '${_number(value)} km'),
  if (b.gravityG case final value?) (tr('Gravity'), '${_number(value)} g'),
  if (b.temperatureK case final value?)
    (tr('Temperature'), '${_number(value)} K'),
  if (b.pressureAtm case final value?)
    (tr('Pressure'), '${_number(value, digits: 6)} atm'),
  if (b.atmosphere case final value?)
    if (value != 'No atmosphere' || b.atmosphereComposition.isEmpty)
      (tr('Atmosphere'), tr(value)),
  if (showVolcanism)
    if (b.volcanism case final value?) (tr('Volcanism'), tr(value)),
  if (b.terraformState case final value?) (tr('Terraforming'), tr(value)),
  if (b.landable case final value?) (tr('Landable'), _yesNo(value)),
  if (b.reserveLevel case final value?)
    (tr('Resource reserves'), _reserveLabel(value)),
];

List<(String, String)> _orbitFacts(final SystemBody b) => [
  if (b.distanceLs case final value?)
    (tr('Distance from arrival'), tr('{ls} ls', {'ls': _number(value)})),
  if (b.semiMajorAxisAu case final value?)
    (tr('Semi-major axis'), '${_number(value, digits: 6)} AU'),
  if (b.eccentricity case final value?)
    (tr('Eccentricity'), _number(value, digits: 6)),
  if (b.orbitalInclination case final value?)
    (tr('Orbital inclination'), '${_number(value)}°'),
  if (b.argumentOfPeriapsis case final value?)
    (tr('Argument of periapsis'), '${_number(value)}°'),
  if (b.ascendingNode case final value?)
    (tr('Longitude of ascending node'), '${_number(value)}°'),
  if (b.meanAnomaly case final value?)
    (tr('Mean anomaly'), '${_number(value)}°'),
  if (b.orbitalPeriodDays case final value?)
    (tr('Orbital period'), _days(value)),
  if (b.rotationPeriodDays case final value?) (tr('Rotation'), _days(value)),
  if (b.axialTilt case final value?) (tr('Axial tilt'), '${_number(value)}°'),
  if (b.tidallyLocked case final value?) (tr('Tidally locked'), _yesNo(value)),
];

String _credits(final int value) =>
    tr('≈ {credits}', {'credits': formatCredits(value)});
String _yesNo(final bool value) => value ? tr('Yes') : tr('No');
String _days(final double value) =>
    tr('{value} days', {'value': _number(value, digits: 6)});

String _number(final double value, {final int digits = 4}) =>
    value != 0 && value.abs() < math.pow(10, -digits)
    ? value.toStringAsExponential(2)
    : formatDecimal(value, digits: digits);

List<(String, String)> _percentages(final Map<String, double> values) => [
  for (final entry
      in (values.entries.toList()
        ..sort((final a, final b) => b.value.compareTo(a.value))))
    (_constituentLabel(entry.key), '${_number(entry.value)}%'),
];

String _constituentLabel(final String name) => switch (name.toLowerCase()) {
  'ice' => tr('Ice'),
  'metal' => tr('Metal'),
  'rock' => tr('Rock'),
  _ => tr(_capitalize(name)),
};

String _reserveLabel(final String value) => switch (value) {
  'Pristine' => tr('Pristine'),
  'Major' => tr('Major'),
  'Common' => tr('Common'),
  'Low' => tr('Low'),
  'Depleted' => tr('Depleted'),
  _ => value,
};

String _capitalize(final String value) =>
    value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);
