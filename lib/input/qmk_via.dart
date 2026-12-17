import 'dart:io' show Directory, File, FileSystemException, sleep;

import 'package:edna/l10n/tr.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color, HSVColor;

import 'device_lights.dart';
import 'qmk_hidraw_stub.dart'
    if (dart.library.ffi) 'qmk_hidraw_native.dart'
    as hidraw;

/// Keyboards with the QMK firmware and VIA turned on in it, on Linux,
/// through the hidraw device of their raw HID interface (usage page
/// `0xFF60`, usage `0x61`), as the VIA app reaches them; see
/// doc/qmk-via.md.
///
/// Each light group the keyboard answers for (see [QmkGroup]) is lit on its
/// own and can be left alone. What E.D.N.A. sets is not saved on the
/// keyboard: VIA's save command is never sent. The lighting before is read
/// first and set again when E.D.N.A. lets the group go; unplugged, the
/// keyboard has its own lighting back anyway. VIA has no breathing in two
/// colours, so E.D.N.A. lets the keyboard breathe itself.
class QmkVia implements LightBackend<QmkLights> {
  QmkVia({
    this.root = '/sys/class/hidraw',
    this.dev = '/dev',
    final HidPort Function(String node)? open,
    this.answer = const Duration(milliseconds: 300),
    this.poll = const Duration(milliseconds: 1),
  }) : _open = open ?? hidraw.openHidraw;

  /// Whether this platform has hidraw: Linux.
  static bool get supported =>
      hidraw.hidrawSupported &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.linux;

  /// Where the kernel lists the hidraw devices, and where their device files
  /// are.
  final String root, dev;

  final HidPort Function(String node) _open;

  /// How long a keyboard may take to answer, and how often to look whether
  /// it has.
  final Duration answer, poll;

  /// What was found at each hidraw device, by the name of its device file:
  /// keyboards with VIA, and the others, which are not asked again.
  final Map<String, _Keyboard> _keyboards = {};

  /// How each light group was lit before E.D.N.A. lit it, and how E.D.N.A.
  /// last lit it, by [LightDevice.id].
  final Map<String, QmkValues> _before = {}, _sent = {};

  @override
  bool get breathes => false;

  @override
  bool get restoresOnClose => true;

  /// The light groups of the keyboards with VIA, by keyboard. Throws a
  /// [LightException] where there are none, but keyboards with VIA which
  /// E.D.N.A. may not open, with the vendor and product ID of one.
  @override
  Future<List<QmkLights>> devices() async {
    var nodes = const <String>[];
    try {
      nodes = [
        for (final entry in Directory(root).listSync())
          entry.path.substring(entry.path.lastIndexOf('/') + 1),
      ]..sort();
    } on FileSystemException {
      // No hidraw: no keyboards.
    }
    String? denied;
    for (final node in nodes) {
      final uevent = _text('$root/$node/device/uevent');
      final known = _keyboards[node];
      if (known != null && known.uevent == uevent) continue;
      if (known != null) _drop(node);
      if (uevent.isEmpty || !_isVia('$root/$node/device/report_descriptor')) {
        _keyboards[node] = _Keyboard(uevent);
        continue;
      }
      final (:usb, :name) = _identify(uevent);
      final HidPort port;
      try {
        port = _open('$dev/$node');
      } on LightException catch (e) {
        // Asked again at the next scan: the player may be fixing it.
        if (e.status == LightStatus.noAccess) denied ??= usb;
        continue;
      }
      final keyboard = _Keyboard(uevent, port);
      _keyboards[node] = keyboard;
      try {
        await _probe(keyboard, '$dev/$node', usb, name);
      } on LightException {
        // Gone again, or no VIA after all.
      }
      // Let go meanwhile, see [close]: asked again next time.
      if (!identical(_keyboards[node], keyboard)) {
        port.close();
        continue;
      }
      if (keyboard.groups.isEmpty) {
        port.close();
        _keyboards[node] = _Keyboard(uevent);
      }
    }
    for (final node in [..._keyboards.keys]) {
      if (!nodes.contains(node)) _drop(node);
    }
    final found = [for (final k in _keyboards.values) ...k.groups]
      ..sort((a, b) => a.name.compareTo(b.name));
    if (found.isEmpty && denied != null) {
      throw LightException(LightStatus.noAccess, denied);
    }
    return found;
  }

  /// Asks the keyboard for its version of the protocol and for each light
  /// group, as the [keyboard]'s groups.
  Future<void> _probe(
    final _Keyboard keyboard,
    final String node,
    final String usb,
    final String name,
  ) async {
    final port = keyboard.port!;
    final version = await _ask(port, [_getProtocolVersion]);
    if (version == null || version.length < 3) return;
    if ((version[1] << 8 | version[2]) < viaMinProtocol) return;
    // Two keyboards of a kind without serial numbers: the second as #2.
    var id = usb;
    for (var n = 2; _keyboards.values.any((k) => k.id == id); n++) {
      id = '$usb#$n';
    }
    keyboard.id = id;
    for (final group in QmkGroup.values) {
      Future<int?> value(final int value, [final int at = 3]) async {
        final answer = await _ask(port, [_getValue, group.channel, value]);
        return answer == null || answer[0] == _unhandled ? null : answer[at];
      }

      final brightness = await value(_brightness);
      if (brightness == null) continue;
      final effect = await value(_effect);
      final hue = group.coloured ? await value(_colour) : null;
      final saturation = group.coloured ? await value(_colour, 4) : null;
      final lights = QmkLights(
        id: '$id/${group.name}',
        name: name,
        group: group,
        node: node,
      );
      // Read again after being unplugged, it may be E.D.N.A.'s own.
      _before.putIfAbsent(
        lights.id,
        () => QmkValues(
          effect ?? group.still,
          hue ?? 0,
          saturation ?? 0,
          brightness,
        ),
      );
      keyboard.groups.add(lights);
    }
  }

  /// Sends [request] and waits for its answer: the reports which start
  /// with the request, or with [_unhandled] and go on as the request does.
  /// `null` if none came in time.
  Future<List<int>?> _ask(final HidPort port, final List<int> request) async {
    _drain(port);
    port.write(request);
    final deadline = DateTime.now().add(answer);
    while (true) {
      for (List<int>? report; (report = port.read()) != null;) {
        if (report!.length >= request.length &&
            (report[0] == request[0] || report[0] == _unhandled) &&
            listEquals(report.sublist(1, request.length), request.sublist(1))) {
          return report;
        }
      }
      if (DateTime.now().isAfter(deadline)) return null;
      await Future<void>.delayed(poll);
    }
  }

  /// Reads the answers no one waits for: those to the values set.
  static int _drain(final HidPort port) {
    var count = 0;
    while (port.read() != null) {
      count++;
    }
    return count;
  }

  @override
  Future<void> light(final QmkLights lights, final DeviceLight light) async {
    final hsv = HSVColor.fromColor(Color(light.colour));
    final brightness = (hsv.value * 255).round();
    final sent = _sent[lights.id];
    // Dark: the colour stays, for the next flash.
    final (hue, saturation) = brightness == 0 && sent != null
        ? (sent.hue, sent.saturation)
        : ((hsv.hue / 360 * 256).round() % 256, (hsv.saturation * 255).round());
    _set(lights, QmkValues(lights.group.still, hue, saturation, brightness));
  }

  /// Sets the values of [lights] which differ from those last sent, the
  /// effect first, the brightness last.
  void _set(final QmkLights lights, final QmkValues values) {
    final keyboard = _keyboards[_node(lights)];
    final port = keyboard?.port;
    if (port == null || !keyboard!.groups.contains(lights)) {
      throw const LightException(LightStatus.failed, 'unplugged');
    }
    final sent = _sent[lights.id];
    final channel = lights.group.channel;
    final coloured = lights.group.coloured;
    try {
      _drain(port);
      if (values.effect != sent?.effect) {
        port.write([_setValue, channel, _effect, values.effect]);
      }
      if (coloured &&
          (values.hue != sent?.hue || values.saturation != sent?.saturation)) {
        port.write([
          _setValue,
          channel,
          _colour,
          values.hue,
          values.saturation,
        ]);
      }
      if (values.brightness != sent?.brightness) {
        port.write([_setValue, channel, _brightness, values.brightness]);
      }
      _sent[lights.id] = values;
    } on LightException {
      _sent.remove(lights.id);
      _drop(_node(lights));
      rethrow;
    }
  }

  /// Lights [lights] as before, if E.D.N.A. lit it: colour and brightness
  /// first, then the effect, which may turn it off. Returns the number of
  /// answers to expect.
  int _restore(final QmkLights lights) {
    final before = _before[lights.id];
    if (before == null || _sent.remove(lights.id) == null) return 0;
    final port = _keyboards[_node(lights)]?.port;
    if (port == null) return 0;
    final channel = lights.group.channel;
    if (lights.group.coloured) {
      port.write([_setValue, channel, _colour, before.hue, before.saturation]);
    }
    port
      ..write([_setValue, channel, _brightness, before.brightness])
      ..write([_setValue, channel, _effect, before.effect]);
    return lights.group.coloured ? 3 : 2;
  }

  @override
  Future<void> release(final QmkLights lights) async {
    try {
      _restore(lights);
    } on LightException {
      _drop(_node(lights));
      rethrow;
    }
  }

  /// Lights every group as before and closes the keyboards. Waits a little
  /// for their answers: a keyboard whose answers no one reads waits for
  /// each, and does not see its keys meanwhile.
  @override
  Future<void> close() async {
    for (final keyboard in _keyboards.values) {
      final port = keyboard.port;
      if (port == null) continue;
      var expected = 0;
      try {
        for (final lights in keyboard.groups) {
          expected += _restore(lights);
        }
      } on LightException {
        continue;
      }
      for (var waited = 0; expected > 0 && waited < 100; waited += 2) {
        try {
          expected -= _drain(port);
        } on LightException {
          break;
        }
        if (expected > 0) sleep(const Duration(milliseconds: 2));
      }
    }
    for (final node in [..._keyboards.keys]) {
      _drop(node);
    }
    _before.clear();
  }

  /// The name of the device file of [lights]' keyboard.
  static String _node(final QmkLights lights) =>
      lights.node.substring(lights.node.lastIndexOf('/') + 1);

  /// Forgets the keyboard at [node]: unplugged, or another device now.
  void _drop(final String node) {
    final keyboard = _keyboards.remove(node);
    if (keyboard == null) return;
    keyboard.port?.close();
    for (final lights in keyboard.groups) {
      _sent.remove(lights.id);
    }
  }

  /// Whether the HID report descriptor in [file] has the raw HID interface
  /// of QMK: usage page `0xFF60`, then usage `0x61`.
  static bool _isVia(final String file) {
    final List<int> bytes;
    try {
      bytes = File(file).readAsBytesSync();
    } on FileSystemException {
      return false;
    }
    int find(final List<int> part, final int from) {
      for (var i = from; i + part.length <= bytes.length; i++) {
        if (listEquals(bytes.sublist(i, i + part.length), part)) return i;
      }
      return -1;
    }

    final page = find(const [0x06, 0x60, 0xff], 0);
    return page >= 0 && find(const [0x09, 0x61], page + 3) >= 0;
  }

  /// The USB vendor and product ID (and serial number, if it has one) of a
  /// hidraw device, and its name, from its `uevent`.
  static ({String usb, String name}) _identify(final String uevent) {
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
      name: values['HID_NAME'] ?? 'QMK $usb',
    );
  }

  static String _text(final String file) {
    try {
      return File(file).readAsStringSync().trim();
    } on FileSystemException {
      return '';
    }
  }
}

/// A hidraw device opened to send reports and read those that came.
abstract interface class HidPort {
  /// Sends [report], [viaReportSize] bytes, the rest zero; throws a
  /// [LightException] where that fails.
  void write(List<int> report);

  /// The next report the device sent; `null` if none is waiting.
  List<int>? read();

  void close();
}

/// What was found at a hidraw device.
class _Keyboard {
  _Keyboard(this.uevent, [this.port]);

  /// What the kernel says of the device: another device with the same
  /// device file is another keyboard.
  final String uevent;

  /// Open for a keyboard with VIA, `null` for other devices.
  final HidPort? port;

  /// Its USB vendor and product ID, serial number or number among those of
  /// its kind: the start of the IDs of its [groups].
  String? id;

  final List<QmkLights> groups = [];
}

/// The bytes of a report of VIA, either way.
const int viaReportSize = 32;

/// The first version of VIA's protocol with the channels of [QmkGroup]
/// (QMK 0.19, 2022).
const int viaMinProtocol = 12;

// Commands, values and the answer to what the keyboard does not know, as
// QMK's quantum/via.h names them.
const int _getProtocolVersion = 0x01;
const int _setValue = 0x07;
const int _getValue = 0x08;
const int _unhandled = 0xff;
const int _brightness = 1;
const int _effect = 2;
const int _colour = 4;

/// The light groups of QMK, by the channel VIA reaches them on.
enum QmkGroup {
  /// Single-colour lights under the keys (QMK's Backlight).
  backlight(1, coloured: false, still: 0),

  /// A strip of RGB LEDs in one colour, often under the keyboard (QMK's RGB
  /// Light).
  underglow(2, coloured: true, still: 1),

  /// An RGB LED for every key (QMK's RGB Matrix).
  rgbMatrix(3, coloured: true, still: 1),

  /// A single-colour LED for every key (QMK's LED Matrix).
  ledMatrix(5, coloured: false, still: 1);

  const QmkGroup(this.channel, {required this.coloured, required this.still});

  final int channel;

  /// Whether it has colours, else only brightness.
  final bool coloured;

  /// Its effect without animation: no breathing for the backlight, a solid
  /// colour for the others.
  final int still;

  /// As VIA calls it.
  String get label => switch (this) {
    backlight => tr('Backlight'),
    underglow => tr('Underglow'),
    rgbMatrix => tr('RGB matrix'),
    ledMatrix => tr('LED matrix'),
  };

  String get description => switch (this) {
    backlight => tr(
      'Lights under the keys in one colour: E.D.N.A. sets how bright they are.',
    ),
    underglow => tr('A strip of coloured lights, often under the keyboard.'),
    rgbMatrix => tr(
      'A coloured light under every key: E.D.N.A. lights them all in one colour.',
    ),
    ledMatrix => tr(
      'A light for every key in one colour: E.D.N.A. sets how bright they are.',
    ),
  };
}

/// A light group of a keyboard with VIA.
@immutable
class QmkLights extends LightDevice {
  const QmkLights({
    required super.id,
    required super.name,
    required this.group,
    required this.node,
  });

  final QmkGroup group;

  /// The hidraw device file of its keyboard, such as `/dev/hidraw8`.
  final String node;

  /// The keyboard it belongs to: the start of its [id].
  String get keyboard => id.substring(0, id.lastIndexOf('/'));

  @override
  String get label => group.label;

  @override
  bool operator ==(final Object other) =>
      other is QmkLights && other.id == id && other.node == node;

  @override
  int get hashCode => Object.hash(id, node);
}

/// How a light group is lit, as VIA sets it: the effect (0 is off, for all
/// but the backlight), hue and saturation (0 to 255), and brightness (0 to
/// 255).
@immutable
class QmkValues {
  const QmkValues(this.effect, this.hue, this.saturation, this.brightness);

  final int effect, hue, saturation, brightness;

  @override
  bool operator ==(final Object other) =>
      other is QmkValues &&
      other.effect == effect &&
      other.hue == hue &&
      other.saturation == saturation &&
      other.brightness == brightness;

  @override
  int get hashCode => Object.hash(effect, hue, saturation, brightness);
}
