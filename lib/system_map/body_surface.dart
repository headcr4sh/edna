import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:edna/system_map/system_body.dart';
import 'package:flutter/foundation.dart';

// Load on first use and repaint when ready.
final atmosphereProgram = _loadProgram('assets/atmosphere.frag');
final bodyProgram = _loadProgram('assets/body.frag');
final terminatorProgram = _loadProgram('assets/terminator.frag');

ValueNotifier<ui.FragmentProgram?> _loadProgram(String asset) {
  final program = ValueNotifier<ui.FragmentProgram?>(null);
  ui.FragmentProgram.fromAsset(asset).then<void>(
    (value) => program.value = value,
    onError: (Object error) => debugPrint('Loading $asset: $error'),
  );
  return program;
}

// Order matches the surface branches in assets/body.frag.
enum SurfaceKind {
  star,
  compact,
  bands,
  earth,
  water,
  rock,
  cloud,
  lava,
  ice,
  rockyIce,
  haze,
  metal,
  vapour,
}

final _surfaces = Expando<BodySurface>();

/// Illustrative palettes based on System Map observations. Neither journal
/// scans nor EDSM describe the actual surface pattern.
typedef BodySurface = ({
  SurfaceKind kind,
  ui.Color color,
  double seed,
  double lavaExposure,
});

BodySurface bodySurface(BodyKind kind, String? subType, SystemBody? body) {
  if (body != null && kind == body.kind && subType == body.subType) {
    return _surfaces[body] ??= _classify(kind, subType, body);
  }
  return _classify(kind, subType, body);
}

BodySurface _classify(BodyKind kind, String? subType, SystemBody? body) {
  final type = (subType ?? '').toLowerCase();
  // Stable across processes and across EDSM and journal observations.
  var hash = 0;
  for (final code in (body?.name ?? type).toLowerCase().codeUnits) {
    hash = (hash * 31 + code) & 0x7fffffff;
  }
  final temp = body?.temperatureK;
  BodySurface surface(SurfaceKind pattern, int rgb, {double exposure = 0}) => (
    kind: pattern,
    color: ui.Color(0xff000000 | rgb),
    lavaExposure: exposure,
    // Spread adjacent moon names across the noise lattice.
    seed: ((hash % 65521) * 40507 % 65521) / 1024,
  );
  BodySurface bands(int color) => surface(SurfaceKind.bands, color);
  if (kind == BodyKind.star) {
    if (type.contains('black hole')) {
      return surface(SurfaceKind.compact, 0x020204);
    }
    if (type.contains('neutron')) return surface(SurfaceKind.compact, 0xdbd9ff);
    if (type.contains('white dwarf')) {
      return surface(SurfaceKind.compact, 0xe0e2fa);
    }
    final tauri = type.startsWith('t tauri');
    if (tauri
        ? (temp ?? 4000) < 1000
        : type.startsWith('y ') || type.startsWith('t ')) {
      return bands(0x540426);
    }
    return surface(SurfaceKind.star, switch (type.split(' ').first) {
      'o' => 0x9db6fc,
      'b' => 0xd3e7f7,
      'a' => 0xdcdde3,
      'f' => 0xeee7d7,
      'g' => 0xfad394,
      'k' => 0xfbc96f,
      'm' => 0xe78e5b,
      'l' => 0xa42047,
      't' when tauri => (temp ?? 0) > 7000 ? 0xd3d5db : 0xe9aa6a,
      'carbon' || 'c' || 'cj' || 'cn' => 0xa42047,
      '' => 0x8f9da8,
      _ => 0xe06040,
    });
  }
  if (type.contains('giant')) {
    if (type.contains('ammonia')) return bands(0x524c44);
    if (type.contains('water') || type.contains('class ii ')) {
      return bands(0xc7c8e4);
    }
    if (type.contains('class iii ')) {
      if ((temp ?? 0) > 650) return bands(0x392525);
      return bands([0x222657, 0x353663, 0x1d2256, 0x373979][hash % 4]);
    }
    if (type.contains('class v ')) return bands(0xa3a0b2);
    if (type.contains('class iv ')) {
      return bands((temp ?? 0) > 1200 ? 0x71546a : 0x402629);
    }
    // Class I spans several palettes even at similar temperatures.
    // Approximate the cold ice giants and the warmer, cream-coloured
    // giants using their measured radii where available.
    final radius = body?.radiusKm;
    if (temp != null && temp < 70) {
      if (temp < 50) return bands(0x6884ab);
      if (radius != null && radius < 30000 && temp < 60) {
        return bands(0x92afb7);
      }
      return bands(0x44429d);
    }
    if (temp != null && temp < 110) {
      return bands((radius ?? 0) > 65000 ? 0xcebec0 : 0xd9ce97);
    }
    return bands((temp ?? 0) > 140 ? 0xb09a7e : 0x9e805e);
  }
  if (type.contains('earth-like') || type.contains('earthlike')) {
    return surface(SurfaceKind.earth, 0x435f73);
  }
  if (type.contains('water world')) return surface(SurfaceKind.water, 0x415767);
  final pressure = body?.pressureAtm ?? 0;
  if (type.contains('ammonia')) {
    if (pressure >= 10) {
      return surface(
        SurfaceKind.haze,
        pressure >= 100 ? 0x9b8d85 : [0x72604a, 0x897666][hash % 2],
      );
    }
    return surface(SurfaceKind.cloud, [0x624f41, 0x715946, 0x776659][hash % 3]);
  }
  final mixed = type.contains('rocky ice');
  if (mixed || type.contains('icy')) {
    if (pressure >= 1) {
      return surface(
        SurfaceKind.haze,
        mixed ? 0xa9aeae : [0xb7bdca, 0xcac6bf][hash % 2],
      );
    }
    if (mixed) {
      return surface(
        SurfaceKind.rockyIce,
        [0x907361, 0xa9998d, 0x635452][hash % 3],
      );
    }
    return surface(
      SurfaceKind.ice,
      [0xf6ede4, 0xe7e8e4, 0xfff9ed, 0xebecef, 0xeae4db][hash % 5],
    );
  }
  final rich = type.contains('metal rich') || type.contains('metal-rich');
  final atmosphere = (body?.atmosphere ?? '').toLowerCase();
  // Visual estimates from System Map comparisons. Even with trace pressure
  // a scan can explicitly report no atmosphere. Landable metal-rich worlds
  // can be hotter than the ones with the most exposed lava.
  if ((rich || type.contains('high metal')) &&
      body?.landable == false &&
      (atmosphere == 'no atmosphere' || atmosphere == 'none') &&
      (temp ?? 0) >= 1000) {
    return surface(SurfaceKind.lava, 0x322627, exposure: 1);
  }
  if (body != null && body.hasSurfaceAtmosphere) {
    final thick = (body.pressureAtm ?? 1) >= .1;
    if (body.landable != true && temp != null && temp >= 1400) {
      final gases = body.atmosphereComposition;
      final steam = atmosphere.contains('water') || (gases['Water'] ?? 0) > 50;
      final silicate =
          atmosphere.contains('silicate') || (gases['Silicates'] ?? 0) > 50;
      // Dense vapour can obscure the whole surface. Steam can also
      // leave glowing patches visible on hotter worlds.
      if (pressure >= 1e6 ||
          (gases['Iron'] ?? 0) > 50 ||
          atmosphere.contains('metallic')) {
        return surface(SurfaceKind.vapour, rich ? 0x735259 : 0xad6d4c);
      }
      if (steam && temp < 1700) {
        return surface(SurfaceKind.vapour, 0xa18e6d);
      }
      if (steam || silicate || thick) {
        // Even similar silicate scans can show a pale or a dark crust.
        // Vary the palette deterministically where scans can't tell.
        if (steam) return surface(SurfaceKind.lava, 0x8e7970, exposure: .56);
        const ash = [0x6a6275, 0x897971, 0x928578];
        final palette = hash % (ash.length + 1);
        if (rich && silicate && pressure < 1e5 && palette < ash.length) {
          return surface(SurfaceKind.lava, ash[palette], exposure: .56);
        }
        return surface(SurfaceKind.lava, 0x252326, exposure: .36);
      }
    }
    if (thick) {
      if (atmosphere.contains('methane') || atmosphere.contains('ammonia')) {
        return surface(SurfaceKind.cloud, [0x967f57, 0x866951][hash % 2]);
      }
      return surface(
        SurfaceKind.cloud,
        [0x77624f, 0x88879c, 0x645d5a, 0x94806b][hash % 4],
      );
    }
  }
  if (rich) {
    return surface(SurfaceKind.metal, [0x807979, 0x887879, 0x76707a][hash % 3]);
  }
  if (type.contains('rocky')) {
    return surface(
      SurfaceKind.rock,
      [0xd3a87d, 0xcdbaad, 0x8c7663, 0xd8b38f, 0xca9e81, 0x918363][hash % 6],
    );
  }
  return surface(
    SurfaceKind.rock,
    [0x9e9186, 0x786c62, 0xb69481, 0xa59275][hash % 4],
  );
}

// Empirical rotation epoch, 1600-12-18 00:23:38 UTC, from seven worlds.
// https://github.com/kayahr/elite-meridian
const _rotationEpochSeconds = -11_645_681_782;

/// Prime meridian in the equatorial frame, shared by textures and surface
/// markers. A quarter turn from -q puts longitude zero along p at the epoch.
double rotationAngle(double? days, DateTime? time) {
  if (days == null || !days.isFinite || days == 0 || time == null) return 0;
  final period = days.abs() * Duration.secondsPerDay;
  final elapsed =
      time.microsecondsSinceEpoch / Duration.microsecondsPerSecond -
      _rotationEpochSeconds;
  final turns = (elapsed % period) / period;
  return ((.25 + days.sign * turns) % 1) * 2 * math.pi;
}

typedef SurfaceView = ({
  double roll,
  double latitude,
  double longitude,
  double perspective,
});
const diagramSurface = (
  roll: -math.pi / 12,
  latitude: .09,
  longitude: 0.0,
  perspective: 0.0,
);

bool hasGranulation(SystemBody body) =>
    body.kind == BodyKind.star &&
    bodySurface(body.kind, body.subType, body).kind == SurfaceKind.star;

/// The diagram scales the cached glyph from outside its repaint boundary.
/// Use its on-screen radius to fade out activity on tiny stars.
class SurfaceClock extends ValueNotifier<DateTime> {
  SurfaceClock() : super(DateTime.now());

  double radius = 0;
}

double stellarDetail(double radius) => ((radius - 24) / 80).clamp(0.0, 1.0);

/// Keep equatorial motion below 1/20 of a screen pixel per frame, up to
/// about 60 Hz. Granulation evolves independently of axial rotation.
int surfaceIntervalMs(SystemBody body, double radius) {
  final days = body.rotationPeriodDays;
  var interval = 1000;
  if (days != null && days.isFinite && days != 0 && radius > 0) {
    final period = days.abs() * Duration.millisecondsPerDay;
    interval = (period / (40 * math.pi * radius)).clamp(16, 0x7fffffff).floor();
  }
  final detail = stellarDetail(radius);
  if (detail > 0 && hasGranulation(body)) {
    return math.min(interval, (33 - 17 * detail).round());
  }
  return interval;
}
