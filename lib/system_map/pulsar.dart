import 'dart:math' as math;

import 'package:edna/exploration/survey_options.dart' show StarInterest;
import 'package:edna/system_map/system_body.dart';

/// A shared appearance for the two polar outflows. Only [Pulsar] has a
/// predicted warning distance.
sealed class StellarJets {
  const StellarJets();

  static StellarJets? of(SystemBody body) {
    if (body.kind != BodyKind.star) return null;
    if (WhiteDwarfJets.matches(body.subType)) return const WhiteDwarfJets();
    return Pulsar.of(body);
  }

  static const diagramAngle = -.78;
  double get coreScale;
  double get spread;
  double get diagramReach;
  double phase(DateTime? time);
  int intervalMs(double pixels);
}

/// A local effect measured in display radii, independent of spin. No
/// distance, orbit fit or hazard boundary is inferred for a white dwarf.
final class WhiteDwarfJets extends StellarJets {
  const WhiteDwarfJets();

  static bool matches(String? type) =>
      type != null &&
      (type.toLowerCase().contains('white dwarf') ||
          StarInterest.fromSubType(type) == StarInterest.whiteDwarf);

  static const radii = 3.8;
  static const _cycle = 12 * Duration.microsecondsPerSecond;

  @override
  double get coreScale => .38;
  @override
  double get diagramReach => coreScale * radii;
  @override
  double get spread => .44;
  @override
  double phase(DateTime? time) =>
      ((time?.microsecondsSinceEpoch ?? 0) % _cycle) * (2 * math.pi / _cycle);
  @override
  int intervalMs(double pixels) => pixels < 8 ? 1000 : 33;
}

/// The measured quantity is the axial FSD warning distance from the centre
/// of a neutron star, per pole. https://github.com/asterborne/elite-pulsar
final class Pulsar extends StellarJets {
  Pulsar._(this.frequency, this.lengthKm, this.activity);

  /// Signed turns per second. The sign only affects the animation.
  final double frequency;

  /// From the centre to one tip, independent of the displayed core size.
  final double lengthKm;
  double get lightSeconds => lengthKm / 299792.458;

  /// Visual spin scale. Both slow pulsars and millisecond pulsars should
  /// look distinct even on a still diagram.
  final double activity;

  static final _cache = Expando<Pulsar>();

  static Pulsar? of(SystemBody body) {
    if (body.kind != BodyKind.star) return null;
    final days = body.rotationPeriodDays;
    if (days == null || !days.isFinite || days == 0) return null;
    final type = body.subType?.toLowerCase();
    if (type != 'n' && type?.startsWith('neutron') != true) return null;
    final cached = _cache[body];
    if (cached != null) return cached;
    final frequency = 1 / (days * Duration.secondsPerDay);
    if (!frequency.isFinite || frequency == 0) return null;
    final f = frequency.abs();
    final mm = switch (f) {
      <= .1 => 200.0,
      < 1 => 200 + (f - .1) * 800 / .9,
      <= 2 => 1000.0,
      < 5 => 1000 + (f - 2) * 4000 / 3,
      _ => 5000.0,
    };
    final activity = f <= 5
        ? .78 * math.log(1 + 4 * f) / math.log(21)
        : .78 + .22 * (math.log(f / 5) / math.log(100)).clamp(0, 1);
    return _cache[body] = Pulsar._(frequency, mm * 1000, activity);
  }

  // The aperture, pitch and phase are illustrative. The survey measured
  // neither the width nor the instantaneous position of the plasma.
  @override
  double get spread => .14 + .155 * activity;
  double get extentKm => lengthKm * math.sqrt(1 + spread * spread);

  // Avoid temporal aliasing and rapid flashes. Keep slow periods intact.
  @override
  double phase(DateTime? time) {
    final f = frequency.abs();
    final rate = f <= .25 ? f : .25 + 1.15 * (f - .25) / (f + 1.25);
    final us = time?.microsecondsSinceEpoch ?? 0;
    final turn = us % (Duration.microsecondsPerSecond / rate);
    return turn *
        (2 * math.pi / Duration.microsecondsPerSecond) *
        rate *
        frequency.sign;
  }

  @override
  int intervalMs(double pixels) => pixels < 4
      ? 1000
      : pixels < 60 && activity < .65
      ? 33
      : 16;

  @override
  double get coreScale => .15;
  @override
  double get diagramReach => 1.24 + .38 * activity;
}
