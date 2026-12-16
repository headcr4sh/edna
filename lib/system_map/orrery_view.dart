import 'dart:async';
import 'dart:math' as math;

import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/navigation.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/body_details.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_model.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Interactive view of measured orbits, with a clock independent of gameplay.
class OrreryView extends StatefulWidget {
  const OrreryView({
    super.key,
    required this.map,
    required this.surveyBodies,
    required this.onBack,
  });

  final SystemMap map;
  final Iterable<SurveyBody> surveyBodies;
  final VoidCallback onBack;

  @override
  State<OrreryView> createState() => _OrreryViewState();
}

class _OrreryViewState extends State<OrreryView>
    with SingleTickerProviderStateMixin {
  late OrreryModel _model = OrreryModel(widget.map);
  OrreryNode? _selected;
  OrreryNode? _target;
  bool _ownOrbit = false;
  OrreryNode? get _anchor =>
      (_ownOrbit ? _target?.parent : _target?.focus) ?? _model.primary;
  final _camera = OrbitCamera(galacticBounds: false);
  Size _size = Size.zero;
  GalaxyCameraPose? _overview;
  bool get _autoFit => _overview == _camera.targetPose;
  Offset? _pointer;

  DateTime _time = DateTime.now().toUtc();
  DateTime? _start;
  int _speed = 1;
  late final Ticker _ticker;
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_speed == 1) setState(() => _time = DateTime.now().toUtc());
    });
    _ticker = createTicker((elapsed) {
      setState(() => _time = _start!.add(elapsed * _speed));
    });
  }

  void _setSpeed(int speed) {
    _ticker.stop();
    setState(() {
      _speed = speed;
      if (speed == 1) _time = DateTime.now().toUtc();
      if (speed > 1) {
        _start = _time;
        _ticker.start();
      }
    });
  }

  @override
  void dispose() {
    _clock.cancel();
    _ticker.dispose();
    _camera.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(OrreryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.map.bodies == oldWidget.map.bodies) return;
    final span = _anchor?.span;
    _model = OrreryModel(widget.map);
    _selected = _model.match(_selected?.body);
    _target = _model.match(_target?.body);
    if (_autoFit && span != _anchor?.span) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _autoFit) _fit(null, preserveSelection: true);
      });
    }
  }

  void _fit(
    OrreryNode? target, {
    bool animate = true,
    bool ownOrbit = false,
    bool preserveSelection = false,
  }) {
    final old = _anchor;
    _target = target;
    _ownOrbit = ownOrbit;
    if (!preserveSelection) _selected = target;
    final anchor = _anchor;
    if (old != null && anchor != null && old != anchor) {
      if (old.frame == anchor.frame) {
        final locations = old.frame.positions(_time);
        _camera.focus = _camera.focus + locations[old]! - locations[anchor]!;
      } else {
        animate = false;
      }
    }
    final radius = target == null
        ? anchor?.span ?? 0
        : target == anchor
        ? target.focusSpan
        : target.orbitSpan;
    _camera.fitSphere(
      orbitOrigin,
      radius > 0
          ? radius
          : math.max(1, anchor?.body.physicalRadiusKm ?? 100000) * 5.0,
      _size,
      azimuth: target == null ? -.32 : _camera.pose.azimuth,
      elevation: target == null ? .74 : _camera.elevation,
      animate: animate && MediaQuery.maybeDisableAnimationsOf(context) != true,
    );
    _overview = target == null ? _camera.targetPose : null;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      if (size.isEmpty) return const SizedBox.shrink();
      if (_size.isEmpty) {
        _size = size;
        _fit(null, animate: false);
      } else if (_size != size) {
        _size = size;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _autoFit) {
            _fit(null, animate: false, preserveSelection: true);
          }
        });
      }
      final anchor = _anchor;
      final km = anchor?.body.physicalRadiusKm;
      _camera.minimumDistance = km != null && km.isFinite && km > 0
          ? km * 1.25
          : null;
      final frame = anchor?.frame;
      final positions = frame?.positions(_time) ?? {};
      if (anchor != null && anchor != frame) {
        final center = positions[anchor]!;
        positions.updateAll((_, p) => p - center);
      }
      final scene = OrreryScene(
        _camera.view(size),
        widget.map.name,
        positions,
        _selected,
        _pointer,
      );
      final partial = _model.bodies.any((n) => !positions.containsKey(n));
      final local = frame?.parent != null || _model.roots.length > 1;
      final empty = frame == null || frame.span == 0;
      final note = [
        tr(
          'Positions are estimated from scan times and orbital elements. Bodies are shown to scale above a minimum size when their radius is known.',
        ),
        tr(
          'Double-click a body or barycentre to follow it, or an orbit to frame it.',
        ),
        if (partial)
          tr(
            'Dashed orbits have no known position. Missing node angles use 0°.',
          ),
      ].join('\n');
      return ColoredBox(
        color: const Color(0xFF05090D),
        child: Stack(
          fit: StackFit.expand,
          children: [
            GalaxyNavigation(
              camera: _camera,
              rotateOnTouch: true,
              overStar: scene.hovered != null,
              onChanged: () => setState(() {}),
              onHome: () => _fit(null),
              onHover: (point) {
                _pointer = point;
                final hit = point == null ? null : scene.pick(point);
                if (scene.hovered != hit) setState(() {});
              },
              onClear: () => setState(() => _selected = null),
              onSelect: (point, center, _) {
                final hit = scene.pick(point);
                if (center && hit != null) {
                  _fit(hit.node, ownOrbit: hit.orbit);
                } else {
                  setState(() => _selected = hit?.node);
                }
              },
              child: CustomPaint(painter: scene),
            ),
            if (empty)
              IgnorePointer(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 116),
                    child: Text(
                      tr('Scan bodies to reveal their orbits.'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            Positioned(left: 4, right: 4, top: 4, child: _header()),
            if (_selected case final node?)
              Positioned(left: 12, bottom: 56, child: _details(node)),
            Positioned(
              left: 8,
              right: 8,
              bottom: 4,
              child: _footer(note, partial, local),
            ),
          ],
        ),
      );
    },
  );

  Widget _header() => Row(
    children: [
      IconButton(
        tooltip: tr('System Map'),
        onPressed: widget.onBack,
        icon: const Icon(Icons.arrow_back),
      ),
      Expanded(
        child: Text(
          widget.map.name,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: EdnaTheme.orange,
            fontWeight: FontWeight.bold,
            fontSize: EdnaTheme.fontLarge,
          ),
        ),
      ),
      PopupMenuButton<SystemBody>(
        tooltip: tr('Focus on a body'),
        enabled: _model.bodies.isNotEmpty,
        icon: const Icon(Icons.travel_explore),
        onSelected: (body) => _fit(_model.match(body)),
        itemBuilder: (context) => [
          for (final node in _model.bodies.followedBy(_model.barycentres))
            PopupMenuItem(
              value: node.body,
              height: 38,
              child: Row(
                children: [
                  if (node.isBarycentre)
                    const Icon(Icons.adjust, size: 27)
                  else
                    BodyGlyph(
                      kind: node.body.kind,
                      subType: node.body.subType,
                      rings: node.body.rings,
                      size: 27,
                    ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(orreryName(node))),
                ],
              ),
            ),
        ],
      ),
      IconButton(
        icon: const Icon(Icons.layers_outlined),
        tooltip: tr('View from above'),
        onPressed: () =>
            _camera.lookDown(animate: !MediaQuery.disableAnimationsOf(context)),
      ),
      IconButton(
        icon: const Icon(Icons.center_focus_strong),
        tooltip: tr('Fit system'),
        onPressed: () => _fit(null),
      ),
    ],
  );

  Widget _details(OrreryNode node) {
    final body = node.body;
    final canShowOrbit = node.orbit != null;
    final survey = widget.surveyBodies
        .where(
          (s) => (body.id != null && s.id == body.id) || s.name == body.name,
        )
        .firstOrNull;
    final title = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (node.isBarycentre)
            const Icon(Icons.adjust, size: 18)
          else
            Icon(
              Icons.info_outline,
              size: 18,
              semanticLabel: tr('Body details'),
            ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.max(1, _size.width - (canShowOrbit ? 220 : 172)),
            ),
            child: Text(orreryName(node), overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
    return Material(
      color: EdnaTheme.panelBg,
      shape: EdnaTheme.panelShape(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (node.isBarycentre)
            title
          else
            BodyDetails(
              body: body,
              name: body.name,
              survey: survey,
              child: title,
            ),
          if (canShowOrbit)
            IconButton(
              tooltip: tr('Show orbit'),
              onPressed: () => _fit(node, ownOrbit: true),
              icon: const Icon(Icons.track_changes, size: 18),
            ),
          IconButton(
            tooltip: tr('Focus on a body'),
            onPressed: () => _fit(node),
            icon: const Icon(Icons.my_location, size: 18),
          ),
          IconButton(
            tooltip: tr('Close'),
            onPressed: () => setState(() => _selected = null),
            icon: const Icon(Icons.close, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _footer(String note, bool partial, bool local) {
    final speeds = {
      0: tr('Paused'),
      1: tr('Real time'),
      3600: tr('1 hour per second'),
      86400: tr('1 day per second'),
      2592000: tr('30 days per second'),
    };
    final status = local
        ? tr('Local view')
        : partial
        ? tr('Orbit data incomplete')
        : null;
    return Row(
      children: [
        PopupMenuButton<int>(
          tooltip: tr('Time scale'),
          initialValue: _speed,
          onSelected: _setSpeed,
          itemBuilder: (context) => [
            for (final entry in speeds.entries)
              PopupMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _speed == 0
                      ? Icons.pause
                      : _speed == 1
                      ? Icons.schedule
                      : Icons.fast_forward,
                  color: EdnaTheme.orange,
                  size: 21,
                ),
                if (_size.width > 530) ...[
                  const SizedBox(width: 6),
                  Text(
                    speeds[_speed]!,
                    style: TextStyle(color: EdnaTheme.orange),
                  ),
                ],
                const Icon(Icons.arrow_drop_down, size: 18),
              ],
            ),
          ),
        ),
        if (_speed != 1)
          IconButton(
            tooltip: tr('Return to real time'),
            onPressed: () => _setSpeed(1),
            icon: const Icon(Icons.restore, size: 19),
          ),
        Expanded(
          child: FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text(
              formatDateTime(_time, seconds: true),
              style: const TextStyle(
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        Tooltip(
          message: note,
          triggerMode: TooltipTriggerMode.tap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_size.width > 725 && status != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(status),
                  ),
                Icon(
                  status == null ? Icons.info_outline : Icons.warning_amber,
                  color: status == null
                      ? EdnaTheme.textMediumEmphasis
                      : EdnaTheme.warn,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
