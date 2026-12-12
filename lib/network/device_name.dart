import 'package:edna/host_environment.dart' show HostEnvironment;
import 'dart:io' show Platform;

import 'package:device_info_plus/device_info_plus.dart';

/// What a device is called when nobody named it: the name its user gave it, if
/// the platform tells (Android, iOS, macOS, Windows), else its host name.
///
/// `localhost` is no name - Android reports it as the host name.
Future<String> defaultDeviceName() async {
  final candidates = <String?>[];
  try {
    final info = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      final android = await info.androidInfo;
      candidates
        ..add(android.name)
        ..add('${android.manufacturer} ${android.model}');
    } else if (Platform.isIOS) {
      candidates.add((await info.iosInfo).name);
    } else if (Platform.isMacOS) {
      final mac = await info.macOsInfo;
      candidates
        ..add(mac.computerName)
        ..add(mac.hostName);
    } else if (Platform.isWindows) {
      candidates.add((await info.windowsInfo).computerName);
    }
  } on Object {
    // No plugin (tests) or the platform refuses: fall back to the host name.
  }
  try {
    candidates.add(HostEnvironment.hostname());
  } on Object {
    // Some containers have none.
  }
  for (final candidate in candidates) {
    final name = candidate?.trim();
    if (name != null && name.isNotEmpty && name.toLowerCase() != 'localhost') {
      return name;
    }
  }
  return 'E.D.N.A. device';
}

/// The longest device name E.D.N.A. keeps.
const int maxDeviceNameLength = 64;

/// [input] as a device name: trimmed and not too long, `null` if nothing is
/// left.
String? normalizeDeviceName(final String? input) {
  final name = input?.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (name == null || name.isEmpty) return null;
  return name.length > maxDeviceNameLength
      ? name.substring(0, maxDeviceNameLength)
      : name;
}
