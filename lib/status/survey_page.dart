import 'dart:math' as math;

import 'package:edna/exploration/bio_catalogue.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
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
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) => SurveyView(survey: session.survey),
      ),
    );
  }
}

class SurveyView extends StatelessWidget {
  const SurveyView({super.key, required this.survey});

  final SystemSurvey survey;

  @override
  Widget build(final BuildContext context) {
    final s = survey;
    if (s.isEmpty) {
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
    final step = s.step;
    final mapTargets = s.mapTargets;
    final bioTargets = s.bioTargets;
    final progress = step == SurveyStep.honk
        ? const _HonkPrompt()
        : _ScanProgress(survey: s);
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
            for (final b in mapTargets) _MapTarget(body: b, system: s),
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
            for (final b in bioTargets) _BioTarget(body: b, system: s),
          ],
        ),
    ];
    final estimates = [
      if (mapTargets.isNotEmpty)
        tr('Mapping values are estimated using the community formula.'),
      if (bioTargets.isNotEmpty)
        tr(
          'Species estimates use Deep Space Network habitat data. '
          'Canonn provides base payouts before bonuses.',
        ),
    ];
    return ListView(
      key: const PageStorageKey('survey'),
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          s.system!.toUpperCase(),
          style: TextStyle(
            color: EdnaTheme.orange,
            letterSpacing: 2.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        _StepBar(step: step),
        const SizedBox(height: 12),
        EdnaPanel(
          key: const ValueKey('survey-hero'),
          children: [
            if (s.scanned == 0)
              progress
            else
              LayoutBuilder(
                builder: (final context, final constraints) {
                  final bodies = _BodyStrip(survey: s);
                  if (constraints.maxWidth >= 520) {
                    return Row(
                      children: [
                        SizedBox(width: 300, child: progress),
                        const SizedBox(width: 16),
                        Expanded(child: bodies),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [progress, const SizedBox(height: 8), bodies],
                  );
                },
              ),
          ],
        ),
        if (step == SurveyStep.done)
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
        if (estimates.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              estimates.join(' '),
              key: const ValueKey('survey-estimates'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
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

// --- Steps ---

class _StepBar extends StatelessWidget {
  const _StepBar({required this.step});

  final SurveyStep step;

  static const _steps = [
    (SurveyStep.honk, Icons.campaign, 'Honk'),
    (SurveyStep.fss, Icons.radar, 'Scan'),
    (SurveyStep.map, Icons.travel_explore, 'Map'),
    (SurveyStep.bio, Icons.biotech, 'Bio'),
  ];

  @override
  Widget build(final BuildContext context) => Row(
    children: [
      for (final (i, (s, icon, label)) in _steps.indexed) ...[
        if (i > 0)
          Expanded(
            child: Container(
              height: 2,
              margin: const EdgeInsets.only(bottom: 18),
              color: step.index >= s.index
                  ? EdnaTheme.orange
                  : EdnaTheme.panelBorder.withValues(alpha: 0.4),
            ),
          ),
        _StepDot(
          key: ValueKey('survey-step-${s.name}'),
          icon: icon,
          label: tr(label),
          done: step.index > s.index,
          current: step == s,
        ),
      ],
    ],
  );
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    super.key,
    required this.icon,
    required this.label,
    required this.done,
    required this.current,
  });

  final IconData icon;
  final String label;
  final bool done;
  final bool current;

  @override
  Widget build(final BuildContext context) {
    final orange = EdnaTheme.orange;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? orange : EdnaTheme.panelBg,
            border: Border.all(
              color: done || current
                  ? orange
                  : EdnaTheme.panelBorder.withValues(alpha: 0.5),
              width: current ? 2.5 : 1.5,
            ),
            boxShadow: [
              if (current)
                BoxShadow(
                  color: orange.withValues(alpha: 0.55),
                  blurRadius: 12,
                ),
            ],
          ),
          child: Icon(
            done ? Icons.check : icon,
            size: 18,
            color: done
                ? EdnaTheme.bgBlack
                : current
                ? orange
                : EdnaTheme.textDisabled,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: done || current ? orange : EdnaTheme.textDisabled,
          ),
        ),
      ],
    );
  }
}

// --- Honk ---

const _progressDiameter = 88.0;

/// Rings going out from the ship, like the discovery scanner's pulse.
class _HonkPrompt extends StatefulWidget {
  const _HonkPrompt();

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
  Widget build(final BuildContext context) => Row(
    key: const ValueKey('survey-honk'),
    children: [
      SizedBox.square(
        dimension: _progressDiameter,
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (final context, _) => CustomPaint(
            painter: _PulsePainter(_pulse.value, EdnaTheme.orange),
            child: Center(
              child: Icon(Icons.campaign, size: 28, color: EdnaTheme.orange),
            ),
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Honk!'),
              style: TextStyle(
                color: EdnaTheme.orange,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              tr(
                'Fire the discovery scanner to find out how many bodies the '
                'system has.',
              ),
            ),
          ],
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
  const _ScanProgress({required this.survey});

  final SystemSurvey survey;

  @override
  Widget build(final BuildContext context) {
    final s = survey;
    final scanned = s.scanned;
    final total = s.bodyCount;
    final fraction = total == null || total == 0
        ? (s.fssDone ? 1.0 : 0.0)
        : (scanned / total).clamp(0.0, 1.0);
    final orange = EdnaTheme.orange;
    return Row(
      key: const ValueKey('survey-progress'),
      children: [
        SizedBox.square(
          dimension: _progressDiameter,
          child: CustomPaint(
            painter: _RingPainter(
              fraction,
              s.fssDone ? EdnaTheme.ok : orange,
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
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: s.fssDone ? EdnaTheme.ok : orange,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.fssDone
                    ? tr('All bodies found')
                    : tr(
                        'Open the Full Spectrum Scanner and find the '
                        'remaining bodies.',
                      ),
                style: TextStyle(
                  color: s.fssDone ? EdnaTheme.ok : null,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (s.nonBodyCount case final n? when n > 0) ...[
                const SizedBox(height: 4),
                Text(
                  tr('{count} other signals', {'count': n}),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ],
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

/// A body drawn by its class: a star glows, a gas giant has bands, a
/// terraformable planet a green orbit. The colours are a picture, not data.
class _BodyGlyph extends StatelessWidget {
  const _BodyGlyph({required this.body, this.size = 40});

  final SurveyBody body;
  final double size;

  @override
  Widget build(final BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: _GlyphPainter(body)),
  );
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.body);

  final SurveyBody body;

  static Color _starColour(final String t) {
    if (t.contains('black hole')) return const Color(0xFF111111);
    if (t.contains('neutron')) return const Color(0xFF7FE7FF);
    if (t.contains('white dwarf')) return const Color(0xFFF4F7FF);
    return switch (t.isEmpty ? '' : t[0]) {
      'o' => const Color(0xFF9BB0FF),
      'b' => const Color(0xFFAABFFF),
      'a' => const Color(0xFFCAD7FF),
      'f' => const Color(0xFFF8F7FF),
      'g' => const Color(0xFFFFF1C9),
      'k' => const Color(0xFFFFC98A),
      'm' => const Color(0xFFFF9C5B),
      _ => const Color(0xFFE06040),
    };
  }

  static (Color, Color) _planetColours(final String t) {
    if (t.contains('earth-like') || t.contains('earthlike')) {
      return (const Color(0xFF3FA7D6), const Color(0xFF4CAF50));
    }
    if (t.contains('water world')) {
      return (const Color(0xFF2B6CB0), const Color(0xFF63B3ED));
    }
    if (t.contains('ammonia')) {
      return (const Color(0xFFD9A441), const Color(0xFF8C6A2E));
    }
    if (t.contains('gas giant')) {
      return (const Color(0xFFC9A27E), const Color(0xFF8D6E52));
    }
    if (t.contains('icy')) {
      return (const Color(0xFFDDF1F8), const Color(0xFF9CC6D6));
    }
    if (t.contains('rocky ice')) {
      return (const Color(0xFFB8C8D0), const Color(0xFF7D8F99));
    }
    if (t.contains('metal-rich') || t.contains('metal rich')) {
      return (const Color(0xFF8A6A5C), const Color(0xFF4A3830));
    }
    if (t.contains('high metal')) {
      return (const Color(0xFFB98D63), const Color(0xFF6E5038));
    }
    return (const Color(0xFF9C8A78), const Color(0xFF5E5045));
  }

  @override
  void paint(final Canvas canvas, final Size size) {
    final c = size.center(Offset.zero);
    final t = (body.subType ?? '').toLowerCase();
    if (body.star) {
      final colour = _starColour(t);
      final r = size.shortestSide * 0.3;
      canvas.drawCircle(
        c,
        r * 1.6,
        Paint()
          ..color = colour.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawCircle(c, r, Paint()..color = colour);
      if (t.contains('black hole')) {
        canvas.drawCircle(
          c,
          r * 1.15,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = EdnaTheme.orange,
        );
      }
      return;
    }
    final r = size.shortestSide * 0.34;
    final (light, dark) = _planetColours(t);
    final disc = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.4),
          colors: [light, dark],
        ).createShader(disc),
    );
    if (t.contains('gas giant')) {
      canvas.save();
      canvas.clipPath(Path()..addOval(disc));
      final band = Paint()..color = dark.withValues(alpha: 0.45);
      for (var i = -2; i <= 2; i++) {
        canvas.drawRect(
          Rect.fromLTWH(
            c.dx - r,
            c.dy + i * r * 0.4 - r * 0.07,
            2 * r,
            r * 0.14,
          ),
          band,
        );
      }
      canvas.restore();
    }
    if (body.terraformable) {
      final orbit = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = EdnaTheme.ok;
      const dashes = 16;
      for (var i = 0; i < dashes; i++) {
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: r + 4),
          2 * math.pi * i / dashes,
          math.pi / dashes,
          false,
          orbit,
        );
      }
    }
  }

  @override
  bool shouldRepaint(final _GlyphPainter old) =>
      old.body.subType != body.subType ||
      old.body.terraformable != body.terraformable;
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
    decoration: BoxDecoration(
      border: Border.all(color: colour.withValues(alpha: 0.7)),
      borderRadius: BorderRadius.circular(3),
    ),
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
            style: TextStyle(fontSize: 11, color: colour),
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
  if (b.wasMapped == false && !b.mapped)
    _Tag(tr('First to map'), EdnaTheme.orange, icon: Icons.flag),
];

class _MapTarget extends StatelessWidget {
  const _MapTarget({required this.body, required this.system});

  final SurveyBody body;
  final SystemSurvey system;

  @override
  Widget build(final BuildContext context) {
    final b = body;
    final value = b.mapValue == null ? null : b.mapValue! + (b.scanValue ?? 0);
    return Opacity(
      opacity: b.mapped ? 0.55 : 1,
      child: Padding(
        key: ValueKey('survey-map-${b.id}'),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _BodyGlyph(body: b, size: 44),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shortBodyName(b, system),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    [
                      ?b.subType,
                      _ls(b.distanceLs),
                    ].where((s) => s.isNotEmpty).join('  ·  '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (value != null)
                    Text(
                      tr('≈ {credits} when mapped', {
                        'credits': formatCredits(value),
                      }),
                      style: TextStyle(color: EdnaTheme.orange, fontSize: 12),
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
  const _BioTarget({required this.body, required this.system});

  final SurveyBody body;
  final SystemSurvey system;

  @override
  Widget build(final BuildContext context) {
    final b = body;
    final small = Theme.of(context).textTheme.bodySmall;
    final candidates = b.possibleSpecies;
    return Opacity(
      opacity: b.bioDone ? 0.55 : 1,
      child: Padding(
        key: ValueKey('survey-bio-${b.id}'),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _BodyGlyph(body: b, size: 44),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shortBodyName(b, system),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Wrap(
                    spacing: 12,
                    children: [
                      Text(
                        tr('{done} of {total} analysed', {
                          'done': b.analysed,
                          'total': b.bio,
                        }),
                        style: TextStyle(
                          color: b.analysed >= b.bio
                              ? EdnaTheme.ok
                              : EdnaTheme.orange,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        tr('{done} of {total} logged in Codex', {
                          'done': b.codexScanned,
                          'total': b.bio,
                        }),
                        style: TextStyle(
                          color: b.codexScanned >= b.bio
                              ? EdnaTheme.ok
                              : EdnaTheme.orange,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  if (b.genuses.isEmpty)
                    Text(
                      b.mapped
                          ? tr('Genera not known yet.')
                          : tr('Map it to learn its genera.'),
                      style: small,
                    ),
                  for (final g in b.genuses)
                    _BioSignal(
                      key: ValueKey(
                        'survey-genus-${b.id}-${g.id}${g.symbol ?? ''}',
                      ),
                      organism: g,
                      candidates: candidates.where(
                        (final s) => s.genus == bioSymbol(g.id),
                      ),
                    ),
                  if (candidates.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      tr('Possible species'),
                      style: small?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    for (final s in candidates)
                      Text(
                        '${s.name} · ${formatCredits(s.value)}',
                        style: small,
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BioSignal extends StatelessWidget {
  const _BioSignal({
    super.key,
    required this.organism,
    required this.candidates,
  });

  final SurveyGenus organism;
  final Iterable<BioSpecies> candidates;

  String? get _payout {
    final g = organism;
    if (g.species case final s?) return formatCredits(s.value);
    if (g.symbol != null) return null;
    final species = candidates.isEmpty ? speciesOfGenus(g.id) : candidates;
    if (species.isEmpty) return null;
    final values = species.map((final s) => s.value);
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    return low == high
        ? tr('≈ {credits}', {'credits': formatCredits(low)})
        : '${formatNumber(low)}–${formatCredits(high)}';
  }

  @override
  Widget build(final BuildContext context) {
    final g = organism;
    final color = g.done ? EdnaTheme.ok : EdnaTheme.orange;
    final payout = _payout;
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(g.identifiedName ?? g.species?.name ?? g.name),
                if (payout != null)
                  Text(payout, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Tooltip(
            message: g.codexScanned ? tr('Codex logged') : tr('Codex pending'),
            child: Icon(
              g.codexScanned ? Icons.menu_book : Icons.menu_book_outlined,
              size: 16,
              color: g.codexScanned ? EdnaTheme.ok : EdnaTheme.label,
            ),
          ),
          const SizedBox(width: 4),
          Tooltip(
            message: tr('{count}/3 samples', {'count': g.samples}),
            child: Row(
              children: [
                for (var i = 1; i <= 3; i++)
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(left: 4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: g.samples >= i ? color : Colors.transparent,
                      border: Border.all(color: color),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BodyStrip extends StatelessWidget {
  const _BodyStrip({required this.survey});

  final SystemSurvey survey;

  @override
  Widget build(final BuildContext context) {
    final bodies = survey.bodies.where((final body) => body.scanned).toList();
    return Semantics(
      label: tr('Bodies'),
      child: SizedBox(
        key: const ValueKey('survey-bodies'),
        height: 52 + MediaQuery.textScalerOf(context).scale(14),
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          itemCount: bodies.length,
          itemBuilder: (final context, final i) =>
              _BodyChip(body: bodies[i], system: survey),
        ),
      ),
    );
  }
}

class _BodyChip extends StatelessWidget {
  const _BodyChip({required this.body, required this.system});

  final SurveyBody body;
  final SystemSurvey system;

  @override
  Widget build(final BuildContext context) => Tooltip(
    message: body.name,
    excludeFromSemantics: true,
    child: SizedBox(
      width: 66,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _BodyGlyph(body: body, size: 34),
          const SizedBox(height: 3),
          Text(
            shortBodyName(body, system),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11),
          ),
          if (body.bio > 0 || body.mapped)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (body.bio > 0)
                  Icon(Icons.biotech, size: 12, color: EdnaTheme.ok),
                if (body.mapped)
                  Icon(Icons.check, size: 12, color: EdnaTheme.ok),
              ],
            ),
        ],
      ),
    ),
  );
}
