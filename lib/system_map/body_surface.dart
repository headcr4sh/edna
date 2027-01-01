import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:edna/system_map/pulsar.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter/foundation.dart';

// Load on first use and repaint when ready.
final atmosphereProgram = _loadProgram('assets/atmosphere.frag');
final jetProgram = _loadProgram('assets/jet_canvas.frag');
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

// Order matches surfaceColour in assets/surface.glsl (both renderers).
enum SurfaceKind {
  star,
  compact,
  bands,
  earth,
  water,
  cloud,
  bareAmmonia,
  lava,
  ice,
  rockyIce,
  rock,
  metal,
  sulphur,
  haze,
  vapour,
  calmWater,
  brokenCloud,
  bandedTauri,
  redTauri,
  goldTauri,
  blackHole;

  bool get activeStar => switch (this) {
    star || bandedTauri || redTauri || goldTauri || blackHole => true,
    _ => false,
  };
}

// The same immutable scan is drawn by the diagram, the Orrery and the
// canvas fallback. Attach its material once, including any stellar context
// which may only become available after the next scan.
final _surfaces =
    Expando<({String? address, double? host, BodySurface material})>();

/// Use the host in the scan's parent chain, including for moons. Leave
/// circumbinary planets neutral when no single host can be identified.
void prepareBodySurfaces(String? address, Iterable<SystemBody> bodies) {
  final stars = <int, SystemBody>{
    for (final body in bodies)
      if (body.kind == BodyKind.star && body.id != null) body.id!: body,
  };
  for (final body in bodies) {
    if (body.kind == BodyKind.barycentre) continue;
    double? host;
    if (body.kind == BodyKind.planet) {
      if (stars.length == 1) host = stars.values.single.temperatureK;
      for (final parent in body.parents) {
        if (parent.kind != BodyKind.star) continue;
        host = stars[parent.id]?.temperatureK;
        break;
      }
    }
    final old = _surfaces[body];
    if (old != null && old.address == address && old.host == host) continue;
    _surfaces[body] = (
      address: address,
      host: host,
      material: _classify(body.kind, body.subType, body, address, host),
    );
  }
}

/// Illustrative palettes based on System Map observations. Neither journal
/// scans nor EDSM describe the actual surface pattern.
typedef BodySurface = ({
  SurfaceKind kind,
  ui.Color color,
  double seed,
  double lavaExposure,
  double polarCap,
});

BodySurface bodySurface(BodyKind kind, String? subType, SystemBody? body) {
  if (body != null && kind == body.kind && subType == body.subType) {
    return (_surfaces[body] ??= (
      address: null,
      host: null,
      material: _classify(kind, subType, body),
    )).material;
  }
  return _classify(kind, subType, body);
}

// Empirical sRGB mid-tones from the inner 83% of the radius of 1,324 discs
// in CMDR Kayahr's Body Texture Survey, after HUD/atmosphere correction.
// The shift from M/K to A/B hosts is clearest on ice and Class II giants.
// This colours reflected light only. The Orrery handles its direction.
ui.Color _reflect(int rgb, double? kelvin) {
  final color = ui.Color(0xff000000 | rgb);
  if (kelvin == null || kelvin <= 0) return color;
  final shift = ((6000 / kelvin - 1) * .12).clamp(-.08, .09);
  final amount = shift * (.25 + color.g);
  return color.withValues(
    red: (color.r + amount * .65).clamp(0, 1),
    blue: (color.b - amount).clamp(0, 1),
  );
}

BodySurface _classify(
  BodyKind kind,
  String? subType,
  SystemBody? body, [
  String? address,
  double? host,
]) {
  final type = (subType ?? '').toLowerCase();
  // Mix the decimal address as text to preserve all 64 bits on the web.
  final key = address != null && body?.id != null
      ? '$address:${body!.id}'
      : (body?.name ?? type).toLowerCase();
  var hash = 0;
  for (final code in key.codeUnits) {
    hash = (hash * 65599 + code) & 0x7fffffff;
  }
  final temp = body?.temperatureK;
  BodySurface surface(
    SurfaceKind pattern,
    int rgb, {
    double exposure = 0,
    double cap = 0,
  }) => (
    kind: pattern,
    color: _reflect(rgb, pattern == SurfaceKind.lava ? null : host),
    lavaExposure: exposure,
    polarCap: cap,
    seed: ((hash % 65521) * 40507 % 65521) / 1024,
  );
  BodySurface bands(int color) => surface(SurfaceKind.bands, color);
  if (kind == BodyKind.star) {
    if (SystemBody.blackHoleType(type)) {
      return surface(SurfaceKind.blackHole, 0x010103);
    }
    if (type.contains('neutron') || type == 'n') {
      return surface(SurfaceKind.compact, 0xe9f8ff);
    }
    if (WhiteDwarfJets.matches(subType)) {
      return surface(SurfaceKind.compact, 0xe8faff);
    }
    final tauri = type.startsWith('t tauri') || type == 'tts';
    if (tauri && temp != null && temp > 0 && temp < 4000) {
      // The 36 survey discs bracket the transitions at 1242–1380 K
      // and 1752–2368 K. Interpolate within each pattern, regardless
      // of whether the star is a primary or a companion.
      final (pattern, low, high, from, to) = switch (temp) {
        < 900 => (SurfaceKind.bandedTauri, 304, 900, 0x440221, 0x741d44),
        < 1300 => (SurfaceKind.bandedTauri, 900, 1242, 0x741d44, 0x862847),
        < 2000 => (SurfaceKind.redTauri, 1380, 1752, 0xa1274e, 0xc0164b),
        _ => (SurfaceKind.goldTauri, 2368, 3514, 0xec9369, 0xfdaf70),
      };
      final t = ((temp - low) / (high - low)).clamp(0.0, 1.0);
      final colour = ui.Color.lerp(
        ui.Color(0xff000000 | from),
        ui.Color(0xff000000 | to),
        t,
      )!;
      return surface(pattern, colour.toARGB32());
    }
    if (!tauri && (type.startsWith('y ') || type.startsWith('t '))) {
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
      _ when tauri => (temp ?? 0) > 7000 ? 0xd3d5db : 0xe9aa6a,
      'carbon' || 'c' || 'cj' || 'cn' => 0xa42047,
      '' => 0x8f9da8,
      _ => 0xe06040,
    });
  }
  if (type.contains('giant')) return bands(_giantColour(type, temp));

  final pressure = body?.pressureAtm ?? 0;
  final air = (body?.atmosphere ?? '').toLowerCase().replaceAll(' ', '');
  final t = temp ?? 290;
  final cap = ((380 - t) * .002).clamp(.0, .32);
  final bare = air == 'noatmosphere' || air == 'none';
  if (type.contains('earth-like') || type.contains('earthlike')) {
    return surface(SurfaceKind.earth, 0x142540, cap: cap * .78);
  }
  if (type.contains('water world')) {
    if (pressure >= 4 || (body?.pressureAtm != null && pressure < .12)) {
      return surface(SurfaceKind.calmWater, switch (air) {
        _ when pressure < .12 => 0x293345,
        _ when air.contains('water') && t > 480 => 0x697ead,
        _ when air.contains('ammonia') => 0x494654,
        _ when air.contains('argon') => 0x44424e,
        _ => 0x434958,
      });
    }
    return surface(
      SurfaceKind.water,
      0x202838,
      cap: t >= 240 && t < 270 ? 0 : cap,
    );
  }
  if (type.contains('ammonia')) {
    if (pressure >= 10) {
      return surface(SurfaceKind.haze, pressure >= 100 ? 0x716356 : 0x66513c);
    }
    if (bare) return surface(SurfaceKind.bareAmmonia, 0x401f12);
    return surface(SurfaceKind.cloud, 0x482d29);
  }
  final mixed = type.contains('rocky ice') || type.contains('rocky-ice');
  if (mixed || type.contains('icy')) {
    if (pressure >= 4) {
      return surface(
        SurfaceKind.haze,
        t > 465
            ? 0xa5adbd
            : mixed
            ? 0xa7a6a7
            : 0xadaaad,
      );
    }
    if (mixed && pressure < .1) {
      return surface(SurfaceKind.rockyIce, 0x866b58, cap: .10);
    }
    return surface(SurfaceKind.ice, pressure >= .1 ? 0xc0bfc1 : 0xdfdfe1);
  }
  final rich = type.contains('metal rich') || type.contains('metal-rich');
  final rocky = type.contains('rocky');
  final volcanism = body?.volcanism?.toLowerCase() ?? '';
  if (rocky &&
      air.contains('sulphurdioxide') &&
      body?.pressureAtm == 0 &&
      volcanism.contains('magma')) {
    return surface(SurfaceKind.sulphur, 0xa78a4c);
  }
  if (body?.landable == false && t >= 1000) {
    if (bare || (air.isNotEmpty && pressure < 10)) {
      return surface(SurfaceKind.lava, 0x282427, exposure: bare ? 1 : .64);
    }
    if (pressure >= 1e6 ||
        air.contains('metallic') ||
        (body?.atmosphereComposition['Iron'] ?? 0) > 50) {
      return surface(SurfaceKind.vapour, rich ? 0x938a92 : 0x796c67);
    }
    if (t >= 1750) return surface(SurfaceKind.lava, 0x272327, exposure: .42);
    if (t >= 1400 && air.contains('water')) {
      return surface(SurfaceKind.vapour, 0x705f51);
    }
  }
  if (pressure >= .1 && body?.hasSurfaceAtmosphere == true) {
    if (pressure >= 4) {
      return surface(SurfaceKind.haze, switch (air) {
        _ when rocky => 0x898890,
        _ when air.contains('water') => 0x514b4c,
        _ when air.contains('methane') => 0x837b81,
        _ when t >= 1050 => 0x695a55,
        _ => 0x796f71,
      });
    }
    return surface(
      SurfaceKind.brokenCloud,
      rocky
          ? 0x67636a
          : t < 470
          ? 0x614d43
          : 0x4c423e,
      cap: t < 270 ? cap : 0,
    );
  }
  if (rich) return surface(SurfaceKind.metal, 0x706973);
  if (rocky) {
    final active =
        volcanism.isNotEmpty &&
        volcanism != 'none' &&
        volcanism != 'no volcanism';
    return surface(SurfaceKind.rock, active ? 0x827a76 : 0xada39f);
  }
  return surface(SurfaceKind.rock, t < 470 ? 0x917d75 : 0x82787a);
}

// Some classes overlap in temperature but have very different cloud decks.
int _giantColour(String type, double? temperature) {
  if (type.contains('ammonia')) {
    final t = temperature ?? 125;
    return t < 118
        ? 0x907954
        : t < 135
        ? 0x605445
        : 0x54463e;
  }
  if (type.contains('water')) {
    final t = temperature ?? 200;
    if (type.contains('life') && t > 210) return 0x9c9abd;
    return t < 180
        ? 0x533c2a
        : t < 220
        ? 0x685852
        : 0x7e7468;
  }
  if (type.contains('class ii ') ||
      (type.contains('helium') && (temperature ?? 0) < 300)) {
    return 0xaca8ad;
  }
  if (type.contains('class iii ') || type.contains('helium')) {
    final t = temperature ?? 350;
    return t > 680
        ? 0x392937
        : t > 550
        ? 0x605f7e
        : 0x283071;
  }
  if (type.contains('class iv ')) {
    return (temperature ?? 1000) < 1200 ? 0x42242a : 0x79677a;
  }
  if (type.contains('class v ')) return 0x8e868e;
  final t = temperature ?? 120;
  if (t < 30) return 0xada7b1;
  if (t < 45) return 0x6969a3;
  if (t < 75) return 0x393876;
  if (t < 115) return 0xa89e90;
  return 0x806d58;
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

// Look up at the disc so its broad, bright arc runs below the shadow.
const blackHoleDiagramSurface = (
  roll: -math.pi / 5,
  latitude: -math.pi / 7,
  longitude: 0.0,
  perspective: 0.0,
);

bool hasStellarActivity(SystemBody body) =>
    body.kind == BodyKind.star &&
    (WhiteDwarfJets.matches(body.subType) ||
        bodySurface(body.kind, body.subType, body).kind.activeStar);

// The complete lensed image fits the diagram glyph. In perspective the
// scanned radius belongs to the shadow alone. The light fades by 3.6 radii.
const accretionExtent = 3.6;
const diagramShadowScale = .43;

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
  if (StellarJets.of(body) case final jet?) return jet.intervalMs(radius);
  // A black hole has no visible surface to spin. Only animate resolved gas.
  if (body.isBlackHole) {
    return switch (radius) {
      < 10 => 1000,
      < 60 => 33,
      _ => 16,
    };
  }
  final days = body.rotationPeriodDays;
  var interval = 1000;
  if (days != null && days.isFinite && days != 0 && radius > 0) {
    final period = days.abs() * Duration.millisecondsPerDay;
    interval = (period / (40 * math.pi * radius)).clamp(16, 0x7fffffff).floor();
  }
  final detail = stellarDetail(radius);
  if (detail > 0 && hasStellarActivity(body)) {
    return math.min(interval, (33 - 17 * detail).round());
  }
  return interval;
}
