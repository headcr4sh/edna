import 'dart:io'
    show Directory, File, FileMode, FileSystemEntity, FileSystemException;

import 'device_lights.dart';
import 'razer_chroma.dart';

/// Razer devices on Linux, through the files the OpenRazer kernel driver
/// (credited in `bundledAssets`) offers in sysfs, which the user at the
/// computer may write when in the group `plugdev`; its daemon is not needed.
/// Every device and every lighting zone the driver offers an effect for is
/// lit; a zone without breathing shows the first colour of it.
class RazerSysfs implements LightBackend<RazerDevice> {
  RazerSysfs({this.root = '/sys/bus/hid/drivers'});

  final String root;

  /// What was read of each device's directory: its name and serial are only
  /// asked of the device once.
  final Map<String, RazerDevice?> _known = {};

  static final _hidName = RegExp(
    r'^[0-9A-F]{4}:([0-9A-F]{4}):([0-9A-F]{4})\.[0-9A-F]+$',
  );

  /// The lighting of a charging dock while charging, not of the device.
  static const _chargingZones = {
    'charging_',
    'fast_charging_',
    'fully_charged_',
  };

  /// The lighting before cannot be read back: the device keeps the HUD
  /// colour, or Synapse lights the kind again when the session ends.
  @override
  Future<void> release(final RazerDevice device) async {}

  @override
  bool get breathes => true;

  @override
  bool get restoresOnClose => false;

  @override
  Future<void> close() async {}

  /// The devices with lights, by name; `null` if no driver of OpenRazer is
  /// loaded. The interfaces of one device count once.
  @override
  Future<List<RazerDevice>?> devices() async {
    final List<FileSystemEntity> drivers;
    try {
      drivers = [
        for (final entry in Directory(root).listSync())
          if (_base(entry.path).startsWith('razer')) entry,
      ]..sort((a, b) => a.path.compareTo(b.path));
    } on FileSystemException {
      return null;
    }
    if (drivers.isEmpty) return null;
    final byId = <String, RazerDevice>{};
    final seen = <String>{};
    for (final driver in drivers) {
      final List<FileSystemEntity> entries;
      try {
        // In order: of a device's interfaces, the first is the one lit.
        entries = Directory(driver.path).listSync()
          ..sort((a, b) => a.path.compareTo(b.path));
      } on FileSystemException {
        continue;
      }
      for (final entry in entries) {
        final path = entry.path;
        if (_hidName.firstMatch(_base(path)) == null) continue;
        seen.add(path);
        final device = _known.putIfAbsent(path, () => _read(path));
        if (device != null) byId.putIfAbsent(device.id, () => device);
      }
    }
    _known.removeWhere((final path, _) => !seen.contains(path));
    return byId.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  RazerDevice? _read(final String path) {
    final Set<String> files;
    try {
      files = {for (final file in Directory(path).listSync()) _base(file.path)};
    } on FileSystemException {
      return null;
    }
    const static = 'matrix_effect_static';
    final zones = [
      for (final file in files)
        if (file.endsWith(static))
          file.substring(0, file.length - static.length),
    ]..removeWhere(_chargingZones.contains);
    if (zones.isEmpty) return null;
    final ids = _hidName.firstMatch(_base(path))!;
    final usb = '${ids[1]}:${ids[2]}'.toLowerCase();
    final serial = _text('$path/device_serial');
    final name = _text('$path/device_type');
    return RazerDevice(
      id: serial.isEmpty ? usb : serial,
      name: name.isEmpty ? 'Razer $usb' : name,
      zones: [
        for (final zone in zones..sort())
          RazerZone(
            '$path/$zone',
            breathes: files.contains('${zone}matrix_effect_breath'),
          ),
      ],
    );
  }

  @override
  Future<void> light(final RazerDevice device, final DeviceLight light) async {
    try {
      for (final zone in device.zones) {
        _lightZone(zone, light);
      }
    } on FileSystemException catch (e) {
      // Unplugged, most likely, where not denied: found again, or not, by
      // the next scan.
      throw _denied(e)
          ? const LightException(LightStatus.noAccess)
          : LightException(LightStatus.failed, e.osError?.message ?? e.message);
    }
  }

  void _lightZone(final RazerZone zone, final DeviceLight light) {
    final first = _rgb(light.colour);
    final second = light.second == null ? null : _rgb(light.second!);
    if (light.breathes && zone.breathes) {
      // Two colours where the device can, one where it cannot - and none
      // where it cannot breathe after all.
      for (final bytes in [
        if (second != null) [...first, ...second],
        first,
      ]) {
        try {
          return write(zone.file('breath'), bytes);
        } on FileSystemException catch (e) {
          if (_denied(e)) rethrow;
        }
      }
    }
    write(zone.file('static'), first);
  }

  /// EPERM, EACCES: not in the group of the driver's files.
  static bool _denied(final FileSystemException e) =>
      e.osError?.errorCode == 1 || e.osError?.errorCode == 13;

  static List<int> _rgb(final int argb) => [
    (argb >> 16) & 0xff,
    (argb >> 8) & 0xff,
    argb & 0xff,
  ];

  /// Writes [bytes] to the driver's [file]; throws a [FileSystemException]
  /// where that fails. Opened for writing only: the driver's files cannot be
  /// read, and [FileMode.write] would open them for reading too.
  void write(final String file, final List<int> bytes) =>
      File(file).writeAsBytesSync(bytes, mode: FileMode.writeOnly);

  static String _text(final String file) {
    try {
      return File(file).readAsStringSync().trim();
    } on FileSystemException {
      return '';
    }
  }

  static String _base(final String path) =>
      path.substring(path.lastIndexOf('/') + 1);
}
