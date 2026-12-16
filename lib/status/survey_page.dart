import 'dart:math' as math;

import 'package:edna/edastro/edastro.dart'
    show EdastroSystem, fetchEdastroSystem;
import 'package:edna/exploration/bio_signal_details.dart';
import 'package:edna/exploration/honk_model.dart' show HonkPrediction;
import 'package:edna/exploration/survey_curiosities.dart';
import 'package:edna/exploration/survey_system_signal.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/exploration/survey_value.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/status/edastro_panel.dart';
import 'package:edna/status/edsm_body_status.dart';
import 'package:edna/status/frameshift_view.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/survey_curiosities_panel.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_orbits.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/animated_order_column.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

/// The exploration helper: what to do next in the current system - honk,
/// find the bodies, map the valuable ones, sample the organisms - and how
/// far each step got. See `SurveyTracker`.
class SurveyPage extends StatelessWidget {
  const SurveyPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    final journal = PlayerJournal();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: Listenable.merge([session, journal]),
        builder: (final context, _) {
          if (session.hyperspaceJump case final leg?
              when session.isGameRunning && !session.isLoading) {
            final ship = session.ship;
            return FrameshiftView(
              key: ValueKey((leg.startedAt, leg.destination)),
              leg: leg,
              exploration: session.jumpExploration,
              status: journal.status,
              ship: ship,
              fuelCapacity: ship?.fuelMain ?? session.cmdr?.ship?.fuelCapacity,
              hasFuelScoop:
                  ship?.modules.any(
                    (module) =>
                        module.item.toLowerCase().contains('int_fuelscoop_') &&
                        module.on != false &&
                        (module.health ?? 1) > 0,
                  ) ??
                  false,
            );
          }
          final here = session.currentGalaxySystem;
          final survey = session.survey;
          return SurveyView(
            survey: survey,
            systemMap: session.systemMap,
            bodyPrediction: session.bodyPrediction,
            edastro: session.edastroEnabled ? fetchEdastroSystem : null,
            position: here != null && here.address == survey.address
                ? (x: here.x, y: here.y, z: here.z)
                : null,
          );
        },
      ),
    );
  }
}

class SurveyView extends StatelessWidget {
  const SurveyView({
    super.key,
    required this.survey,
    this.systemMap,
    this.bodyPrediction,
    this.edastro,
    this.position,
  });

  final SystemSurvey survey;
  final SystemMap? systemMap;
  final HonkPrediction? bodyPrediction;

  /// Asks EDAstro about a system; `null` while it is not to be asked, see
  /// `EdnaAppSettings.edastroFetchData`.
  final Future<EdastroSystem> Function(
    int systemAddress, {
    ({double x, double y, double z})? position,
  })?
  edastro;

  /// Where the system of [survey] is, if known.
  final ({double x, double y, double z})? position;

  @override
  Widget build(final BuildContext context) {
    if (survey.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            tr('Jump to a system: its survey starts here.'),
            key: const ValueKey('survey-empty'),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final map = _currentSystemMap;
    final s = map == null ? survey : survey.withEdsmTargets(map);
    final orbitalBodies =
        map?.bodies.where(
          (final body) =>
              body.kind == BodyKind.barycentre || body.countsForDiscovery,
        ) ??
        const <SystemBody>[];
    final orbitalById = {for (final body in orbitalBodies) body.id: body};
    final orbitalByName = {for (final body in orbitalBodies) body.name: body};
    SystemBody? detailsFor(SurveyBody b) =>
        orbitalById[b.id] ?? orbitalByName[b.name];
    final bodies = [
      ...orbitalBodies,
      for (final body in s.bodies)
        if (body.scanned && detailsFor(body) == null)
          SystemBody(
            id: body.id,
            name: body.name,
            kind: body.star ? BodyKind.star : BodyKind.planet,
            subType: body.subType,
            scannedByPlayer: true,
          ),
    ];
    final surveyById = {for (final body in s.bodies) body.id: body};
    final surveyByName = {for (final body in s.bodies) body.name: body};
    var found = 0, listed = 0, known = 0;
    for (final body in bodies) {
      if (!body.countsForDiscovery) continue;
      known++;
      if (body.knownToEdsm) listed++;
      if (hasBodyScan(body, surveyById[body.id] ?? surveyByName[body.name])) {
        found++;
      }
    }
    // The EDSM count is useful before the honk, but only the game can
    // confirm completion of the commander's FSS scan.
    final mapComplete = map?.allBodiesFound == true;
    final total = s.bodyCount ?? (mapComplete ? map?.bodyCount : null);
    final fssDone =
        s.allFound || mapComplete || (total != null && found >= total);
    final step = s.stepWithDiscovery(fssDone: fssDone);
    // The FSS can be complete after a revisit without any body scan data.
    final done = step == SurveyStep.done && (total == null || found >= total);
    final reported = s.bodyCount ?? map?.bodyCount;
    final edsmStatus = edsmBodyStatus(
      map?.edsm ?? EdsmStatus.unknown,
      listed,
      known,
      reported,
    );
    final curiosities = map == null
        ? const <SurveyCuriosity>[]
        : surveyCuriosities(map);
    final mapTargets = s.mapTargets;
    final payout = SurveyPayout.estimate(s, map);
    final bioTargets = _rankBioTargets(s, payout);
    final systemKey = ValueKey(s.address ?? s.system);
    final progress = step == SurveyStep.honk
        ? _HonkPrompt(
            payout: payout.potential.high > 0 ? payout : null,
            edsmStatus: edsmStatus,
          )
        : _ScanProgress(
            scanned: fssDone ? total ?? found : found,
            total: total,
            otherSignals: s.nonBodyCount,
            complete: fssDone,
            payout: payout,
            edsmStatus: edsmStatus,
          );
    final panels = [
      if (mapTargets.isNotEmpty)
        EdnaPanel(
          key: const ValueKey('survey-map'),
          title: tr('Worth mapping'),
          trailing: Text(
            '${mapTargets.where((b) => b.mapped).length} / '
            '${mapTargets.length}',
            style: TextStyle(color: EdnaTheme.orange),
          ),
          children: [
            AnimatedOrderColumn(
              key: systemKey,
              children: [
                for (final b in mapTargets)
                  _MapTarget(
                    key: ValueKey(b.id),
                    body: b,
                    system: s,
                    systemBody: detailsFor(b),
                  ),
              ],
            ),
          ],
        ),
      if (bioTargets.isNotEmpty)
        EdnaPanel(
          key: const ValueKey('survey-bio'),
          title: tr('Biological signals'),
          trailing: Text(
            '${bioTargets.where((b) => b.bioDone).length} / '
            '${bioTargets.length}',
            style: TextStyle(color: EdnaTheme.orange),
          ),
          children: [
            AnimatedOrderColumn(
              key: systemKey,
              children: [
                for (final b in bioTargets)
                  _BioTarget(
                    key: ValueKey(b.id),
                    body: b,
                    system: s,
                    systemBody: detailsFor(b),
                  ),
              ],
            ),
          ],
        ),
    ];
    final estimates = [
      tr('Mapping values are estimated using the community formula.'),
      tr(
        'Species estimates use Deep Space Network habitat data. '
        'Canonn provides base payouts before bonuses.',
      ),
      if (curiosities.any((f) => f.other != null))
        tr('Approach estimates use orbital paths and body radii.'),
    ];
    return ListView(
      key: const PageStorageKey('survey'),
      padding: const EdgeInsets.all(12),
      children: [
        EdnaPanel(key: const ValueKey('survey-hero'), children: [progress]),
        if (bodyPrediction case final prediction? when s.honked && !fssDone)
          _BodyPredictionPanel(prediction),
        if (done)
          EdnaPanel(
            key: const ValueKey('survey-done'),
            children: [
              Row(
                children: [
                  Icon(Icons.verified, color: EdnaTheme.ok),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('System surveyed: nothing left to do here.'),
                      style: TextStyle(color: EdnaTheme.ok),
                    ),
                  ),
                ],
              ),
            ],
          ),
        if (bodies.isNotEmpty)
          EdnaPanel(
            key: const ValueKey('survey-bodies'),
            title: tr('Bodies'),
            collapsible: true,
            children: [
              SystemOrbits(
                key: systemKey,
                system: s.system!,
                bodies: bodies,
                bodyCount: reported,
                surveyBodies: s.bodies,
                showSurveyProgress: true,
              ),
            ],
          ),
        if (curiosities.isNotEmpty)
          SurveyCuriositiesPanel(
            system: s.system!,
            findings: curiosities,
            surveyById: surveyById,
          ),
        if (s.systemSignals.isNotEmpty)
          _SystemSignals(key: systemKey, signals: s.systemSignals),
        if ((edastro, s.address, s.system) case (
          final ask?,
          final address?,
          final system?,
        ))
          EdastroPanel(
            key: ValueKey(('edastro', address, position != null)),
            system: system,
            position: position,
            ask: () => ask(address, position: position),
          ),
        if (panels.length == 2)
          LayoutBuilder(
            builder: (final context, final constraints) {
              if (constraints.maxWidth < 680) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: panels,
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 2, child: panels[0]),
                  const SizedBox(width: 12),
                  Expanded(flex: 3, child: panels[1]),
                ],
              );
            },
          )
        else
          ...panels,
        if (bodies.isNotEmpty || panels.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              estimates.join(' '),
              key: const ValueKey('survey-estimates'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: EdnaTheme.textMediumEmphasis,
              ),
            ),
          ),
      ],
    );
  }

  SystemMap? get _currentSystemMap {
    final map = systemMap;
    return map != null && survey.matchesMap(map) ? map : null;
  }
}

/// The name of [b] without the name of the system: `Sol 3 a` is `3 a`.
String shortBodyName(final SurveyBody b, final SystemSurvey s) {
  final system = s.system;
  if (system != null &&
      b.name.length > system.length &&
      b.name.startsWith('$system ')) {
    return b.name.substring(system.length + 1);
  }
  return b.name;
}

String _ls(final double? ls) =>
    ls == null ? '' : tr('{ls} ls', {'ls': formatNumber(ls.round())});

List<SurveyBody> _rankBioTargets(
  final SystemSurvey survey,
  final SurveyPayout payout,
) {
  final latest = survey.lastSurfaceBodyId;
  return survey.bioTargets..sort((a, b) {
    if (a.id == b.id) return 0;
    if (a.id == latest) return -1;
    if (b.id == latest) return 1;
    if (a.bioDone != b.bioDone) return a.bioDone ? 1 : -1;
    final byValue = (payout.bioByBody[b.id]?.high ?? -1).compareTo(
      payout.bioByBody[a.id]?.high ?? -1,
    );
    return byValue != 0 ? byValue : a.id.compareTo(b.id);
  });
}

// --- Honk ---

const _progressDiameter = 88.0;

/// The values of the survey: a readout, in the lettering of numbers.
final _progressValueStyle = EdnaTheme.numbers(fontSize: EdnaTheme.fontTitle);

/// Whole-system estimates while the FSS survey is still in progress.
class _BodyPredictionPanel extends StatelessWidget {
  const _BodyPredictionPanel(this.prediction);

  final HonkPrediction prediction;

  @override
  Widget build(BuildContext context) {
    // Keep the thresholds of the evaluated model. Earth-like worlds are
    // rare enough that a modest probability is worth calling out.
    final scores = [
      (tr('Earth-like world'), prediction.elw, .02, .03, .05),
      (tr('Terraformable planet'), prediction.terraformable, .30, .50, .65),
      (tr('Water world'), prediction.water, .15, .25, .35),
      if (prediction.ammonia case final score?)
        (tr('Ammonia world'), score, .03, .05, .08),
    ].where((p) => p.$2 >= p.$3).toList()..sort((a, b) => b.$2.compareTo(a.$2));
    if (scores.isEmpty) return const SizedBox.shrink();
    return EdnaPanel(
      key: const ValueKey('survey-body-prediction'),
      title: tr('Body prediction'),
      children: [
        Wrap(
          spacing: 24,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final (label, score, _, highlighted, strong) in scores)
              MergeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Flexible(child: Text(label)),
                    Text(
                      '${formatDecimal(score * 100, digits: 1)}%',
                      style: EdnaTheme.numbers(
                        fontSize: EdnaTheme.fontLarge,
                        color: score >= strong
                            ? EdnaTheme.ok
                            : score >= highlighted
                            ? EdnaTheme.orange
                            : null,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          tr(
            'Estimated chance of at least one match in this system. '
            'The model was trained on community scans shared through EDDN.',
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// Rings going out from the ship, like the discovery scanner's pulse.
class _HonkPrompt extends StatefulWidget {
  const _HonkPrompt({this.payout, this.edsmStatus});

  final SurveyPayout? payout;
  final String? edsmStatus;

  @override
  State<_HonkPrompt> createState() => _HonkPromptState();
}

class _HonkPromptState extends State<_HonkPrompt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse
        ..stop()
        ..value = 0.5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => _ProgressHeader(
    key: const ValueKey('survey-honk'),
    payout: widget.payout,
    edsmStatus: widget.edsmStatus,
    circle: SizedBox.square(
      dimension: _progressDiameter,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (final context, child) => CustomPaint(
          painter: _PulsePainter(_pulse.value, EdnaTheme.orange),
          child: child,
        ),
        child: Center(
          child: Icon(Icons.campaign, size: 28, color: EdnaTheme.orange),
        ),
      ),
    ),
    description: [
      Text(
        tr('Honk!'),
        style: _progressValueStyle.copyWith(color: EdnaTheme.orange),
      ),
      Text(
        tr(
          'Fire the discovery scanner to find out how many bodies the '
          'system has.',
        ),
      ),
    ],
  );
}

class _PulsePainter extends CustomPainter {
  _PulsePainter(this.t, this.color);

  final double t;
  final Color color;

  @override
  void paint(final Canvas canvas, final Size size) {
    final center = size.center(Offset.zero);
    final maxR = size.shortestSide / 2;
    const minR = 19.0;
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1;
      canvas.drawCircle(
        center,
        minR + p * (maxR - minR),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color.withValues(alpha: (1 - p) * 0.8),
      );
    }
    canvas.drawCircle(
      center,
      minR,
      Paint()..color = color.withValues(alpha: 0.12),
    );
  }

  @override
  bool shouldRepaint(final _PulsePainter old) => old.t != t;
}

// --- FSS progress ---

class _ScanProgress extends StatelessWidget {
  const _ScanProgress({
    required this.scanned,
    required this.total,
    required this.otherSignals,
    required this.complete,
    required this.payout,
    this.edsmStatus,
  });

  final int scanned;
  final int? total;
  final int? otherSignals;
  final bool complete;
  final SurveyPayout payout;
  final String? edsmStatus;

  @override
  Widget build(final BuildContext context) {
    final total = this.total;
    final fraction = total == null || total == 0
        ? (complete ? 1.0 : 0.0)
        : (scanned / total).clamp(0.0, 1.0);
    final orange = EdnaTheme.orange;
    return _ProgressHeader(
      key: const ValueKey('survey-progress'),
      payout: payout,
      edsmStatus: edsmStatus,
      circle: SizedBox.square(
        dimension: _progressDiameter,
        child: CustomPaint(
          painter: _RingPainter(
            fraction,
            complete ? EdnaTheme.ok : orange,
            EdnaTheme.panelBorder.withValues(alpha: 0.3),
            total ?? 0,
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  total == null ? '$scanned' : '$scanned/$total',
                  key: const ValueKey('survey-count'),
                  semanticsLabel: total == null
                      ? '$scanned ${tr('bodies')}'
                      : tr('{scanned} of {total} bodies', {
                          'scanned': scanned,
                          'total': total,
                        }),
                  style: _progressValueStyle.copyWith(
                    color: complete ? EdnaTheme.ok : orange,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      description: [
        Text(
          complete
              ? tr('All bodies found')
              : tr(
                  'Open the Full Spectrum Scanner and find the '
                  'remaining bodies.',
                ),
          style: TextStyle(
            color: complete ? EdnaTheme.ok : null,
            fontWeight: FontWeight.bold,
          ),
        ),
        if (otherSignals case final n? when n > 0) ...[
          const SizedBox(height: 4),
          Text(
            tr('{count} other signals', {'count': n}),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({
    super.key,
    required this.circle,
    required this.description,
    required this.payout,
    required this.edsmStatus,
  });

  final Widget circle;
  final List<Widget> description;
  final SurveyPayout? payout;
  final String? edsmStatus;

  @override
  Widget build(final BuildContext context) {
    final summary = payout;
    final progress = Row(
      children: [
        circle,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...description,
              if (edsmStatus case final status?)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    status,
                    key: const ValueKey('survey-edsm'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: EdnaTheme.textMediumEmphasis,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    if (summary == null) return progress;
    final values = _SurveyValues(payout: summary);
    final size = _progressValueStyle.fontSize!;
    final scale = MediaQuery.textScalerOf(context).scale(size) / size;
    return LayoutBuilder(
      builder: (final context, final constraints) {
        final width = constraints.maxWidth;
        if (width >= 580 * scale) {
          return Row(
            children: [
              Expanded(child: progress),
              const SizedBox(width: 16),
              Flexible(child: values),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [progress, const SizedBox(height: 8), values],
        );
      },
    );
  }
}

class _SurveyValues extends StatelessWidget {
  const _SurveyValues({required this.payout});

  final SurveyPayout payout;

  @override
  Widget build(final BuildContext context) {
    final (low: low, high: high) = payout.potential;
    final potential = switch ((low, high)) {
      (_, 0) => '—',
      _ when low == high => tr('≈ {credits}', {'credits': formatCredits(low)}),
      _ => '${formatNumber(low)} – ${formatCredits(high)}',
    };
    final label = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: EdnaTheme.textMediumEmphasis);
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(tr('Scanned value'), style: label, textAlign: TextAlign.end),
          Text(
            tr('≈ {credits}', {'credits': formatCredits(payout.scanned)}),
            key: const ValueKey('survey-scanned-value'),
            textAlign: TextAlign.end,
            style: _progressValueStyle.copyWith(color: EdnaTheme.ok),
          ),
          const SizedBox(height: 6),
          Text(
            payout.partial ? tr('Known potential') : tr('Estimated total'),
            style: label,
            textAlign: TextAlign.end,
          ),
          Text(
            potential,
            key: const ValueKey('survey-potential-value'),
            textAlign: TextAlign.end,
            style: _progressValueStyle.copyWith(color: EdnaTheme.orange),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.fraction, this.color, this.track, this.ticks);

  final double fraction;
  final Color color;
  final Color track;
  final int ticks;

  @override
  void paint(final Canvas canvas, final Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 8;
    final rect = Rect.fromCircle(center: center, radius: r);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..color = track,
    );
    if (fraction > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * fraction,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round
          ..color = color
          ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 3),
      );
    }
    // One tick per body, up to where they would touch.
    if (ticks > 0 && ticks <= 80) {
      final tick = Paint()
        ..strokeWidth = 1.5
        ..color = EdnaTheme.bgBlack;
      for (var i = 0; i < ticks; i++) {
        final a = -math.pi / 2 + 2 * math.pi * i / ticks;
        final d = Offset(math.cos(a), math.sin(a));
        canvas.drawLine(center + d * (r - 5), center + d * (r + 5), tick);
      }
    }
  }

  @override
  bool shouldRepaint(final _RingPainter old) =>
      old.fraction != fraction || old.color != color || old.ticks != ticks;
}

// --- Bodies ---

class _SystemSignals extends StatelessWidget {
  const _SystemSignals({super.key, required this.signals});

  final List<SurveySystemSignal> signals;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final ordered = [...signals]
      ..sort((a, b) {
        final kind = a.kind.index.compareTo(b.kind.index);
        return kind != 0
            ? kind
            : (a.name ?? a.label).toLowerCase().compareTo(
                (b.name ?? b.label).toLowerCase(),
              );
      });
    return EdnaPanel(
      key: const ValueKey('survey-system-signals'),
      title: tr('Noteworthy system signals'),
      collapsible: true,
      trailing: Text(
        formatNumber(signals.length),
        style: TextStyle(color: EdnaTheme.orange),
      ),
      children: [
        LayoutBuilder(
          builder: (final context, final bounds) {
            const gap = 16.0;
            final width = bounds.maxWidth < 680
                ? bounds.maxWidth
                : (bounds.maxWidth - gap) / 2;
            return Wrap(
              spacing: gap,
              runSpacing: 4,
              children: [
                for (final signal in ordered)
                  SizedBox(
                    width: width,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          switch (signal.kind) {
                            SystemSignalKind.station ||
                            SystemSignalKind.installation => Icons.apartment,
                            SystemSignalKind.fleetCarrier ||
                            SystemSignalKind.squadronCarrier ||
                            SystemSignalKind.megaship => Icons.rocket_launch,
                            SystemSignalKind.stellarPhenomena ||
                            SystemSignalKind.anomaly => Icons.auto_awesome,
                            _ => Icons.radar,
                          },
                          size: 15,
                          color: EdnaTheme.orange,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              text: signal.name ?? signal.label,
                              children: [
                                if (signal.name != null &&
                                    signal.name != signal.label)
                                  TextSpan(
                                    text: ' · ${signal.label}',
                                    style: TextStyle(
                                      color: EdnaTheme.textMediumEmphasis,
                                    ),
                                  ),
                              ],
                            ),
                            style: theme.bodySmall,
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
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.colour, {this.icon});

  final String text;
  final Color colour;
  final IconData? icon;

  @override
  Widget build(final BuildContext context) => Container(
    margin: const EdgeInsets.only(right: 6, top: 4),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(border: EdnaTheme.frame(color: colour)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 12, color: colour),
          const SizedBox(width: 3),
        ],
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: EdnaTheme.fontSmall, color: colour),
          ),
        ),
      ],
    ),
  );
}

List<Widget> _tags(final SurveyBody b) => [
  if (b.terraformable) _Tag(tr('Terraformable'), EdnaTheme.ok),
  if (b.landable == true) _Tag(tr('Landable'), EdnaTheme.orange),
  if (b.bio > 0)
    _Tag(
      tr('{count} bio', {'count': b.bio}),
      EdnaTheme.ok,
      icon: Icons.biotech,
    ),
  if (b.geo > 0)
    _Tag(
      tr('{count} geo', {'count': b.geo}),
      EdnaTheme.warn,
      icon: Icons.landscape,
    ),
  if (b.wasMapped == false)
    _Tag(tr('First to map'), EdnaTheme.orange, icon: Icons.flag),
];

class _MapTarget extends StatelessWidget {
  const _MapTarget({
    super.key,
    required this.body,
    required this.system,
    required this.systemBody,
  });

  final SurveyBody body;
  final SystemSurvey system;
  final SystemBody? systemBody;

  @override
  Widget build(final BuildContext context) {
    final b = body;
    final value = b.valueWhenMapped;
    return Opacity(
      opacity: b.mapped ? 0.55 : 1,
      child: Padding(
        key: ValueKey('survey-map-${b.id}'),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BodyGlyph(
              kind: BodyKind.planet,
              subType: b.subType,
              hasAtmosphere: systemBody?.hasSurfaceAtmosphere ?? false,
              landable: (systemBody?.landable ?? b.landable) == true,
              rings: systemBody?.rings ?? const [],
              size: 44,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shortBodyName(b, system),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (b.surfaceSignals.isNotEmpty)
                    Wrap(
                      children: [
                        for (final signal in b.surfaceSignals)
                          _Tag(
                            '${signal.label} · ${formatNumber(signal.count)}',
                            EdnaTheme.warn,
                            icon: Icons.radar,
                          ),
                      ],
                    ),
                  Text(
                    [
                      ?b.subType,
                      _ls(b.distanceLs),
                      if (systemBody?.knownToEdsm == true &&
                          !b.scanned &&
                          !b.mapped)
                        tr('EDSM'),
                    ].where((s) => s.isNotEmpty).join('  ·  '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (value != null)
                    Text(
                      tr('≈ {credits} when mapped', {
                        'credits': formatCredits(value),
                      }),
                      style: TextStyle(
                        color: EdnaTheme.orange,
                        fontSize: EdnaTheme.fontSmall,
                      ),
                    ),
                  Wrap(children: _tags(b)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              b.mapped ? Icons.check_circle : Icons.radio_button_unchecked,
              color: b.mapped ? EdnaTheme.ok : EdnaTheme.orange,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

class _BioTarget extends StatelessWidget {
  const _BioTarget({
    super.key,
    required this.body,
    required this.system,
    required this.systemBody,
  });

  final SurveyBody body;
  final SystemSurvey system;
  final SystemBody? systemBody;

  @override
  Widget build(final BuildContext context) {
    final b = body;
    return Opacity(
      opacity: b.bioDone ? 0.55 : 1,
      child: Padding(
        key: ValueKey('survey-bio-${b.id}'),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BodyGlyph(
              kind: BodyKind.planet,
              subType: b.subType,
              hasAtmosphere: systemBody?.hasSurfaceAtmosphere ?? false,
              landable: (systemBody?.landable ?? b.landable) == true,
              rings: systemBody?.rings ?? const [],
              size: 44,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shortBodyName(b, system),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  BioSignalDetails(body: b),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
