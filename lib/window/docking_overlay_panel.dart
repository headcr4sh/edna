import 'dart:async' show Timer;
import 'dart:math' as math;

import 'package:edna/l10n/dates.dart' show formatCountdown;
import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/station/landing_pad.dart'
    show DockingGuideLayout, PadDistance, starportLandingPadPositions;
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:edna/window/overlay_panel.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:xml/xml.dart' show XmlDocument, XmlFindExtension;

/// A station or carrier deck as seen on approach, with the assigned pad lit.
class DockingOverlayPanel extends StatefulWidget {
  const DockingOverlayPanel({
    super.key,
    required this.layout,
    required this.pad,
    this.deadline,
  });

  final DockingGuideLayout layout;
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
    if (widget.layout != oldWidget.layout) _updateAnimations();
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
    _updateAnimations();
  }

  void _updateAnimations() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _padPulse.value = 1;
      _redPulse.value = 1;
    } else {
      if (!_padPulse.isAnimating) _padPulse.repeat(reverse: true);
      if (widget.layout == DockingGuideLayout.fleetCarrier) {
        _redPulse.stop();
      } else if (!_redPulse.isAnimating) {
        _redPulse.repeat(reverse: true);
      }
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
    if (!widget.layout.hasPad(widget.pad)) return const SizedBox.shrink();
    if (widget.layout == DockingGuideLayout.starport) return _buildGuide();
    return FutureBuilder(
      future: _FleetCarrierDeck.load,
      builder: (context, snapshot) => snapshot.hasData
          ? _buildGuide(carrier: snapshot.data)
          : const SizedBox.shrink(),
    );
  }

  Widget _buildGuide({final _FleetCarrierDeck? carrier}) {
    final pad = widget.pad;
    final glassAlpha = OverlayStyle.glassAlpha(context);
    final size = carrier?.size ?? _diagramSize;
    final shape = carrier?.pads[pad - 1] ?? _padShapes[pad]!;
    final label = carrier == null
        ? tr(
            switch (_dockDepth(pad)) {
              PadDistance.near => "{clock} o'clock near",
              PadDistance.mid => "{clock} o'clock mid",
              PadDistance.far => "{clock} o'clock far",
            },
            {'clock': starportLandingPadPositions[pad - 1].clock},
          )
        : tr('Fleet Carrier');
    final remaining = widget.deadline?.difference(DateTime.now());
    final time = remaining == null ? null : formatCountdown(remaining);
    const shadows = [Shadow(color: Colors.black, blurRadius: 4)];
    return SizedBox(
      height: 320,
      child: Semantics(
        image: true,
        label: label,
        child: AspectRatio(
          aspectRatio: size.aspectRatio,
          child: FittedBox(
            child: SizedBox.fromSize(
              size: size,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: carrier == null
                          ? _DockingDiagram(pad, glassAlpha)
                          : _FleetCarrierDiagram(carrier, pad, glassAlpha),
                    ),
                  ),
                  RepaintBoundary(
                    child: CustomPaint(painter: _AssignedPad(shape, _padPulse)),
                  ),
                  if (carrier == null)
                    RepaintBoundary(
                      child: CustomPaint(painter: _DockingLights(_redPulse)),
                    ),
                  Align(
                    // The gap between the carrier's aft extensions is smaller
                    // than the station's centre opening.
                    alignment: carrier == null
                        ? Alignment.center
                        : Alignment.bottomCenter,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$pad',
                          textScaler: TextScaler.noScaling,
                          style: OverlayStyle.body.copyWith(
                            fontSize: carrier == null ? 29 : 17,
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
                              fontSize: carrier == null ? 15 : 9,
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
const _redLightGlowSpread = 4.8;
const _lipDepth = -.055;
final _focalLength = _entranceRadius * _cameraDistance / _radius;
final _diagramSize = Size(
  2 * (_lightOffset + _lightWidth / 2 + _redLightGlowSpread + 3 * _lightBlur),
  2 * (_apothem * _focalLength / (_cameraDistance + _lipDepth) + .55),
);
final _centre = _diagramSize.center(Offset.zero);
const _padFillColor = Color(0xff284953);

final class _FleetCarrierDeck {
  const _FleetCarrierDeck(this.size, this.outline, this.pads);

  final Size size;
  final Path outline;
  final List<Path> pads;

  static final load = rootBundle
      .loadString('assets/fleet-carrier-docking.svg')
      .then(_read);

  static _FleetCarrierDeck _read(final String svg) {
    final root = XmlDocument.parse(svg).rootElement;
    final [left, top, width, height] = root
        .getAttribute('viewBox')!
        .split(RegExp(r'\s+'))
        .map(double.parse)
        .toList();
    final scale = _diagramSize.height / height;
    final elements = {
      for (final element in root.findAllElements('path'))
        element.getAttribute('id'): element,
    };

    Path shape(final String id) {
      final element = elements[id]!;
      // The bundled SVG stores each shape as an absolute, closed polygon.
      final coordinates = element
          .getAttribute('d')!
          .split(RegExp(r'[MLZ,\s]+'))
          .where((token) => token.isNotEmpty)
          .map(double.parse)
          .toList();
      return Path()..addPolygon([
        for (var i = 0; i < coordinates.length; i += 2)
          Offset(
            (coordinates[i] - left) * scale,
            (coordinates[i + 1] - top) * scale,
          ),
      ], true);
    }

    return _FleetCarrierDeck(
      Size(width * scale, height * scale),
      shape('dock-outline'),
      [
        for (var pad = 1; pad <= DockingGuideLayout.fleetCarrierPadCount; pad++)
          shape('pad-${pad.toString().padLeft(2, '0')}'),
      ],
    );
  }
}

class _FleetCarrierDiagram extends CustomPainter {
  const _FleetCarrierDiagram(this.deck, this.pad, this.glassAlpha);

  final _FleetCarrierDeck deck;
  final int pad;
  final double glassAlpha;

  @override
  void paint(final Canvas canvas, final Size size) {
    canvas.drawPath(
      deck.outline,
      Paint()..color = const Color(0xff153138).withValues(alpha: glassAlpha),
    );
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..color = OverlayStyle.cyan.withValues(alpha: .86)
      ..strokeWidth = 1.4;
    canvas.drawPath(deck.outline, border);
    border
      ..color = OverlayStyle.cyan.withValues(alpha: .63)
      ..strokeWidth = .85;
    final fill = Paint()..color = _padFillColor;
    for (final (index, shape) in deck.pads.indexed) {
      if (index + 1 == pad) continue;
      canvas.drawPath(shape, fill);
      canvas.drawPath(shape, border);
    }
  }

  @override
  bool shouldRepaint(final _FleetCarrierDiagram oldDelegate) =>
      oldDelegate.deck != deck ||
      oldDelegate.pad != pad ||
      oldDelegate.glassAlpha != glassAlpha;
}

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

// Match pad 17's dimensions: its field fits one large and one small pad,
// with a gap between them and at both ends.
const _smallToLargePadRatio = .25;
const _largePadSide = (_fieldEdge - 3 * _gap) / (1 + _smallToLargePadRatio);
const _smallPadSide = _largePadSide * _smallToLargePadRatio;
const _mediumPadSide = (_smallPadSide + _largePadSide) / 2;

double _padSide(final int pad) => _smallPads.contains(pad)
    ? _smallPadSide
    : (_mediumPads.contains(pad) ? _mediumPadSide : _largePadSide);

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
      final total = pads.fold(0.0, (sum, pad) => sum + _padSide(pad));
      final groupLength = total + _gap * (pads.length - 1);
      var depth = band * _fieldEdge + (_fieldEdge - groupLength) / 2;
      for (final pad in pads) {
        final side = _padSide(pad);
        shapes[pad] = _panel(clock, depth, depth + side, side / 2);
        depth += side + _gap;
      }
    }
  }
  return shapes;
}

class _DockingDiagram extends CustomPainter {
  const _DockingDiagram(this.pad, this.glassAlpha);

  final int pad;
  final double glassAlpha;

  @override
  void paint(final Canvas canvas, final Size size) {
    const cyan = OverlayStyle.cyan;
    final front = _ring(0);
    const faces = [Color(0xff153138), Color(0xff10262d), Color(0xff0d2027)];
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

    final padFill = Paint()..color = _padFillColor;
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
      oldDelegate.pad != pad || oldDelegate.glassAlpha != glassAlpha;
}

class _DockingLights extends CustomPainter {
  _DockingLights(this.redPulse) : super(repaint: redPulse);

  final Animation<double> redPulse;

  @override
  void paint(final Canvas canvas, final Size size) {
    for (final (sign, color, coreColor, strength, spread, haloOpacity) in [
      (
        -1,
        const Color(0xffff3425),
        const Color(0xffffe1d9),
        Curves.easeInOut.transform(redPulse.value),
        _redLightGlowSpread,
        1.0,
      ),
      (1, const Color(0xff3cf46d), const Color(0xffd9ffe3), 1.0, 3.4, .76),
    ]) {
      if (strength == 0) continue;
      final glow = Paint()
        ..color = color.withValues(alpha: strength * haloOpacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _lightBlur);
      final lens = Paint()
        ..color = color.withValues(alpha: strength)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .55);
      final innerGlow = Paint()
        ..color = color.withValues(alpha: strength * haloOpacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.7);
      final core = Paint()..color = coreColor.withValues(alpha: strength);
      for (final heightOffset in [-6.5, 6.5]) {
        final light = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: _centre.translate(_lightOffset * sign, heightOffset),
            width: _lightWidth,
            height: 7,
          ),
          const Radius.circular(1.7),
        );
        canvas.drawRRect(light.inflate(spread), glow);
        canvas.drawRRect(light.inflate(1.8), innerGlow);
        canvas.drawRRect(light, lens);
        canvas.drawRRect(light.deflate(1.15), core);
      }
    }
  }

  @override
  bool shouldRepaint(final _DockingLights oldDelegate) =>
      oldDelegate.redPulse != redPulse;
}

class _AssignedPad extends CustomPainter {
  _AssignedPad(this.shape, this.pulse) : super(repaint: pulse);

  final Path shape;
  final Animation<double> pulse;

  @override
  void paint(final Canvas canvas, final Size size) {
    final strength = Curves.easeInOut.transform(pulse.value);
    final fill = Color.lerp(
      const Color(0xffa45513),
      OverlayStyle.amber,
      strength,
    )!;
    final centre = Color.lerp(fill, const Color(0xffffcb65), strength)!;
    final edge = Color.lerp(
      OverlayStyle.amber,
      const Color(0xffffedb9),
      strength,
    )!;
    canvas.drawPath(
      shape,
      Paint()
        ..color = const Color(0xffff6209).withValues(alpha: .2 + strength * .8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawPath(
      shape,
      Paint()
        ..color = OverlayStyle.amber.withValues(alpha: .15 + strength * .85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawPath(
      shape,
      Paint()
        ..shader = RadialGradient(
          radius: .72,
          colors: [centre, fill],
        ).createShader(shape.getBounds()),
    );
    canvas.drawPath(
      shape,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(final _AssignedPad oldDelegate) =>
      oldDelegate.shape != shape || oldDelegate.pulse != pulse;
}
