import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/body_surface.dart';
import 'package:edna/system_map/system_body.dart';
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
      surface('T Tauri Star', temp: 419, kind: BodyKind.star).kind,
      SurfaceKind.bands,
    );
    expect(
      surface('T Tauri Star', temp: 8162, kind: BodyKind.star).kind,
      SurfaceKind.star,
    );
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

  test('signed periods, unknown spin and full rotations', () {
    final t = DateTime.utc(2026, 12, 24, 6);
    expect(rotationAngle(1, t), closeTo(math.pi / 2, 1e-10));
    expect(rotationAngle(-1, t), closeTo(-math.pi / 2, 1e-10));
    expect(rotationAngle(0, t), 0);
    expect(rotationAngle(null, t), 0);
  });

  test('only resolved photospheres need updates without axial spin', () {
    SystemBody star(String type) =>
        SystemBody(id: 1, name: 'Test', kind: BodyKind.star, subType: type);

    final sun = star('K (Yellow-Orange) Star');
    expect(surfaceIntervalMs(sun, 20), 1000);
    expect(surfaceIntervalMs(sun, 60), inInclusiveRange(17, 33));
    expect(surfaceIntervalMs(sun, 200), 16);
    for (final type in [
      'Black Hole',
      'Neutron Star',
      'White Dwarf',
      'T Star',
    ]) {
      expect(surfaceIntervalMs(star(type), 200), 1000);
    }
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
      Future<List<int>> render(int hour, {int activityMs = 0}) async {
        final recorder = ui.PictureRecorder();
        BodyGlyph.paintAt(
          ui.Canvas(recorder),
          const ui.Offset(50, 50),
          sun,
          150,
          time: start.add(Duration(hours: hour)),
          activityTime: start.add(Duration(milliseconds: activityMs)),
        );
        final picture = recorder.endRecording();
        final image = await picture.toImage(100, 100);
        final pixels = await image.toByteData();
        final blues = [
          for (var x = 20; x < 80; x++) pixels!.getUint8((5000 + x) * 4 + 2),
        ];
        image.dispose();
        picture.dispose();
        return blues;
      }

      final first = await render(0);
      expect(first.toSet().length, greaterThan(10));
      expect(await render(6), isNot(equals(first)));
      expect(await render(24), equals(first));
      expect(await render(0, activityMs: 500), isNot(equals(first)));
      expect(await render(0, activityMs: 60000), equals(first));
    });
  });
}
