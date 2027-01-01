part of 'orrery_scene.dart';

const _vertex = [('vertex', 4)];
const _globe = Program(
  'Globe',
  _vertex,
  cullBackFaces: true,
  vertex: 'Mesh',
  depth: DepthTest.write,
  blend: Compositing.opaque,
  fragmentBlock: 'GlobeInfo',
);
const _jet = Program(
  'Jet',
  _vertex,
  vertex: 'Mesh',
  depth: DepthTest.read,
  blend: Compositing.screen,
  fragmentBlock: 'JetInfo',
);
const _accretion = Program(
  'Accretion',
  _vertex,
  vertex: 'Mesh',
  depth: DepthTest.read,
  fragmentBlock: 'DiscInfo',
);
const _band = Program(
  'Band',
  _vertex,
  vertex: 'Mesh',
  depth: DepthTest.read,
  fragmentBlock: 'BandInfo',
);
const _track = Program(
  'Track',
  _vertex,
  vertex: 'Mesh',
  depth: DepthTest.read,
  fragmentBlock: 'TrackInfo',
);
const _sprite = Program(
  'Sprite',
  _vertex,
  vertex: 'Mesh',
  depth: DepthTest.read,
  fragmentBlock: 'SpriteInfo',
  sampler: 'icon',
);

/// Unit triangle strips shared by all bodies at a given level of detail.
Float32List _sphere(int segments) {
  final rings = segments ~/ 2;
  final out = Float32List((2 * (segments + 1) * rings + 2 * (rings - 1)) * 4);
  int k = 0;
  void vertex(int i, int j) {
    final u = 2 * math.pi * i / segments, v = math.pi * (j / rings - .5);
    out[k++] = math.cos(v) * math.cos(u);
    out[k++] = math.sin(v);
    out[k++] = math.cos(v) * math.sin(u);
    k++;
  }

  for (int j = 0; j < rings; j++) {
    // Degenerate triangles join successive latitude strips.
    if (j > 0) vertex(0, j);
    for (int i = 0; i <= segments; i++) {
      vertex(i, j);
      vertex(i, j + 1);
    }
    if (j < rings - 1) vertex(segments, j + 1);
  }
  return out;
}

final class OrreryRenderer {
  OrreryRenderer(this._gpu, this.refresh, this._aa);
  static const _programs = [_globe, _jet, _accretion, _band, _track, _sprite];
  static bool _msaa(OrreryAA aa) => aa == OrreryAA.auto || aa == OrreryAA.msaa;

  static Future<void> prepareDevice(OrreryAA aa) async {
    // The animated transition also uses the canvas shaders.
    bodyProgram;
    jetProgram;
    atmosphereProgram;
    terminatorProgram;
    await MapGpu.prepare('orrery', _programs, msaa: _msaa(aa));
  }

  static Future<OrreryRenderer> create(
    VoidCallback refresh, {
    required OrreryAA aa,
  }) async {
    final gpu = await MapGpu.create('orrery', _programs, msaa: _msaa(aa));
    try {
      final filter = aa != OrreryAA.none && !gpu.multisampled
          ? await ui.FragmentProgram.fromAsset('assets/map_aa.frag')
          : null;
      return OrreryRenderer(gpu, refresh, filter?.fragmentShader());
    } catch (_) {
      gpu.dispose();
      rethrow;
    }
  }

  final MapGpu _gpu;
  final ui.FragmentShader? _aa;
  final VoidCallback refresh;
  final _quad = Float32List.fromList([
    -.5,
    0,
    -.5,
    0,
    .5,
    0,
    -.5,
    0,
    -.5,
    0,
    .5,
    0,
    .5,
    0,
    .5,
    0,
  ]);
  final _spheres = <int, Float32List>{};
  final _circles = <int, Float32List>{};
  static const _targetKey = 'facilityTarget';
  static const _pinSize = 96.0;

  // The pin has a fixed screen size, including room for its glow.
  static Future<ui.Image> _targetImage() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(2);
    BodyMarkerPainter.drawTarget(
      canvas,
      const Offset(_pinSize / 2, _pinSize * .75),
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(
        (_pinSize * 2).toInt(),
        (_pinSize * 2).toInt(),
      );
    } finally {
      picture.dispose();
    }
  }

  final _textures = <Object, Pixels?>{};
  // Keep shaped text across camera moves. Evict after painting so pending
  // labels never reference a disposed paragraph, even in very large systems.
  final _labels = <(String, TextStyle, double), TextPainter>{};
  void _trimLabels(int limit) {
    while (_labels.length > limit) {
      _labels.remove(_labels.keys.first)!.dispose();
    }
  }

  bool _disposed = false;

  void dispose() {
    _disposed = true;
    _gpu.dispose();
    _aa?.dispose();
    _textures.clear();
    _trimLabels(0);
  }

  void _paint(
    Canvas canvas,
    Size size,
    double ratio,
    void Function(Submit) draw,
  ) {
    final image = _gpu.render(
      (size.width * ratio).round().clamp(1, 16384),
      (size.height * ratio).round().clamp(1, 16384),
      draw,
      depth: true,
    );
    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    if (_aa case final filter?) {
      filter
        ..setFloat(0, src.width)
        ..setFloat(1, src.height)
        ..setImageSampler(0, image);
      canvas.save();
      canvas.scale(size.width / src.width, size.height / src.height);
      canvas.drawRect(src, Paint()..shader = filter);
      canvas.restore();
    } else {
      canvas.drawImageRect(image, src, Offset.zero & size, Paint());
    }
    image.dispose();
  }

  // Both backends copy uniforms during submit. Geometry is retained, but
  // these staging buffers can be reused for every draw on this device.
  final _transform = Float32List(24);
  final _globeData = Float32List(156);
  final _bandData = Float32List(140);
  static final _axisStrip = Float32List.fromList([
    for (final end in [-OrreryScene._axisLength, OrreryScene._axisLength])
      for (final side in [-1.0, 1.0]) ...[end, -1, 0, side],
  ]);
  static final _tradeStrip = Float32List.fromList([
    for (var i = 0; i <= 128; i++)
      for (final side in [-1.0, 1.0]) ...[i / 128, 1, 0, side],
  ]);
  final _trackData = Float32List(8);

  void _mesh(
    Submit submit,
    Program program,
    Float32List vertices,
    vm.Matrix4 model,
    Float32List lens,
    Float32List data, {
    Pixels? texture,
  }) {
    final block = _transform
      ..setAll(0, model.storage)
      ..setAll(16, lens);
    if (program == _track) block[22] = data[5];
    submit(
      program,
      vertices,
      vertices.length ~/ 4,
      block,
      fragment: data,
      texture: texture,
    );
  }

  // Prepare all appearances while the diagram is still fading out. A change
  // of selection must never leave the billboard empty for a frame.
  bool prepare(Iterable<FacilityMarker> markers) {
    void prepareTexture(Object key, Future<ui.Image> Function() image) {
      if (_textures.containsKey(key)) return;
      _textures[key] = null;
      _upload(key, image()).catchError((Object error) {
        debugPrint('Orrery marker: $error');
      });
    }

    if (markers.isNotEmpty) prepareTexture(_targetKey, _targetImage);
    for (final m in markers) {
      if (_textures.containsKey(m.spriteKey)) continue;
      for (final state in const [
        (false, false),
        (true, false),
        (false, true),
      ]) {
        final marker = FacilityMarker(
          pin: m.pin,
          carrier: m.carrier,
          station: m.station,
          site: m.site,
          demolition: m.demolition,
          onTap: null,
          onHover: null,
          selected: state.$1,
          hovered: state.$2,
        );
        prepareTexture(marker.spriteKey, marker.spriteImage);
      }
    }
    return _textures.values.every((t) => t != null);
  }

  Future<void> _upload(Object key, Future<ui.Image> pending) async {
    final image = await pending;
    try {
      if (_disposed) return;
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final texture = (
        width: image.width,
        height: image.height,
        pixels: Uint8List.sublistView(bytes!),
      );
      if (_disposed) return;
      _textures[key] = texture;
      if (!_textures.containsValue(null)) refresh();
    } finally {
      image.dispose();
    }
  }

  void _marker(
    Submit submit,
    Float32List lens,
    Pixels texture,
    double opacity,
    vm.Vector3 center,
    double size,
    vm.Vector3? normal,
  ) {
    // A unit XZ plane rotated to face the camera. Its depth is the actual
    // station depth, including when its centre is behind the planet.
    final model = vm.Matrix4.translation(center);
    // Surface decals lie on the tangent plane. Lift by a small fraction
    // of a pixel to avoid coplanar depth samples at the point of contact.
    if (normal != null) {
      model.translateByVector3(normal * (size * .001));
      model.setRotation(
        vm.Quaternion.fromTwoVectors(
          vm.Vector3(0, 0, 1),
          normal,
        ).asRotationMatrix(),
      );
    }
    model
      ..rotateX(math.pi / 2)
      ..scaleByDouble(size, size, size, 1);

    _mesh(
      submit,
      _sprite,
      _quad,
      model,
      lens,
      Float32List.fromList([1, 1, 1, opacity]),
      texture: texture,
    );
  }

  Float32List _geometry(double radius) {
    final segments = radius < 20
        ? 24
        : radius < 100
        ? 64
        : radius < 450
        ? 128
        : 256;
    return _spheres.putIfAbsent(segments, () => _sphere(segments));
  }

  double _opacity(bool preview, bool dimmed) => preview
      ? edsmPreviewOpacity
      : dimmed
      ? .6
      : 1;

  Float32List _surface(
    SystemBody body,
    double pixels,
    DateTime? now,
    double phase,
    int lights,
    double opacity,
  ) {
    final surface = bodySurface(body.kind, body.subType, body);
    final color = surface.color;

    final count = math.min(lights, 32);
    final data = _globeData
      ..fillRange(16, 28, 0)
      ..setAll(0, [
        color.r,
        color.g,
        color.b,
        opacity,
        0,
        0,
        -rotationAngle(body.rotationPeriodDays, now),
        0,
        surface.seed,
        surface.kind.index.toDouble(),
        surface.polarCap,
        surface.lavaExposure,
        phase,
        stellarDetail(pixels),
        count.toDouble(),
        count == 0 ? 0 : .7 / count,
      ]);

    return data;
  }

  // One strip for both open cones. Repeated apex vertices join the two
  // fans. The third column is the vector from the centre to the axial tip.
  static final _cones = Float32List.fromList([
    for (final pole in [-1.0, 1.0]) ...[
      0,
      0,
      0,
      0,
      for (var i = 0; i <= 48; i++) ...[
        math.cos(i * math.pi / 24),
        math.sin(i * math.pi / 24),
        pole,
        0,
        0,
        0,
        0,
        0,
      ],
    ],
  ]);

  void _jets(
    Submit submit,
    Float32List lens,
    SystemBody body,
    StellarJets jet,
    vm.Matrix4 model,
    double width,
    DateTime? now,
    double opacity, [
    double azimuth = 0,
  ]) {
    _mesh(
      submit,
      _jet,
      _cones,
      model,
      lens,
      Float32List.fromList([
        jet.phase(now) + (jet is Pulsar ? azimuth : 0),
        jet is Pulsar ? jet.activity : 0,
        bodySurface(body.kind, body.subType, body).seed,
        opacity,
        width,
        0,
        jet is WhiteDwarfJets ? 1 : 0,
        0,
      ]),
    );
  }

  // The lens is an image in the observer's plane. Its two axes follow
  // the projected silhouette, with depth tested against the opaque globes.
  void _drawAccretion(
    Submit submit,
    Float32List lens,
    SystemBody body,
    vm.Vector3 center,
    double radius,
    double pixelRatio,
    SurfaceView orientation,
    double phase,
    double opacity, {
    OrreryDisc? disc,
  }) {
    final side = 2 * accretionExtent * radius;
    final x = disc?.projectOffset(Offset(side, 0)) ?? Offset(side, 0);
    final y = disc?.projectOffset(Offset(0, side)) ?? Offset(0, side);
    final model = vm.Matrix4(
      x.dx,
      -x.dy,
      0,
      0,
      0,
      0,
      1,
      0,
      y.dx,
      -y.dy,
      0,
      0,
      center.x,
      center.y,
      center.z,
      1,
    );
    final surface = bodySurface(body.kind, body.subType, body);
    _mesh(
      submit,
      _accretion,
      _quad,
      model,
      lens,
      Float32List.fromList([
        orientation.roll,
        orientation.latitude,
        phase,
        surface.seed,
        2 * accretionExtent,
        (disc?.radius ?? radius) * pixelRatio,
        opacity,
        orientation.longitude,
      ]),
    );
  }

  /// Orthographic pass for the entire diagram, clipped to one viewport.
  /// Labels, landing arcs, ring glyphs and hit targets remain Flutter widgets.
  void diagram(
    Canvas canvas,
    Size size,
    double ratio,
    Iterable<
      ({
        SystemBody body,
        Offset center,
        double radius,
        bool dimmed,
        DateTime? time,
      })
    >
    entries, {
    bool showSurveyProgress = false,
  }) {
    if (size.isEmpty) return;
    final lens = Float32List.fromList([
      2 / size.width,
      2 / size.height,
      -1,
      1,
      size.width,
      size.height,
      0,
      1,
    ]);
    for (final e in entries) {
      if (e.body.hasSurfaceAtmosphere &&
          e.radius > 0 &&
          (Offset.zero & size)
              .inflate(e.radius * BodyGlyph.atmosphereScale)
              .contains(e.center)) {
        BodyGlyph.paintSky(
          canvas,
          e.center,
          e.radius,
          opacity: _opacity(showSurveyProgress && e.body.edsmOnly, e.dimmed),
        );
      }
    }
    _paint(canvas, size, ratio, (submit) {
      for (final e in entries) {
        final jet = StellarJets.of(e.body);
        final r = jet == null ? e.radius : e.radius * jet.coreScale;
        final extentPx = e.body.isBlackHole
            ? r * accretionExtent * diagramShadowScale
            : e.radius * (jet?.diagramReach ?? 1);
        if (r <= 0 ||
            !(Offset.zero & size).inflate(extentPx).contains(e.center)) {
          continue;
        }
        final phase =
            (e.time?.microsecondsSinceEpoch ?? 0) %
            Duration.microsecondsPerMinute *
            (2 * math.pi / Duration.microsecondsPerMinute);
        final opacity = _opacity(
          showSurveyProgress && e.body.edsmOnly,
          e.dimmed,
        );
        if (e.body.isBlackHole) {
          _drawAccretion(
            submit,
            lens,
            e.body,
            vm.Vector3(e.center.dx, -e.center.dy, 0),
            r * diagramShadowScale,
            ratio,
            blackHoleDiagramSurface,
            phase,
            opacity,
          );
          continue;
        }
        if (jet != null) {
          final axis = Offset.fromDirection(StellarJets.diagramAngle, extentPx);
          final model =
              vm.Matrix4.translationValues(e.center.dx, -e.center.dy, 0)
                ..setEntry(0, 0, -axis.dy * jet.spread)
                ..setEntry(1, 0, -axis.dx * jet.spread)
                ..setEntry(1, 1, 0)
                ..setEntry(0, 2, axis.dx)
                ..setEntry(1, 2, -axis.dy)
                ..setEntry(2, 2, 0);
          _jets(
            submit,
            lens,
            e.body,
            jet,
            model,
            extentPx * jet.spread * ratio,
            e.time,
            opacity,
          );
        }
        final data = _surface(e.body, r, e.time, phase, 0, opacity)
          ..[5] = diagramSurface.latitude
          ..[7] = e.body.kind == BodyKind.star ? 0 : 1
          ..[16] = 1
          ..[19] = diagramSurface.roll
          ..[21] = -1
          ..[26] = 1;
        // Cover the outer half of the edge pixels as well. The shader
        // recovers the original silhouette in physical pixels.
        final pixels = r * ratio;
        data[27] = pixels;
        final extent = r + 1 / ratio;
        final model = vm.Matrix4.translationValues(e.center.dx, -e.center.dy, 0)
          ..scaleByDouble(extent, extent, 1, 1);
        _mesh(submit, _globe, _geometry(pixels), model, lens, data);
      }
    });
  }

  void render(Canvas canvas, OrreryScene frame, double pixelRatio) {
    final view = frame.view;
    final size = view.size;
    if (size.isEmpty || _disposed) return;
    final focal = frame._focalPixels;
    final m = view.matrix;
    // Subtract the origin and rotate in double precision before narrowing
    // to GPU floats. One unit is the camera focus distance.
    final unit = view.distance;
    OrbitPoint rotate(OrbitPoint p) => (
      x:
          (m[0] * p.x + m[4] * p.y + m[8] * p.z) *
          size.aspectRatio /
          view.focalLength,
      y: (m[1] * p.x + m[5] * p.y + m[9] * p.z) / view.focalLength,
      z: -(m[3] * p.x + m[7] * p.y + m[11] * p.z),
    );
    vm.Vector3 point(OrbitPoint p) {
      final v = rotate(p - view.focus);
      return vm.Vector3(v.x / unit, v.y / unit, v.z / unit - 1);
    }

    // Use a reversed infinite projection. Fitting the near plane to the
    // nearest visible surface preserves precision even on fixed-point depth.
    final markers = frame.facilityMarkers.toList(growable: false);
    double near = .08;
    for (final symbol in frame._symbols) {
      final distance = symbol.depth / unit;
      near = math.min(
        near,
        math.max(1e-6, (distance - frame._radius(symbol) / unit) * .25),
      );
    }
    for (final slot in markers) {
      near = math.min(near, math.max(1e-6, -point(slot.position!).z * .5));
    }
    final lens = Float32List.fromList([
      2 * focal / size.width,
      2 * focal / size.height,
      2 * view.center.dx / size.width - 1,
      1 - 2 * view.center.dy / size.height,
      size.width,
      size.height,
      0,
      -near,
    ]);
    _paint(canvas, size, pixelRatio, (submit) {
      final now = frame.surfaceClock?.value ?? frame.time;
      final plasma = frame.surfaceClock == null ? DateTime.now() : now;
      final phase =
          (plasma?.microsecondsSinceEpoch ?? 0) %
          Duration.microsecondsPerMinute *
          (2 * math.pi / Duration.microsecondsPerMinute);
      // Draw opaque globes near to far so depth rejection skips hidden terrain.
      for (final symbol in frame._symbols.reversed) {
        final node = symbol.node;
        final body = node.body;
        final disc = symbol.disc;
        final position = frame.positions[node]!;
        final center = point(position);
        final radius = frame._radius(symbol);
        final axes = node.equator;
        final suns = symbol.light?.sources ?? const <OrbitPoint>[];
        final data = _surface(
          body,
          disc.radius,
          now,
          phase,
          suns.length,
          _opacity(frame._preview(body), frame.diagram[body]?.dimmed == true),
        );
        final count = math.min(suns.length, 32);
        void direction(int i, OrbitPoint p) {
          final v = rotate(p);
          data[i] = v.x;
          data[i + 1] = v.y;
          data[i + 2] = v.z;
        }

        // Project the normal directly into the rotating body frame.
        // Longitude zero faces -q and increases towards p.
        direction(16, axes.p);
        direction(20, axes.normal * (-1));
        direction(24, axes.q * (-1));
        if (body.hasSurfaceAtmosphere) {
          data[23] = BodyGlyph.atmosphereOpacity(disc.radius);
        }
        if (body.kind == BodyKind.planet) data[27] = -disc.radius * pixelRatio;
        for (int i = 0; i < count; i++) {
          direction(28 + 4 * i, suns[i]);
        }
        final sphere = _geometry(disc.outerRadius);
        final r = radius / unit;
        _mesh(
          submit,
          _globe,
          sphere,
          vm.Matrix4.translation(center)..scaleByDouble(r, r, r, 1),
          lens,
          data,
        );
      }
      void stroke(
        Float32List strip,
        vm.Matrix4 model,
        Color color,
        double width,
      ) {
        _mesh(
          submit,
          _track,
          strip,
          model,
          lens,
          _trackData
            ..[0] = color.r
            ..[1] = color.g
            ..[2] = color.b
            ..[3] = color.a
            ..[4] = width
            ..[5] = width + 2
            ..[6] = 0,
        );
      }

      // The globe depth test clips the interior and the far pole, even
      // when the near end projects entirely inside the planet's disc.
      for (final symbol in frame._symbols) {
        final axis = frame._axis(symbol);
        if (axis == null) continue;
        final pole = rotate(axis.pole) * (1 / unit);
        final model = vm.Matrix4.translation(point(axis.center))
          ..setEntry(0, 0, pole.x)
          ..setEntry(1, 0, pole.y)
          ..setEntry(2, 0, pole.z);
        stroke(_axisStrip, model, axis.color, OrreryScene._axisWidth);
      }
      // Reuse unit circles. The projection expands the stroke in screen
      // pixels while each vertex keeps its own depth in the orbital plane.
      void track(
        OrbitPoint origin,
        OrbitAxes axes,
        double a,
        double b,
        Color color,
        double width,
      ) {
        final center = point(origin);
        final x = rotate(axes.p) * (a / unit);
        final z = rotate(axes.q) * (b / unit);
        final y = rotate(axes.normal) * (a / unit);
        final model = vm.Matrix4(
          x.x,
          x.y,
          x.z,
          0,
          y.x,
          y.y,
          y.z,
          0,
          z.x,
          z.y,
          z.z,
          0,
          center.x,
          center.y,
          center.z,
          1,
        );

        final segments = a / unit < .1
            ? 96
            : a / unit < 1
            ? 256
            : 512;

        final circle = _circles.putIfAbsent(
          segments,
          () => Float32List.fromList([
            for (int i = 0; i <= segments; i++)
              for (final side in [-1.0, 1.0]) ...[
                math.cos(i * 2 * math.pi / segments),
                0,
                math.sin(i * 2 * math.pi / segments),
                side,
              ],
          ]),
        );
        stroke(circle, model, color, width);
      }

      for (final rings in [
        ...frame._ringsOnly,
        for (final symbol in frame._symbols) ?symbol.rings,
      ]) {
        if (rings.opacity <= 0) continue;
        final body = rings.node.body;
        final center = point(rings.position);
        final axes = rings.node.equator;
        final x = rotate(axes.p), y = rotate(axes.q), up = rotate(axes.normal);

        final suns = rings.light?.sources ?? const <OrbitPoint>[];
        final count = math.min(suns.length, 32);
        for (final ring in body.rings) {
          if (!ring.hasDimensions) continue;
          final outer = ring.outerRadiusKm!;
          final diameter = 2 * outer / unit;

          final model = vm.Matrix4(
            x.x * diameter,
            x.y * diameter,
            x.z * diameter,
            0,
            up.x * diameter,
            up.y * diameter,
            up.z * diameter,
            0,
            y.x * diameter,
            y.y * diameter,
            y.z * diameter,
            0,
            center.x,
            center.y,
            center.z,
            1,
          );
          final colour = ring.isBelt
              ? const Color(0xffb75628)
              : BodyGlyph.ringColour(ring);
          final ratio = (body.physicalRadiusKm ?? 0) / outer;
          final data = _bandData
            ..setAll(0, [
              colour.r,
              colour.g,
              colour.b,
              rings.opacity * (frame._preview(body) ? edsmPreviewOpacity : 1),
              ring.innerRadiusKm! / outer,
              count.toDouble(),
              ratio * ratio,
              count == 0 ? 0 : .7 / count,
              ring.isBelt ? pixelRatio : 0,
            ]);
          for (int i = 0; i < count; i++) {
            data.setAll(12 + 4 * i, [suns[i].dot(axes.p), suns[i].dot(axes.q)]);
          }
          _mesh(submit, _band, _quad, model, lens, data);
        }
        // Draw after all bands so the adjacent fill cannot cover a shared rim.
        for (final ring in body.rings) {
          if (!ring.hasDimensions) continue;
          final selected = frame._highlighted(rings.node)?.name == ring.name;
          if (!selected && !ring.isBelt) continue;
          final hovered = frame._hoveredRing(rings.node)?.name == ring.name;
          final stroke = rings.outlineStyle(selected, hovered);
          final color = frame._preview(body)
              ? stroke.color.withValues(
                  alpha: stroke.color.a * edsmPreviewOpacity,
                )
              : stroke.color;
          for (final radius in [ring.innerRadiusKm!, ring.outerRadiusKm!]) {
            track(rings.position, axes, radius, radius, color, stroke.width);
          }
        }
      }
      for (final node in frame._orbits) {
        if (!frame._meshOrbit(node)) continue;
        final focus = frame.positions[node.parent];
        if (focus == null) continue;
        final orbit = node.orbit!;
        final pen = frame._orbitPen(node);
        track(
          focus - orbit.p * (orbit.a * orbit.e),
          orbit.axes,
          orbit.a,
          orbit.b,
          pen.color,
          pen.strokeWidth,
        );
      }
      for (final entry in frame._tracks.entries) {
        final node = entry.key;
        final t = entry.value;
        track(
          frame.positions[node]!,
          node.equator,
          t.radius,
          t.radius,
          const Color(0xff8ac9e1).withValues(alpha: .55 * t.opacity),
          OrreryScene.orbitWidth,
        );
      }
      for (final arc in frame.tradeCurves) {
        final center = point(arc.origin);
        final x = rotate(arc.x) * (1 / unit), z = rotate(arc.z) * (1 / unit);
        final model = vm.Matrix4(
          x.x,
          x.y,
          x.z,
          0,
          arc.sweep,
          arc.bow,
          0,
          0,
          z.x,
          z.y,
          z.z,
          0,
          center.x,
          center.y,
          center.z,
          1,
        );
        _mesh(
          submit,
          _track,
          _tradeStrip,
          model,
          lens,
          _trackData
            ..[0] = arc.color.r
            ..[1] = arc.color.g
            ..[2] = arc.color.b
            ..[3] = 1
            ..[4] = arc.width
            ..[5] = arc.width * 5
            ..[6] = arc._span
            ..[7] = (frame.flow?.value ?? 0) - arc._offset,
        );
      }
      for (final (:node, :jet, :position, :pixels, :length) in frame._jets) {
        final axes = node.equator;
        final facing = axes.facing(view.frustum.eye - position);
        final reach = length / unit;
        final model = vm.Matrix4.translation(point(position));
        void column(int index, OrbitPoint direction, double scale) {
          final v = rotate(direction) * scale;
          model
            ..setEntry(0, index, v.x)
            ..setEntry(1, index, v.y)
            ..setEntry(2, index, v.z);
        }

        column(0, facing.x, reach * jet.spread);
        column(1, facing.y, reach * jet.spread);
        column(2, axes.normal, reach);
        final body = node.body;
        final azimuth = math.atan2(facing.x.dot(axes.q), facing.x.dot(axes.p));
        _jets(
          submit,
          lens,
          body,
          jet,
          model,
          pixels * jet.spread * pixelRatio,
          plasma,
          _opacity(frame._preview(body), frame.diagram[body]?.dimmed == true),
          -azimuth,
        );
      }
      // Composite the transparent light after the tracks. The sphere
      // itself wrote depth at the scanned radius in the opaque pass.
      for (final symbol in frame._symbols) {
        final body = symbol.node.body;
        if (!body.isBlackHole) continue;
        final disc = symbol.disc;
        final depth = symbol.depth / unit;
        final scale = depth / focal;
        final offset = (disc.center - view.center) * scale;
        _drawAccretion(
          submit,
          lens,
          body,
          vm.Vector3(offset.dx, -offset.dy, -depth),
          disc.radius * scale,
          pixelRatio,
          frame._surfaceView(symbol.node, disc),
          phase,
          _opacity(frame._preview(body), frame.diagram[body]?.dimmed == true),
          disc: disc,
        );
      }
      for (final slot in markers) {
        // Keep the globe visible even if a marker texture is still pending.
        final texture = _textures[slot.marker.spriteKey];
        if (texture == null) continue;
        final center = point(slot.position!);
        final normal = slot.normal == null ? null : rotate(slot.normal!);
        _marker(
          submit,
          lens,
          texture,
          slot.marker.station?.planId != null
              ? slot.opacity * StationGlyph.plannedOpacity
              : slot.opacity,
          center,
          slot.rect.width * (-center.z) / focal,
          normal == null ? null : vm.Vector3(normal.x, normal.y, normal.z),
        );
        if (normal == null &&
            slot.marker.marketId == frame.markers.facilityId) {
          // Offset only in camera Y. The pin and icon share the depth test.
          final side = _pinSize * (-center.z) / focal;
          _marker(
            submit,
            lens,
            _textures[_targetKey]!,
            slot.opacity,
            vm.Vector3(center.x, center.y + side / 4, center.z),
            side,
            null,
          );
        }
      }
    });
  }
}
