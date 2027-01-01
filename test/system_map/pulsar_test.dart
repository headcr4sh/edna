import 'dart:ui' as ui;

import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/body_surface.dart';
import 'package:edna/system_map/pulsar.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter_test/flutter_test.dart';

SystemBody _scan(double? seconds, {String type = 'N'}) => SystemBody.fromScan({
  'BodyName': 'Example A',
  'BodyID': 1,
  'StarType': type,
  'RotationPeriod': ?seconds,
})!;

void main() {
  test(
    'white dwarf winds are independent of period and have no inferred reach',
    () {
      final star = _scan(null, type: 'DC');
      final wind = StellarJets.of(star)!;
      expect(wind, isA<WhiteDwarfJets>());
      expect(hasStellarActivity(star), isTrue);
      for (final type in ['D', 'DA', 'DAO', 'DCV', 'DBZ', 'DX']) {
        final other = _scan(.25, type: type);
        expect(StellarJets.of(other), same(wind));
        expect(Pulsar.of(other), isNull);
      }
      expect(StellarJets.of(_scan(null)), isNull);
      expect(StellarJets.of(_scan(3, type: 'K')), isNull);
      final start = DateTime.utc(2027);
      expect(
        wind.phase(start.add(const Duration(seconds: 12))),
        wind.phase(start),
      );
    },
  );

  testWidgets('white dwarf flare stays horizontal and the wind flows outward', (
    tester,
  ) async {
    await tester.runAsync(() async {
      jetProgram.value = await ui.FragmentProgram.fromAsset(
        'assets/jet_canvas.frag',
      );
      bodyProgram.value = await ui.FragmentProgram.fromAsset(
        'assets/body.frag',
      );
      final body = _scan(null, type: 'DC');
      final jet = StellarJets.of(body)!;
      Future<List<int>> profile(int seconds) async {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        const center = ui.Offset(160, 160);
        final phase = jet.phase(DateTime.utc(2027, 1, 1, 0, 0, seconds));
        BodyGlyph.paintJet(
          canvas,
          center,
          const ui.Offset(160, 8),
          152 * jet.spread,
          jet,
          phase,
          1,
          1,
        );
        BodyGlyph.paintAt(canvas, center, body, 40 / .3);
        final picture = recorder.endRecording();
        final image = await picture.toImage(320, 320);
        final pixels = (await image.toByteData())!;
        int blue(int x, int y) => pixels.getUint8(4 * (320 * y + x) + 2);
        expect(blue(238, 160), greaterThan(blue(238, 145) + 50));
        expect(blue(160, 160), greaterThan(210));
        final samples = [for (var y = 16; y < 106; y++) blue(160, y)];
        image.dispose();
        picture.dispose();
        return samples;
      }

      final first = await profile(0);
      expect(await profile(1), isNot(equals(first)));
      expect(await profile(12), equals(first));
    });
  });

  test('Elite Pulsar limits, both slopes and the plateau per pole in km', () {
    for (final (hz, km) in [
      (.05, 200000.0),
      (.1, 200000.0),
      (.55, 600000.0),
      (1.0, 1000000.0),
      (1.5, 1000000.0),
      (2.0, 1000000.0),
      (3.5, 3000000.0),
      (5.0, 5000000.0),
      (50.0, 5000000.0),
    ]) {
      for (final sign in [-1, 1]) {
        final jet = Pulsar.of(_scan(sign / hz))!;
        expect(jet.lengthKm, closeTo(km, 1e-6));
        expect(jet.frequency, closeTo(sign * hz, 1e-9));
      }
    }
  });
  test('observed periods give matching ranges and distinct visual spins', () {
    double last = -1;
    for (final (period, ls) in [
      (12.544911, .667),
      (3.328132, 1.262),
      (.660924, 3.336),
      (.275584, 10.579),
      (.252330, 12.066),
      (.205376, 16.096),
      (.004216, 16.678),
    ]) {
      final body = _scan(period);
      final jet = Pulsar.of(body)!;
      expect(jet.lightSeconds, closeTo(ls, .00051));
      expect(jet.activity, greaterThan(last));
      expect(surfaceIntervalMs(body, 100), 16);
      last = jet.activity;
    }
  });
  test('missing rotation, other stars and planets get no inferred jets', () {
    for (final value in [null, 0.0, double.nan, double.infinity]) {
      expect(Pulsar.of(_scan(value)), isNull);
    }
    for (final type in ['D', 'H', 'K', 'TTS']) {
      expect(Pulsar.of(_scan(.25, type: type)), isNull);
    }
    expect(
      Pulsar.of(
        const SystemBody(
          id: 2,
          name: 'Example',
          kind: BodyKind.planet,
          subType: 'Neutron Star',
          rotationPeriodDays: 1,
        ),
      ),
      isNull,
    );
  });
  test(
    'slow spin runs in real time, fast spin stays visible without aliasing',
    () {
      final second = DateTime.fromMillisecondsSinceEpoch(1000);
      expect(Pulsar.of(_scan(10))!.phase(second), closeTo(.628319, .00001));
      final frame = DateTime.fromMillisecondsSinceEpoch(16);
      final fast = Pulsar.of(_scan(.004216))!;
      expect(fast.phase(frame), inExclusiveRange(.1, .15));
      expect(Pulsar.of(_scan(-.004216))!.phase(frame), -fast.phase(frame));
    },
  );
  testWidgets('the canvas jet animates inside the projected cone', (
    tester,
  ) async {
    await tester.runAsync(() async {
      jetProgram.value = await ui.FragmentProgram.fromAsset(
        'assets/jet_canvas.frag',
      );
      final jet = Pulsar.of(_scan(.275584))!;
      Future<List<int>> profile(double phase) async {
        final recorder = ui.PictureRecorder();
        BodyGlyph.paintJet(
          ui.Canvas(recorder),
          const ui.Offset(10, 40),
          const ui.Offset(210, 40),
          36,
          jet,
          phase,
          1,
          1,
        );
        final picture = recorder.endRecording();
        final image = await picture.toImage(220, 80);
        final data = (await image.toByteData())!;
        final blue = [
          for (int y = 0; y < 80; y++) data.getUint8(4 * (y * 220 + 110) + 2),
        ];
        expect(blue.take(20), everyElement(0));
        expect(blue.skip(60), everyElement(0));
        expect(blue, contains(greaterThan(80)));
        expect(data.getUint8(4 * (40 * 220 + 215) + 3), 0);
        image.dispose();
        picture.dispose();
        return blue;
      }

      final first = await profile(0);
      expect(await profile(1), isNot(equals(first)));
    });
  });
}
