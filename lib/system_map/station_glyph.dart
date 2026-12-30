import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/system_map/surface_position.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/body_details.dart'
    show FacilityContextMenu, MapCarrier, BodyDetailsOverlay;
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/icarus_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Navigation symbols for the installations list.
class StationGlyph extends StatelessWidget {
  const StationGlyph(
    this.station, {
    super.key,
    required this.size,
    this.tint,
    this.demolition = false,
  }) : site = null;
  const StationGlyph.site(
    this.site, {
    super.key,
    required this.size,
    this.tint,
    this.demolition = false,
  }) : station = null;

  final SystemStation? station;
  final ConstructionDepot? site;
  static const normal = Color(0xffaaaaaa);
  static const plannedOpacity = .5;
  final Color? tint;
  final double size;
  final bool demolition;

  IconData get _icon => switch (station?.resolvedType ?? site?.plan.type) {
    null when site != null => Icons.construction,
    'Dodec' => IcarusIcons.dodecStarport,
    'Orbis' => IcarusIcons.orbisStarport,
    'Coriolis' => IcarusIcons.coriolisStarport,
    'Ocellus' ||
    'Bernal' ||
    'StationBernalSphere' => IcarusIcons.ocellusStarport,
    'AsteroidBase' => IcarusIcons.asteroidBase,
    'Outpost' => IcarusIcons.outpost,
    'CraterPort' => IcarusIcons.planetaryPortLarge,
    'CraterOutpost' => IcarusIcons.planetaryPort,
    'OnFootSettlement'
        when (station?.large ?? 0) > 0 ||
            (station?.planId != null &&
                station?.subtype?.endsWith(' • Large') == true) ||
            site?.plan.subtype?.endsWith(' • Large') == true =>
      IcarusIcons.planetaryPort,
    'OnFootSettlement' || 'Hub' => IcarusIcons.settlement,
    _ =>
      station?.surface == true ? IcarusIcons.settlement : IcarusIcons.location,
  };

  @override
  Widget build(BuildContext context) {
    final glyph = _glyph(context);
    if (!demolition && site?.paused != true && station?.paused != true) {
      return glyph;
    }
    return CustomPaint(
      foregroundPainter: _FacilityBadge(demolition),
      child: glyph,
    );
  }

  Widget _glyph(BuildContext context) {
    final color = tint ?? normal;
    final type = station?.resolvedType ?? site?.plan.type;
    if (type == null && site != null) {
      return Icon(Icons.construction, size: size, color: color);
    }
    if (type == 'Installation') {
      return CustomPaint(
        size: Size.square(size),
        painter: _InstallationPainter(color, IconTheme.of(context).shadows),
      );
    }
    return centeredIcon(_icon, size, color);
  }

  static Widget centeredIcon(IconData icon, double size, Color color) {
    // IcarusTerminal uses a 1232-unit advance on a 1000-unit em.
    // Let Flutter centre the entire character inside our square slot.
    final width = size * 1.232;
    return SizedBox.square(
      dimension: size,
      child: OverflowBox(
        minWidth: width,
        maxWidth: width,
        child: Icon(icon, size: size, color: color),
      ),
    );
  }
}

class _FacilityBadge extends CustomPainter {
  const _FacilityBadge(this.demolition);
  final bool demolition;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide * .32;
    final center = size.bottomRight(Offset.zero) - Offset(radius, radius);
    canvas.drawCircle(center, radius, Paint()..color = Colors.black);
    if (demolition) {
      final pen = Paint()
        ..color = EdnaTheme.danger
        ..strokeWidth = radius * .4;
      for (final dx in [-.5, .5]) {
        final diagonal = Offset(dx * radius, radius * .5);
        canvas.drawLine(center - diagonal, center + diagonal, pen);
      }
      return;
    }
    final pen = Paint()..color = EdnaTheme.orange;
    for (final dx in [-.3, .3]) {
      canvas.drawRect(
        Rect.fromCenter(
          center: center.translate(dx * radius, 0),
          width: radius * .36,
          height: radius * 1.16,
        ),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_FacilityBadge oldDelegate) =>
      oldDelegate.demolition != demolition;
}

/// The orbital installation in the navigation panel has four identical
/// solar arrays around a hollow diamond.
class _InstallationPainter extends CustomPainter {
  const _InstallationPainter(this.color, this.shadows);
  final List<Shadow>? shadows;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (final shadow in shadows ?? const <Shadow>[]) {
      canvas.save();
      canvas.translate(shadow.offset.dx, shadow.offset.dy);
      _draw(canvas, size, shadow.color);
      canvas.restore();
    }
    _draw(canvas, size, color);
  }

  void _draw(Canvas canvas, Size size, Color color) {
    final scale = size.shortestSide / 40;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.rotate(math.pi / 4);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRect(const Rect.fromLTRB(-7, -7, 7, 7), paint);
    paint.style = PaintingStyle.fill;
    for (var i = 0; i < 4; i++) {
      canvas.drawRect(const Rect.fromLTRB(-1.5, 7, 1.5, 13), paint);
      canvas.drawRect(const Rect.fromLTRB(-4.5, 12, 4.5, 21), paint);
      canvas.rotate(math.pi / 2);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_InstallationPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.shadows != shadows;
}

/// The catalogue and its diagram share the system key, even without an address.
class FacilityDrag {
  const FacilityDrag(
    this.system, {
    this.station,
    this.site,
    this.demolition = false,
  }) : assert((station == null) != (site == null));

  final Key? system;
  final bool demolition;
  final SystemStation? station;
  final ConstructionDepot? site;
  int get marketId => station?.marketId ?? site!.marketId;
  int? get parentId => station?.parentId ?? site?.parentId;
  bool get surface => station?.surface ?? site!.surface;

  Map<int, List<FacilityMarker>> previewOrbits(
    Map<int, List<FacilityMarker>> current,
    int parent,
  ) {
    final old = parentId;
    return {
      ...current,
      ?old: [
        for (final m in current[old] ?? const <FacilityMarker>[])
          if (m.marketId == marketId)
            FacilityMarker.preview(this, EdnaTheme.danger)
          else
            m,
      ],
      parent: [...?current[parent], FacilityMarker.preview(this, EdnaTheme.ok)],
    };
  }
}

/// Shared selection and hover with the catalogue. The broken rim marks a
/// depot, independently of how much of its eventual layout is known.
class FacilityMarker extends StatefulWidget {
  final ({
    SurfaceSpot spot,
    Color color,
    String name,
    VoidCallback focus,
    bool saved,
  })?
  pin;
  const FacilityMarker({
    this.pin,
    super.key,
    this.station,
    this.site,
    this.carrier,
    required this.onTap,
    required this.onHover,
    required this.selected,
    required this.hovered,
    this.linkReceiver = false,
    this.demolition = false,
  }) : preview = null;

  FacilityMarker.preview(FacilityDrag drag, Color color)
    : pin = null,
      carrier = null,
      station = drag.station,
      demolition = drag.demolition,
      site = drag.site,
      preview = color,
      onTap = null,
      onHover = null,
      linkReceiver = false,
      selected = false,
      hovered = false;

  final SystemStation? station;
  final ConstructionDepot? site;
  final MapCarrier? carrier;
  final Color? preview;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onHover;
  final bool selected, hovered;
  final bool linkReceiver;
  final bool demolition;
  int get marketId => carrier?.marketId ?? station?.marketId ?? site!.marketId;
  int? get parentId =>
      pin?.spot.body.id ??
      station?.parentId ??
      site?.parentId ??
      carrier?.parentId;
  num get latitude =>
      pin?.spot.latitude ?? station?.latitude ?? site!.position!.latitude;
  num get longitude =>
      pin?.spot.longitude ?? station?.longitude ?? site!.position!.longitude;
  static const extent = 28.0;
  static const iconSize = 18.0;
  static const _frameRadius = (iconSize - 1) / 2;
  static const lineColor = Color(0xff898989);

  bool get _planetaryPort => station?.group == StationGroup.ports;
  double get surfaceExtent => site != null
      ? extent
      : _planetaryPort
      ? 32
      : 24;
  bool get _outpost => station?.group == StationGroup.outposts;
  double get connectorRadius => _outpost ? _frameRadius : iconSize / 2 + 2;

  int get _tier => portTier(station?.resolvedType ?? site?.plan.type) ?? 0;
  String get _name => (station?.name ?? site?.siteName ?? '').toLowerCase();

  /// The receiver belongs to its current body only. A planned port can
  /// occupy a slot by size, but cannot take over a completed port's links.
  static List<FacilityMarker> orbitOrder(
    List<FacilityMarker> markers,
    int? parent,
  ) {
    if (markers.length < 2) return markers;
    final ordered = markers.toList();
    final highest = ordered
        .where((m) => m.station != null && m.station!.planId == null)
        .map((m) => m._tier)
        .fold(0, math.max);
    bool receiver(FacilityMarker m) =>
        m.linkReceiver && m.station?.parentId == parent && m._tier == highest;
    ordered.sort((a, b) {
      if (receiver(a) != receiver(b)) return receiver(a) ? -1 : 1;
      final byTier = b._tier.compareTo(a._tier);
      if (byTier != 0) return byTier;
      final byName = a._name.compareTo(b._name);
      return byName != 0 ? byName : a.marketId.compareTo(b.marketId);
    });
    return ordered;
  }

  @override
  State<FacilityMarker> createState() => _FacilityMarkerState();

  // Cache by appearance, never by position, station name or frame.
  Object get spriteKey => (
    pin?.color,
    station?.resolvedType,
    site?.plan.type,
    site != null,
    site?.paused == true || station?.paused == true,
    demolition,
    hovered && !selected,
    selected,
    _spriteIcon,
  );
  IconData get _spriteIcon => pin != null
      ? (pin!.saved ? Icons.bookmark : Icons.location_on)
      : carrier != null
      ? IcarusIcons.fleetCarrier
      : station != null
      ? StationGlyph(station, size: iconSize)._icon
      : StationGlyph.site(site, size: iconSize)._icon;

  /// Transparent artwork for a depth-tested orbital billboard.
  Future<ui.Image> spriteImage() async {
    const pixels = 192;
    final recorder = ui.PictureRecorder();
    final ground = pin != null || station?.surface == true;
    final span = ground ? surfaceExtent : extent;
    final canvas = Canvas(recorder)..scale(pixels / span);
    final size = Size.square(span);
    final tint = _planetaryPort ? EdnaTheme.orange : const Color(0xff74e4e6);
    final color =
        pin?.color ??
        (hovered || selected
            ? Colors.white
            : ground
            ? tint
            : StationGlyph.normal);
    if (pin != null) {
      if (selected) BodyBrackets(Colors.white).paint(canvas, size);
    } else if (ground) {
      final rim = selected ? Colors.white : tint;
      if (_planetaryPort) {
        canvas.drawCircle(
          size.center(Offset.zero),
          span / 2 - .7,
          Paint()
            ..color = rim
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      } else {
        BodyBrackets(rim).paint(canvas, size);
      }
    } else {
      _MarkerRim(
        construction: site != null,
        outpost: _outpost,
      ).paint(canvas, size);
      if (selected || hovered) {
        final side =
            iconSize + 2 * BodyBrackets.paddingFor(iconSize, clearance: true);
        canvas.save();
        canvas.translate((span - side) / 2, (span - side) / 2);
        BodyBrackets(
          selected ? EdnaTheme.orange : Colors.white,
        ).paint(canvas, Size.square(side));
        canvas.restore();
      }
    }
    final side = site != null
        ? 12.0
        : _outpost
        ? 14.0
        : _planetaryPort
        ? 21.0
        : iconSize;
    const shadows = [
      Shadow(offset: Offset(.45, 0)),
      Shadow(offset: Offset(-.45, 0)),
      Shadow(offset: Offset(0, .45)),
      Shadow(offset: Offset(0, -.45)),
    ];
    canvas.save();
    if ((station?.resolvedType ?? site?.plan.type) == 'Installation') {
      canvas.translate((extent - side) / 2, (extent - side) / 2);
      _InstallationPainter(color, shadows).paint(canvas, Size.square(side));
    } else {
      final icon = _spriteIcon;
      final painter = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: side,
            height: 1,
            color: color,
            shadows: shadows,
          ),
        ),
      )..layout();
      painter.paint(
        canvas,
        Offset((span - painter.width) / 2, (span - painter.height) / 2),
      );
      painter.dispose();
    }
    canvas.restore();
    if (demolition || site?.paused == true || station?.paused == true) {
      canvas.translate((span - side) / 2, (span - side) / 2);
      _FacilityBadge(demolition).paint(canvas, Size.square(side));
    }
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(pixels, pixels);
    } finally {
      picture.dispose();
    }
  }

  /// Four sharp offsets trace the glyph while leaving its openings clear.
  Widget inOrbit(double side) {
    final pixel = extent / side;
    return FittedBox(
      child: SizedBox.square(
        dimension: extent,
        child: IconTheme.merge(
          data: IconThemeData(
            shadows: [
              for (final offset in [
                Offset(pixel, 0),
                Offset(-pixel, 0),
                Offset(0, pixel),
                Offset(0, -pixel),
              ])
                Shadow(offset: offset, color: Colors.black),
            ],
          ),
          child: this,
        ),
      ),
    );
  }

  Widget _surfaceSymbol() {
    final port = _planetaryPort;
    final color = port ? EdnaTheme.orange : const Color(0xff74e4e6);
    final rim = selected ? Colors.white : color;
    return FittedBox(
      child: SizedBox.square(
        dimension: surfaceExtent,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: port ? BoxShape.circle : BoxShape.rectangle,
            border: port ? Border.all(color: rim, width: 1.4) : null,
            boxShadow: const [
              BoxShadow(
                color: Color(0xb3000000),
                blurRadius: 6,
                spreadRadius: 1.5,
              ),
            ],
          ),
          child: CustomPaint(
            foregroundPainter: port ? null : BodyBrackets(rim),
            child: Center(
              child: StationGlyph(
                station,
                size: port ? 21 : iconSize,
                demolition: demolition,
                tint: hovered || selected ? Colors.white : color,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _symbol() {
    if (station?.surface == true && preview == null) return _surfaceSymbol();
    final color =
        preview ?? (hovered || selected ? Colors.white : StationGlyph.normal);
    final frame =
        iconSize + 2 * BodyBrackets.paddingFor(iconSize, clearance: true);
    return CustomPaint(
      painter: _MarkerRim(construction: site != null, outpost: _outpost),
      child: Center(
        child: SizedBox.square(
          dimension: frame,
          child: CustomPaint(
            foregroundPainter: selected || hovered
                ? BodyBrackets(selected ? EdnaTheme.orange : Colors.white)
                : null,
            child: Center(
              child: carrier != null
                  ? StationGlyph.centeredIcon(
                      IcarusIcons.fleetCarrier,
                      iconSize,
                      color,
                    )
                  : station != null
                  ? StationGlyph(
                      station,
                      size: _outpost ? 14 : iconSize,
                      demolition: demolition,
                      tint: color,
                    )
                  : StationGlyph.site(
                      site,
                      size: 12,
                      tint: color,
                      demolition: demolition,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FacilityMarkerState extends State<FacilityMarker> {
  bool _inside = false;

  void _hover(bool inside) {
    _inside = inside;
    widget.onHover!(inside);
  }

  @override
  void dispose() {
    // Zoom and occlusion can remove a marker without a mouse exit.
    if (_inside) {
      final callback = widget.onHover;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => callback?.call(false),
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.pin case final pin?) {
      void open(Offset point) =>
          BodyDetailsOverlay.showSpotMenu(context, point, pin.spot);
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onDoubleTap: pin.focus,
          onSecondaryTapUp: (e) => open(e.globalPosition),
          onLongPressStart: (e) => open(e.globalPosition),
          child: CustomPaint(
            foregroundPainter: widget.selected
                ? BodyBrackets(Colors.white)
                : null,
            child: Center(
              child: Icon(
                widget._spriteIcon,
                color: pin.color,
                size: FacilityMarker.iconSize,
                semanticLabel: pin.name,
                shadows: const [Shadow(blurRadius: 3)],
              ),
            ),
          ),
        ),
      );
    }
    final symbol = widget._symbol();
    if (widget.preview != null) return IgnorePointer(child: symbol);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _hover(true),
      onExit: (_) => _hover(false),
      child: FacilityContextMenu(
        carrier: widget.carrier,
        station: widget.station,
        site: widget.site,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Semantics(
            label:
                widget.station?.name ??
                widget.site?.siteName ??
                widget.carrier?.name,
            selected: widget.selected,
            button: true,
            child: widget.station?.planId != null
                ? Opacity(opacity: StationGlyph.plannedOpacity, child: symbol)
                : symbol,
          ),
        ),
      ),
    );
  }
}

class _MarkerRim extends CustomPainter {
  const _MarkerRim({required this.construction, required this.outpost});
  final bool construction, outpost;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final pen = Paint()..style = PaintingStyle.stroke;
    if (construction) {
      pen
        ..color = const Color(0xff86502c)
        ..strokeWidth = 1.1;
      final rim = Rect.fromCircle(
        center: rect.center,
        radius: (FacilityMarker.iconSize - pen.strokeWidth) / 2,
      );
      for (var i = 0; i < 10; i++) {
        canvas.drawArc(rim, i * math.pi / 5, .46, false, pen);
      }
    } else if (outpost) {
      pen
        ..color = FacilityMarker.lineColor
        ..strokeWidth = 1;
      canvas.drawRect(
        Rect.fromCircle(
          center: rect.center,
          radius: FacilityMarker._frameRadius,
        ),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_MarkerRim oldDelegate) =>
      oldDelegate.outpost != outpost ||
      oldDelegate.construction != construction;
}
