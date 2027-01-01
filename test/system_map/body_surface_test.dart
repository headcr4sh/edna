import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/body_surface.dart';
import 'package:edna/system_map/kepler_orbit.dart';
import 'package:edna/system_map/orrery_light.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter/widgets.dart' show CustomPaint;
import 'package:flutter_test/flutter_test.dart';

void main() {
  BodySurface surface(
    String type, {
    String name = 'Example 1',
    double? temp,
    double? pressure,
    BodyKind kind = BodyKind.planet,
  }) {
    final body = SystemBody(
      id: 1,
      name: name,
      kind: kind,
      subType: type,
      temperatureK: temp,
      pressureAtm: pressure,
    );
    return bodySurface(kind, type, body);
  }

  test('catalogue and journal spellings give the same surface', () {
    expect(surface('Earthlike body'), surface('Earth-like world'));
    expect(
      surface('Sudarsky class III gas giant'),
      surface('Class III gas giant', name: 'EXAMPLE 1'),
    );
    expect(
      surface('Water world').seed,
      isNot(surface('Water world', name: 'Example 2').seed),
    );
  });

  test('distinguishes worlds from giants and hot from cold stars', () {
    expect(
      surface('Gas giant with ammonia based life').kind,
      SurfaceKind.bands,
    );
    expect(surface('Ammonia world').kind, SurfaceKind.cloud);
    expect(
      surface('T Tauri Star', temp: 8162, kind: BodyKind.star).kind,
      SurfaceKind.star,
    );
  });

  test('T Tauri primaries and companions share the same active surfaces', () {
    for (final (kelvin, expected) in [
      (586, SurfaceKind.bandedTauri),
      (1242, SurfaceKind.bandedTauri),
      (1380, SurfaceKind.redTauri),
      (1752, SurfaceKind.redTauri),
      (2368, SurfaceKind.goldTauri),
      (3514, SurfaceKind.goldTauri),
      (4592, SurfaceKind.star),
    ]) {
      final primary = SystemBody.fromScan({
        'BodyName': 'Example',
        'BodyID': 0,
        'DistanceFromArrivalLS': 0,
        'StarType': 'TTS',
        'SurfaceTemperature': kelvin,
      })!;
      final companion = SystemBody.fromEdsm({
        'name': 'Example B 5',
        'type': 'Star',
        'subType': 'T Tauri Star',
        'surfaceTemperature': kelvin,
        'parents': [
          {'Star': 1},
        ],
      })!;
      for (final body in [primary, companion]) {
        expect(bodySurface(body.kind, body.subType, body).kind, expected);
        expect(surfaceIntervalMs(body, 20), 1000);
        expect(surfaceIntervalMs(body, 120), 16);
      }
    }
  });

  test('the complete address and body ID determine the surface seed', () {
    double seed(String address, int id, String name) {
      final body = SystemBody(
        kind: BodyKind.planet,
        subType: 'Water world',
        id: id,
        name: name,
      );
      prepareBodySurfaces(address, [body]);
      return bodySurface(body.kind, body.subType, body).seed;
    }

    const address = '9007199254740992';
    final first = seed(address, 1, 'A');
    expect(seed(address, 1, 'Renamed'), first);
    expect(seed(address, 2, 'A'), isNot(first));
    expect(seed('9007199254740993', 1, 'A'), isNot(first));
  });

  test('a moon reflects its host star when the scan arrives', () {
    const moon = SystemBody(
      id: 4,
      name: 'Example B 1 a',
      kind: BodyKind.planet,
      subType: 'Icy body',
      parents: [BodyParent('Planet', 3), BodyParent('Star', 2)],
    );
    const cool = SystemBody(
      id: 1,
      name: 'Example A',
      kind: BodyKind.star,
      temperatureK: 3200,
    );
    const hot = SystemBody(
      id: 2,
      name: 'Example B',
      kind: BodyKind.star,
      temperatureK: 12000,
    );
    BodySurface material(List<SystemBody> stars) {
      prepareBodySurfaces('123', [moon, ...stars]);
      return bodySurface(moon.kind, moon.subType, moon);
    }

    final unlit = material([]);
    expect(material([cool]), unlit);
    final lit = material([cool, hot]);
    expect(lit.seed, unlit.seed);
    expect(lit.color.b, greaterThan(unlit.color.b));
    expect(lit.color.r, lessThan(unlit.color.r));
    expect(material([hot, cool]), lit);
  });

  test('water worlds distinguish storms, polar ice and thick cloud', () {
    final cold = surface('Water world', pressure: 1, temp: 215);
    expect(cold.kind, SurfaceKind.water);
    expect(cold.polarCap, greaterThan(0));
    expect(surface('Water world', pressure: 1, temp: 252).polarCap, 0);
    expect(surface('Water world', pressure: 6).kind, SurfaceKind.calmWater);
    final giant = surface('Water giant', temp: 160);
    expect(giant.kind, SurfaceKind.bands);
    expect(giant.color.r, greaterThan(giant.color.b));
  });

  test('journal scans select dry ammonia shores and sulphur deposits', () {
    SurfaceKind texture(String type, String air) {
      final body = SystemBody.fromScan({
        'BodyName': 'Example 4',
        'PlanetClass': type,
        'AtmosphereType': air,
        'SurfacePressure': 0,
        'Volcanism': 'major rocky magma',
      })!;
      return bodySurface(body.kind, body.subType, body).kind;
    }

    expect(texture('Ammonia world', 'None'), SurfaceKind.bareAmmonia);
    expect(texture('Rocky body', 'SulphurDioxide'), SurfaceKind.sulphur);
    expect(texture('Rocky body', 'None'), SurfaceKind.rock);
  });

  test('neighbouring moons have distinct terrain and bright ice', () {
    final a = surface('Icy body', name: 'Example 3 a');
    final b = surface('Icy body', name: 'Example 3 b');
    expect((a.seed - b.seed).abs(), greaterThan(1));
    expect(a.kind, SurfaceKind.ice);
    expect([a.color.r, a.color.g, a.color.b], everyElement(greaterThan(.85)));
    expect(surface('Rocky ice world').kind, SurfaceKind.rockyIce);
    expect(surface('Rocky ice body', pressure: 300).kind, SurfaceKind.haze);
  });

  test('rock and ammonia palettes are warm, with softer dense clouds', () {
    for (final type in ['Rocky body', 'Ammonia world']) {
      final color = surface(type).color;
      expect(color.r, greaterThan(color.g));
      expect(color.g, greaterThan(color.b));
    }
    expect(surface('Ammonia world', pressure: 21).kind, SurfaceKind.haze);
  });

  test('exposed lava needs a confirmed non-landable, airless world', () {
    final scan = SystemBody.fromScan({
      'BodyName': 'Example 3',
      'PlanetClass': 'Metal rich body',
      'Landable': false,
      'AtmosphereType': 'None',
      'SurfacePressure': 1,
      'SurfaceTemperature': 1201,
    })!;
    final catalogue = SystemBody.fromEdsm({
      'name': scan.name,
      'type': 'Planet',
      'subType': 'Metal-rich body',
      'isLandable': false,
      'atmosphereType': 'No atmosphere',
      'surfacePressure': .00001,
      'surfaceTemperature': 1201,
    })!;
    final exposed = bodySurface(scan.kind, scan.subType, scan);
    expect(exposed.kind, SurfaceKind.lava);
    expect(exposed.lavaExposure, 1);
    expect(bodySurface(catalogue.kind, catalogue.subType, catalogue), exposed);
    expect(surface('Metal rich body', temp: 1201).kind, SurfaceKind.metal);
  });

  test('hot metal worlds range from solid ground to opaque vapour', () {
    SurfaceKind texture(
      String air,
      double kelvin,
      double atm, {
      bool landable = false,
    }) {
      final body = SystemBody(
        id: 1,
        name: 'Example 1',
        kind: BodyKind.planet,
        subType: 'Metal rich body',
        landable: landable,
        atmosphere: air,
        temperatureK: kelvin,
        pressureAtm: atm,
      );
      return bodySurface(body.kind, body.subType, body).kind;
    }

    expect(texture('None', 1556, 0, landable: true), SurfaceKind.metal);
    expect(texture('SilicateVapour', 1564, .018), SurfaceKind.lava);
    expect(texture('Hot Silicate vapour', 1626, .0997), SurfaceKind.lava);
    expect(texture('MetallicVapour', 5326, 4450000), SurfaceKind.vapour);
    expect(texture('SilicateVapour', 6008, 5194000), SurfaceKind.vapour);
    expect(texture('Water', 1583, 17000), SurfaceKind.vapour);
    expect(texture('Water', 1884, 36256), SurfaceKind.lava);
  });

  testWidgets('the terminator fades continuously across the horizon', (
    tester,
  ) async {
    await tester.runAsync(() async {
      terminatorProgram.value = await ui.FragmentProgram.fromAsset(
        'assets/terminator.frag',
      );
      final camera = OrbitCamera(
        galacticBounds: false,
        pose: (focus: orbitOrigin, azimuth: 0, elevation: 0, distance: 100000),
      );
      final light = OrreryLight.at(
        const SystemBody(id: 1, name: 'Planet', kind: BodyKind.planet),
        orbitOrigin,
        [(x: 1000000.0, y: 0.0, z: 0.0)],
        camera.view(const ui.Size(512, 512)),
        1,
      )!;
      final recorder = ui.PictureRecorder();
      light.paintSurface(ui.Canvas(recorder), const ui.Offset(256, 256), 250);
      final picture = recorder.endRecording();
      final image = await picture.toImage(512, 512);
      final pixels = (await image.toByteData())!;
      int alpha(int x) => pixels.getUint8((256 * 512 + x) * 4 + 3);
      expect(alpha(220), closeTo(179, 1));
      expect(alpha(292), 0);
      for (var x = 221; x <= 292; x++) {
        expect(alpha(x - 1) - alpha(x), inInclusiveRange(0, 7));
      }
      image.dispose();
      picture.dispose();
      camera.dispose();
    });
  });

  testWidgets(
    'Orrery haze fades with altitude and light, without a landing arc',
    (tester) async {
      await tester.runAsync(() async {
        atmosphereProgram.value = await ui.FragmentProgram.fromAsset(
          'assets/atmosphere.frag',
        );
        const body = SystemBody(
          id: 1,
          name: 'Example 1',
          kind: BodyKind.planet,
          landable: true,
          atmosphere: 'Thin methane',
        );
        final recorder = ui.PictureRecorder();
        BodyGlyph.paintAt(
          ui.Canvas(recorder),
          const ui.Offset(128, 128),
          body,
          100 / BodyGlyph.discRadius(body.kind, 1),
          decorationsOnly: true,
          limbLights: const [(x: 1.0, y: 0.0, z: 0.0)],
        );
        final picture = recorder.endRecording();
        final image = await picture.toImage(256, 256);
        final pixels = await image.toByteData();
        int alpha(int x, int y) => pixels!.getUint8((y * 256 + x) * 4 + 3);
        expect(alpha(228, 128), greaterThan(alpha(27, 128)));
        expect(alpha(228, 128), greaterThan(alpha(232, 128)));
        expect(alpha(232, 128), greaterThan(0));
        expect(alpha(249, 128), 0);
        // The former landing arc crossed the left limb at radius 108.
        expect(alpha(19, 128), lessThan(40));
        image.dispose();
        picture.dispose();
      });
    },
  );

  testWidgets(
    'small Orrery planets fade the lit sky through the former cutoff',
    (tester) async {
      await tester.runAsync(() async {
        atmosphereProgram.value = await ui.FragmentProgram.fromAsset(
          'assets/atmosphere.frag',
        );
        const body = SystemBody(
          id: 1,
          name: 'Example',
          kind: BodyKind.planet,
          atmosphere: 'Thin methane',
        );
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        const radii = [16, 23, 24, 25, 32];
        for (final (i, r) in radii.indexed) {
          BodyGlyph.paintAt(
            canvas,
            ui.Offset(50 + i * 100.0, 50),
            body,
            r / BodyGlyph.discRadius(body.kind, 1),
            decorationsOnly: true,
            limbLights: const [(x: 1.0, y: 0.0, z: 0.0)],
          );
        }
        final picture = recorder.endRecording();
        final image = await picture.toImage(500, 100);
        final pixels = await image.toByteData();
        int alpha(int i, int dx) =>
            pixels!.getUint8((50 * 500 + 50 + i * 100 + dx) * 4 + 3);
        var previous = 0;
        for (final (i, r) in radii.indexed) {
          final lit = alpha(i, r);
          expect(alpha(i, 0), 0);
          if (i == 0) {
            expect(lit, 0);
          } else {
            expect(lit, greaterThan(previous));
            expect(lit, greaterThan(alpha(i, -r - 1)));
          }
          previous = lit;
        }
        image.dispose();
        picture.dispose();
      });
    },
  );

  testWidgets('diagram keeps the landing arc outside the atmospheric limb', (
    tester,
  ) async {
    await tester.pumpWidget(
      const BodyGlyph(
        kind: BodyKind.planet,
        landable: true,
        hasAtmosphere: true,
        size: 200,
        mesh: true,
      ),
    );
    final painter = tester
        .widget<CustomPaint>(find.byType(CustomPaint))
        .painter!;
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      painter.paint(
        ui.Canvas(recorder)..translate(10, 10),
        const ui.Size.square(200),
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(220, 220);
      final pixels = await image.toByteData();
      int alpha(int x) => pixels!.getUint8((110 * 220 + x) * 4 + 3);
      // Mesh decorations only draw the arc. The sky is behind the mesh.
      expect(alpha(110), 0);
      expect(alpha(11), greaterThan(100));
      expect(alpha(180), 0);
      image.dispose();
      picture.dispose();
    });
  });

  testWidgets('the sky brightens outwards with no hole behind the limb', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      BodyGlyph.paintSky(ui.Canvas(recorder), const ui.Offset(110, 110), 68);
      final picture = recorder.endRecording();
      final image = await picture.toImage(220, 220);
      final pixels = await image.toByteData();
      int alpha(int x) => pixels!.getUint8((110 * 220 + x) * 4 + 3);
      for (final x in [110, 177, 178, 180, 186, 196, 200]) {
        final i = (110 * 220 + x) * 4;
        expect(alpha(x), greaterThan(140));
        expect(pixels!.getUint8(i + 2), greaterThan(pixels.getUint8(i) + 60));
      }
      expect(
        pixels!.getUint8((110 * 220 + 199) * 4 + 2),
        greaterThan(pixels.getUint8((110 * 220 + 178) * 4 + 2)),
      );
      expect(alpha(209), 0);
      image.dispose();
      picture.dispose();
    });
  });

  testWidgets('Orrery night darkens even dark crust and keeps lava luminous', (
    tester,
  ) async {
    await tester.runAsync(() async {
      bodyProgram.value = await ui.FragmentProgram.fromAsset(
        'assets/body.frag',
      );
      const body = SystemBody(
        id: 3,
        name: 'Example 3',
        kind: BodyKind.planet,
        subType: 'Metal-rich body',
        landable: false,
        atmosphere: 'No atmosphere',
        temperatureK: 1201,
      );
      final camera = OrbitCamera(
        galacticBounds: false,
        pose: (focus: orbitOrigin, azimuth: 0, elevation: 0, distance: 100000),
      );
      final view = camera.view(const ui.Size(128, 128));
      terminatorProgram.value = await ui.FragmentProgram.fromAsset(
        'assets/terminator.frag',
      );
      final night = OrreryLight.at(
        body,
        orbitOrigin,
        [view.frustum.eye * -1],
        view,
        1,
      )!;
      final recorder = ui.PictureRecorder();
      BodyGlyph.paintAt(
        ui.Canvas(recorder),
        const ui.Offset(64, 64),
        body,
        60 / BodyGlyph.discRadius(body.kind, 1),
        shade: night.paintSurface,
      );
      camera.dispose();
      final picture = recorder.endRecording();
      final image = await picture.toImage(128, 128);
      final pixels = (await image.toByteData())!;
      var fire = 0;
      var dark = 0;
      for (var i = 0; i < pixels.lengthInBytes; i += 4) {
        final red = pixels.getUint8(i);
        if (red > 160 && pixels.getUint8(i + 2) < 80) fire++;
        if (red > 0 && red < 26 && pixels.getUint8(i + 3) == 255) dark++;
      }
      image.dispose();
      picture.dispose();
      expect(fire, greaterThan(100));
      expect(dark, greaterThan(math.pi * 60 * 60 / 2));
    });
  });

  test('visible spin adapts to zoom and caps fast gas giants at 16 ms', () {
    const star = SystemBody(
      id: 1,
      name: 'Prua Phoe ZJ-A f18 B',
      kind: BodyKind.star,
      rotationPeriodDays: 3455.646484 / 86400,
    );
    const giant = SystemBody(
      id: 7,
      name: 'Dryao Chrea AZ-Y c1-3721 7',
      kind: BodyKind.planet,
      rotationPeriodDays: 1.1 / 86400,
    );
    expect(surfaceIntervalMs(star, 20), 1374);
    const slow = SystemBody(
      id: 8,
      name: 'Slow',
      kind: BodyKind.planet,
      rotationPeriodDays: 1,
    );
    expect(surfaceIntervalMs(slow, 100), 6875);
    expect(surfaceIntervalMs(star, 500), lessThan(60));
    expect(surfaceIntervalMs(giant, 20), 16);
  });

  test('the prime meridian starts along p and follows the signed period', () {
    final epoch = DateTime.utc(1600, 12, 18, 0, 23, 38);
    final t = epoch.add(const Duration(hours: 6));
    expect(rotationAngle(1, epoch), closeTo(math.pi / 2, 1e-10));
    expect(rotationAngle(1, t), closeTo(math.pi, 1e-10));
    expect(rotationAngle(-1, t), closeTo(0, 1e-10));
    expect(
      rotationAngle(1, t.add(const Duration(days: 1))),
      rotationAngle(1, t),
    );
    expect(rotationAngle(1, t.toLocal()), rotationAngle(1, t));
    expect(rotationAngle(0, t), 0);
    expect(rotationAngle(null, t), 0);
    expect(rotationAngle(double.nan, t), 0);
    expect(rotationAngle(1, null), 0);
  });

  test('only resolved stellar activity needs updates without axial spin', () {
    SystemBody star(String type) =>
        SystemBody(id: 1, name: 'Test', kind: BodyKind.star, subType: type);

    final sun = star('K (Yellow-Orange) Star');
    expect(surfaceIntervalMs(sun, 20), 1000);
    expect(surfaceIntervalMs(sun, 60), inInclusiveRange(17, 33));
    expect(surfaceIntervalMs(sun, 200), 16);
    for (final type in ['Black Hole', 'Supermassive Black Hole']) {
      expect(surface(type, kind: BodyKind.star).kind, SurfaceKind.blackHole);
      expect(surfaceIntervalMs(star(type), 6), 1000);
      expect(surfaceIntervalMs(star(type), 20), 33);
      expect(surfaceIntervalMs(star(type), 200), 16);
    }
    expect(surfaceIntervalMs(star('White Dwarf'), 200), 33);
    expect(surfaceIntervalMs(star('White Dwarf'), 4), 1000);
    for (final type in ['Neutron Star', 'T Star']) {
      expect(surfaceIntervalMs(star(type), 200), 1000);
    }
  });

  testWidgets('the black hole has a dark core and a looping luminous disc', (
    tester,
  ) async {
    await tester.runAsync(() async {
      bodyProgram.value = await ui.FragmentProgram.fromAsset(
        'assets/body.frag',
      );
      const body = SystemBody(
        id: 0,
        name: 'Example',
        kind: BodyKind.star,
        subType: 'Black Hole',
      );
      Future<List<int>> profile(int ms) async {
        final recorder = ui.PictureRecorder();
        BodyGlyph.paintAt(
          ui.Canvas(recorder),
          const ui.Offset(160, 160),
          body,
          48 / BodyGlyph.discRadius(body.kind, 1),
          surfaceView: (roll: 0, latitude: .22, longitude: 0, perspective: 0),
          activityTime: DateTime.fromMillisecondsSinceEpoch(ms),
        );
        final picture = recorder.endRecording();
        final image = await picture.toImage(320, 320);
        final pixels = (await image.toByteData())!;
        final center = (160 * 320 + 160) * 4;
        expect(pixels.getUint8(center), lessThan(10));
        expect(pixels.getUint8(center + 3), 255);
        expect(pixels.getUint8(3), 0);
        final red = [
          for (var y = 48; y < 113; y++) pixels.getUint8((y * 320 + 160) * 4),
        ];
        expect(red.reduce(math.max), greaterThan(160));
        image.dispose();
        picture.dispose();
        return red;
      }

      final first = await profile(0);
      expect(await profile(1000), isNot(equals(first)));
      expect(await profile(60000), equals(first));
    });
  });

  testWidgets('stellar activity and axial rotation use independent clocks', (
    tester,
  ) async {
    await tester.runAsync(() async {
      bodyProgram.value = await ui.FragmentProgram.fromAsset(
        'assets/body.frag',
      );

      const sun = SystemBody(
        id: 0,
        name: 'Example',
        rotationPeriodDays: 1,
        kind: BodyKind.star,
        subType: 'G (White-Yellow) Star',
      );
      final start = DateTime.utc(2026, 12, 24);
      Future<List<int>> render(
        int hour, {
        int activityMs = 0,
        SystemBody body = sun,
      }) async {
        final recorder = ui.PictureRecorder();
        BodyGlyph.paintAt(
          ui.Canvas(recorder),
          const ui.Offset(50, 50),
          body,
          150,
          time: start.add(Duration(hours: hour)),
          activityTime: start.add(Duration(milliseconds: activityMs)),
        );
        final picture = recorder.endRecording();
        final image = await picture.toImage(100, 100);
        final pixels = await image.toByteData();
        final colours = [
          for (var x = 20; x < 80; x++) pixels!.getUint32((5000 + x) * 4),
        ];
        image.dispose();
        picture.dispose();
        return colours;
      }

      final first = await render(0);
      expect(first.toSet().length, greaterThan(10));
      expect(await render(6), isNot(equals(first)));
      expect(await render(24), equals(first));
      expect(await render(0, activityMs: 500), isNot(equals(first)));
      expect(await render(0, activityMs: 60000), equals(first));
      for (final kelvin in [903.0, 1739.0, 2368.0]) {
        final star = SystemBody(
          id: 4,
          name: 'Example A 1',
          kind: BodyKind.star,
          subType: 'T Tauri Star',
          temperatureK: kelvin,
        );
        final initial = await render(0, body: star);
        expect(
          await render(0, body: star, activityMs: 500),
          isNot(equals(initial)),
        );
        expect(await render(0, body: star, activityMs: 60000), equals(initial));
      }
    });
  });
}
