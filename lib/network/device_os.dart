import 'package:edna/l10n/tr.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:material_ui/material_ui.dart' show IconData, Icons;

/// The operating system of this device as paired devices and the mDNS
/// announcement tell it: `linux`, `windows`, `macos`, `android`, `ios`,
/// `fuchsia`, or `web` in a browser.
String ednaOperatingSystem() {
  if (kIsWeb) return 'web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.linux => 'linux',
    TargetPlatform.windows => 'windows',
    TargetPlatform.macOS => 'macos',
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    TargetPlatform.fuchsia => 'fuchsia',
  };
}

/// [os] as players know it; unknown values are shown as they are.
String operatingSystemName(final String os) => switch (os) {
  'linux' => 'Linux',
  'windows' => 'Windows',
  'macos' => 'macOS',
  'android' => 'Android',
  'ios' => 'iOS',
  'fuchsia' => 'Fuchsia',
  'web' => tr('Web browser'),
  _ => os,
};

IconData operatingSystemIcon(final String? os) => switch (os) {
  'linux' || 'windows' || 'macos' => Icons.computer,
  'android' || 'ios' => Icons.smartphone,
  'web' => Icons.public,
  _ => Icons.devices_outlined,
};

/// An operating system a peer told, `null` unless it is a short plain word.
String? normalizeOperatingSystem(final Object? os) {
  if (os is! String) return null;
  final trimmed = os.trim().toLowerCase();
  return RegExp(r'^[a-z0-9_.-]{1,32}$').hasMatch(trimmed) ? trimmed : null;
}
