import 'dart:async' show Timer;
import 'dart:math' as math;

import 'package:edna/l10n/dates.dart' show formatCountdown;
import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/station/landing_pad.dart'
    show PadDistance, starportLandingPadPositions;
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:edna/window/overlay_panel.dart';
import 'package:material_ui/material_ui.dart';

/// The station interior as seen on approach, with the assigned pad highlighted.
class DockingOverlayPanel extends StatefulWidget {
  const DockingOverlayPanel({super.key, required this.pad, this.deadline});

  final int pad;
  final DateTime? deadline;

  @override
  State<DockingOverlayPanel> createState() => _DockingOverlayPanelState();
}

class _DockingOverlayPanelState extends State<DockingOverlayPanel>
    with TickerProviderStateMixin {
  late final _padPulse = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 850),
  );
  late final _redPulse = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 500),
  );
  Timer? _countdownTick;

  @override
  void initState() {
    super.initState();
    _scheduleCountdown();
  }

  @override
  void didUpdateWidget(final DockingOverlayPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.deadline != oldWidget.deadline) _scheduleCountdown();
  }

  void _scheduleCountdown() {
    _countdownTick?.cancel();
    final remaining = widget.deadline?.difference(DateTime.now());
    if (remaining == null || remaining <= Duration.zero) return;
    const second = Duration.microsecondsPerSecond;
    final partial = remaining.inMicroseconds % second;
    _countdownTick = Timer(
      Duration(microseconds: partial == 0 ? second : partial),
      () {
        setState(() {});
        _scheduleCountdown();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _padPulse.value = 1;
      _redPulse.value = 1;
    } else {
      if (!_padPulse.isAnimating) _padPulse.repeat(reverse: true);
      if (!_redPulse.isAnimating) _redPulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _countdownTick?.cancel();
    _redPulse.dispose();
    _padPulse.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) {
    final pad = widget.pad;
    final position = starportLandingPadPositions[pad - 1];
    final remaining = widget.deadline?.difference(DateTime.now());
    final time = remaining == null ? null : formatCountdown(remaining);
    const shadows = [Shadow(color: Colors.black, blurRadius: 4)];
    return SizedBox(
      height: 320,
      child: Semantics(
        image: true,
        label: tr(
          switch (_dockDepth(pad)) {
            PadDistance.near => "{clock} o'clock near",
            PadDistance.mid => "{clock} o'clock mid",
            PadDistance.far => "{clock} o'clock far",
          },
          {'clock': position.clock},
        ),
        child: AspectRatio(
          aspectRatio: _diagramSize.aspectRatio,
          child: FittedBox(
            child: SizedBox.fromSize(
              size: _diagramSize,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(painter: _DockingDiagram(pad)),
                  ),
                  RepaintBoundary(
                    child: CustomPaint(painter: _AssignedPad(pad, _padPulse)),
                  ),
                  RepaintBoundary(
                    child: CustomPaint(painter: _DockingLights(_redPulse)),
                  ),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$pad',
                          textScaler: TextScaler.noScaling,
                          style: OverlayStyle.body.copyWith(
                            fontSize: 29,
                            fontWeight: FontWeight.w700,
                            height: 1.08,
                            shadows: shadows,
                          ),
                        ),
                        if (time != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            time,
                            semanticsLabel: tr(
                              'Estimated time left is {time}, assuming '
                              '10 minutes from docking clearance.',
                              {'time': time},
                            ),
                            textScaler: TextScaler.noScaling,
                            style: EdnaTheme.numbers(
                              fontSize: 15,
                              color: OverlayStyle.amber,
                            ).copyWith(height: 1.08, shadows: shadows),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _sectorCount = 12;
const _fieldEdge = 1.0;
const _halfEdge = _fieldEdge / 2;
const _gap = .11;
const _sectorAngle = math.pi / 6;
final _apothem = _halfEdge / math.tan(_sectorAngle / 2);
final _radius = _halfEdge / math.sin(_sectorAngle / 2);

const _cameraDistance = 2.0;
const _entranceRadius = 111.0;
const _lightOffset = _entranceRadius + 6;
const _lightWidth = 5.0;
const _lightBlur = 4.2;
const _lightGlowSpread = 2.6;
const _lipDepth = -.055;
final _focalLength = _entranceRadius * _cameraDistance / _radius;
final _diagramSize = Size(
  2 * (_lightOffset + _lightWidth / 2 + _lightGlowSpread + 3 * _lightBlur),
  2 * (_apothem * _focalLength / (_cameraDistance + _lipDepth) + .55),
);
final _centre = _diagramSize.center(Offset.zero);

// The supplied station diagram gives these sizes and the two middle-ring pads.
const _smallPads = {
  1,
  4,
  6,
  12,
  13,
  14,
  16,
  19,
  21,
  27,
  28,
  29,
  31,
  34,
  36,
  42,
  43,
  44,
};
const _mediumPads = {
  3,
  5,
  7,
  8,
  11,
  15,
  18,
  20,
  22,
  23,
  26,
  30,
  33,
  35,
  37,
  38,
  41,
  45,
};

double _padSize(final int pad) =>
    _smallPads.contains(pad) ? .25 : (_mediumPads.contains(pad) ? .75 : 1);

PadDistance _dockDepth(final int pad) => switch (pad) {
  7 || 22 => PadDistance.mid,
  _ => starportLandingPadPositions[pad - 1].distance,
};

Offset _project(final int clock, final double depth, final double across) {
  final radial = Offset.fromDirection((clock - 3) * _sectorAngle);
  final tangent = Offset(-radial.dy, radial.dx);
  return _centre +
      (radial * _apothem + tangent * across) *
          (_focalLength / (_cameraDistance + depth));
}

Path _panel(
  final int clock,
  final double near,
  final double far,
  final double halfWidth,
) => Path()
  ..addPolygon([
    _project(clock, near, -halfWidth),
    _project(clock, near, halfWidth),
    _project(clock, far, halfWidth),
    _project(clock, far, -halfWidth),
  ], true);

Path _ring(final double depth) => Path()
  ..addPolygon([
    for (var clock = 0; clock < _sectorCount; clock++)
      _project(clock, depth, _halfEdge),
  ], true);

final _padShapes = _buildPadShapes();

Map<int, Path> _buildPadShapes() {
  final cells = [
    for (var clock = 0; clock < _sectorCount; clock++)
      [for (final _ in PadDistance.values) <int>[]],
  ];
  for (final (index, position) in starportLandingPadPositions.indexed) {
    final pad = index + 1;
    cells[position.clock % _sectorCount][_dockDepth(pad).index].add(pad);
  }

  final shapes = <int, Path>{};
  for (final (clock, bands) in cells.indexed) {
    for (final (band, pads) in bands.indexed) {
      if (pads.isEmpty) continue;
      final total = pads.fold(0.0, (sum, pad) => sum + _padSize(pad));
      final usable = _fieldEdge - _gap * (pads.length + 1);
      // A large and a small pad share three fields. Keep their size ratio.
      final factor = usable / math.max(1.0, total);
      var depth =
          band * _fieldEdge +
          (_fieldEdge - (total * factor + _gap * (pads.length - 1))) / 2;
      for (final pad in pads) {
        final side = _padSize(pad) * factor;
        shapes[pad] = _panel(clock, depth, depth + side, side / 2);
        depth += side + _gap;
      }
    }
  }
  return shapes;
}

class _DockingDiagram extends CustomPainter {
  const _DockingDiagram(this.pad);

  final int pad;

  @override
  void paint(final Canvas canvas, final Size size) {
    const cyan = OverlayStyle.cyan;
    final front = _ring(0);
    const faces = [Color(0xff153138), Color(0xff10262d), Color(0xff0d2027)];
    final glassAlpha = OverlayStyle.glassAlpha;
    for (final (band, color) in faces.indexed) {
      final surface = _ring(band * _fieldEdge)
        ..fillType = PathFillType.evenOdd
        ..addPath(_ring((band + 1) * _fieldEdge), Offset.zero);
      canvas.drawPath(
        surface,
        Paint()..color = color.withValues(alpha: glassAlpha),
      );
    }

    final ribs = Paint()
      ..color = cyan.withValues(alpha: .34)
      ..strokeWidth = .85;
    for (var clock = 0; clock < _sectorCount; clock++) {
      canvas.drawLine(
        _project(clock, 0, _halfEdge),
        _project(clock, faces.length * _fieldEdge, _halfEdge),
        ribs,
      );
    }
    final outlines = Paint()
      ..color = cyan.withValues(alpha: .52)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var depth = 1; depth <= faces.length; depth++) {
      canvas.drawPath(_ring(depth * _fieldEdge), outlines);
    }
    outlines
      ..color = cyan.withValues(alpha: .86)
      ..strokeWidth = 1.4;
    canvas.drawPath(front, outlines);
    outlines
      ..color = cyan.withValues(alpha: .32)
      ..strokeWidth = .9;
    canvas.drawPath(_ring(_lipDepth), outlines);

    final padFill = Paint()..color = const Color(0xff284953);
    final padBorder = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .55
      ..color = cyan.withValues(alpha: .63);
    for (final entry in _padShapes.entries) {
      if (entry.key == pad) continue;
      canvas.drawPath(entry.value, padFill);
      canvas.drawPath(entry.value, padBorder);
    }
  }

  @override
  bool shouldRepaint(final _DockingDiagram oldDelegate) =>
      oldDelegate.pad != pad;
}

class _DockingLights extends CustomPainter {
  _DockingLights(this.redPulse) : super(repaint: redPulse);

  final Animation<double> redPulse;

  @override
  void paint(final Canvas canvas, final Size size) {
    for (final (sign, color, strength) in [
      (-1, const Color(0xffff5048), Curves.easeInOut.transform(redPulse.value)),
      (1, const Color(0xff56df79), 1.0),
    ]) {
      if (strength == 0) continue;
      final glow = Paint()
        ..color = color.withValues(alpha: strength * .95)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _lightBlur);
      final lens = Paint()..color = color.withValues(alpha: strength);
      for (final heightOffset in [-6.5, 6.5]) {
        final light = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: _centre.translate(_lightOffset * sign, heightOffset),
            width: _lightWidth,
            height: 7,
          ),
          const Radius.circular(1.7),
        );
        canvas.drawRRect(light.inflate(_lightGlowSpread), glow);
        canvas.drawRRect(light, lens);
      }
    }
  }

  @override
  bool shouldRepaint(final _DockingLights oldDelegate) =>
      oldDelegate.redPulse != redPulse;
}

class _AssignedPad extends CustomPainter {
  _AssignedPad(this.pad, this.pulse) : super(repaint: pulse);

  final int pad;
  final Animation<double> pulse;

  @override
  void paint(final Canvas canvas, final Size size) {
    final shape = _padShapes[pad]!;
    final strength = Curves.easeInOut.transform(pulse.value);
    final fill = Color.lerp(
      const Color(0xffa45513),
      OverlayStyle.amber,
      strength,
    )!;
    final edge = Color.lerp(
      OverlayStyle.amber,
      const Color(0xffffd6a5),
      strength,
    )!;
    canvas.drawPath(
      shape,
      Paint()
        ..color = OverlayStyle.amber.withValues(alpha: .5 + strength * .5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5 + strength * 3.5
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 + strength * 2.7),
    );
    canvas.drawPath(shape, Paint()..color = fill);
    canvas.drawPath(
      shape,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
  }

  @override
  bool shouldRepaint(final _AssignedPad oldDelegate) =>
      oldDelegate.pad != pad || oldDelegate.pulse != pulse;
}
