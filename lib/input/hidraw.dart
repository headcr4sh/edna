import 'dart:io' show Directory, File, FileSystemException;

import 'package:flutter/foundation.dart';

import 'hidraw_stub.dart' if (dart.library.ffi) 'hidraw_native.dart' as native;

/// HID devices on Linux, through their hidraw device files: the keyboards
/// with QMK and VIA, LampArray devices and the display keys of the Dark
/// Mount.
abstract final class Hidraw {
  /// Whether this platform has hidraw: Linux.
  static bool get supported =>
      native.hidrawSupported &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.linux;

  /// Opens the hidraw device file [node], such as `/dev/hidraw8`, for
  /// reports of [reportSize] bytes without waiting; throws a
  /// `LightException` where it cannot.
  static HidPort open(final String node, {required final int reportSize}) =>
      native.openHidraw(node, reportSize);

  /// The names of the hidraw devices the kernel lists under [root], sorted.
  static List<String> nodes(final String root) {
    try {
      return [
        for (final entry in Directory(root).listSync())
          entry.path.substring(entry.path.lastIndexOf('/') + 1),
      ]..sort();
    } on FileSystemException {
      return const [];
    }
  }

  /// The HID report descriptor of [node] under [root]; empty if it cannot
  /// be read.
  static List<int> descriptor(final String root, final String node) {
    try {
      return File('$root/$node/device/report_descriptor').readAsBytesSync();
    } on FileSystemException {
      return const [];
    }
  }

  /// What the kernel says of [node] under [root]: another device with the
  /// same device file is another device.
  static String uevent(final String root, final String node) {
    try {
      return File('$root/$node/device/uevent').readAsStringSync().trim();
    } on FileSystemException {
      return '';
    }
  }

  /// The USB vendor and product ID (and serial number, if it has one) of a
  /// hidraw device as `vvvv:pppp[:serial]`, and its name, from its
  /// [uevent]; [fallback] names it where the kernel does not.
  static ({String usb, String name}) identify(
    final String uevent, {
    required final String fallback,
  }) {
    final values = {
      for (final line in uevent.split('\n'))
        if (line.indexOf('=') case final i when i > 0)
          line.substring(0, i): line.substring(i + 1),
    };
    final ids = (values['HID_ID'] ?? '').split(':');
    String hex(final int i) => i < ids.length && ids[i].length >= 4
        ? ids[i].substring(ids[i].length - 4).toLowerCase()
        : '0000';
    final serial = values['HID_UNIQ'] ?? '';
    final usb = '${hex(1)}:${hex(2)}';
    return (
      usb: serial.isEmpty ? usb : '$usb:$serial',
      name: values['HID_NAME'] ?? '$fallback $usb',
    );
  }
}

/// A hidraw device opened to send reports and read those that came.
abstract interface class HidPort {
  /// Sends [report] (without report number: 0), the report size given to
  /// [Hidraw.open], the rest zero; throws a `LightException` where that
  /// fails.
  void write(List<int> report);

  /// The next report the device sent; `null` if none is waiting.
  List<int>? read();

  /// Sends the feature report [report], its report number first.
  void setFeature(List<int> report);

  /// Asks for the feature report numbered [id], [length] bytes with the
  /// report number, which comes first in the answer.
  List<int> getFeature(int id, int length);

  void close();
}
