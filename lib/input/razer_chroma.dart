import 'package:edna/l10n/tr.dart';
import 'package:flutter/foundation.dart' show immutable;

import 'device_lights.dart' show LightDevice;

/// The kinds of devices the Chroma SDK of Synapse lights, all of a kind at
/// once: it does not tell the devices apart, nor which are connected.
enum RazerKind {
  keyboard,
  mouse,
  headset,
  mousepad,
  keypad,
  chromalink;

  String get label => switch (this) {
    keyboard => tr('Keyboards'),
    mouse => tr('Mice'),
    headset => tr('Headsets'),
    mousepad => tr('Mouse mats'),
    keypad => tr('Keypads'),
    chromalink => 'Chroma Link',
  };
}

/// A Razer device with lights, or with the Chroma SDK all of a [kind].
@immutable
class RazerDevice extends LightDevice {
  const RazerDevice({
    required super.id,
    required super.name,
    this.zones = const [],
    this.kind,
  });

  /// Of all devices of [kind]: their name is its label.
  RazerDevice.ofKind(RazerKind this.kind)
    : zones = const [],
      super(id: kind.name, name: '');

  final List<RazerZone> zones;
  final RazerKind? kind;

  @override
  String get label => kind?.label ?? name;
}

/// A lighting zone of a [RazerDevice], in the OpenRazer driver: all of it,
/// or its logo, scroll wheel, sides or backlight.
@immutable
class RazerZone {
  const RazerZone(this.prefix, {required this.breathes});

  /// The path of the device's directory and the zone's prefix of the effect
  /// files, such as `…/0003:1532:0060.0027/logo_`.
  final String prefix;

  /// Whether the zone can breathe.
  final bool breathes;

  /// The file of the [effect], such as `static`.
  String file(final String effect) => '${prefix}matrix_effect_$effect';
}
