import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'dark_mount_colours.dart' show isDarkMount;
import 'dark_mount_layout.dart';
import 'device_lights.dart';
import 'hid_descriptor.dart';
import 'hid_worker.dart';
import 'hidraw.dart';

/// Keep the entire probe (two USB feature reports per lamp) and all light
/// updates off Flutter's UI isolate. The same worker owns the open devices.
class BackgroundLampArray implements LightBackend<LampArrayDevice> {
  final _worker = HidWorker<LampArray>(LampArray.new);

  @override
  bool get breathes => false;

  @override
  bool get restoresOnClose => false;

  @override
  Future<List<LampArrayDevice>> devices() => _worker.run((a) => a.devices());

  @override
  Future<void> light(LampArrayDevice device, DeviceLight light) =>
      _worker.run((a) => a.light(device, light));

  @override
  Future<void> release(LampArrayDevice device) =>
      _worker.run((a) => a.release(device));

  @override
  Future<void> close() => _worker.close((a) => a.close());
}

/// The Dark Mount's HID LampArray interface. E.D.N.A. uses the device's
/// own reports for lamp IDs, channel levels and timing.
/// See doc/bequiet-dark-mount.md.
class LampArray implements LightBackend<LampArrayDevice> {
  LampArray({
    this.root = '/sys/class/hidraw',
    this.dev = '/dev',
    final HidPort Function(String node)? open,
  }) : _open = open ?? ((final node) => Hidraw.open(node, reportSize: 64));

  /// Where the kernel lists the hidraw devices, and where their device files
  /// are.
  final String root, dev;

  final HidPort Function(String node) _open;

  /// What was found at each hidraw device, by the name of its device file:
  /// LampArray devices, and the others, which are not asked again.
  final Map<String, _Array> _arrays = {};

  @override
  bool get breathes => false;

  @override
  bool get restoresOnClose => false;

  /// The LampArray devices. Throws a [LightException] where there are none,
  /// but some which E.D.N.A. may not open, with the vendor and product ID of
  /// one.
  @override
  Future<List<LampArrayDevice>> devices() async {
    final nodes = Hidraw.nodes(root);
    String? denied;
    for (final node in nodes) {
      final uevent = Hidraw.uevent(root, node);
      final known = _arrays[node];
      if (known != null && known.uevent == uevent) continue;
      if (known != null) _drop(node);
      if (!isDarkMount(uevent)) continue;
      final layout = _Layout.of(
        parseHidDescriptor(Hidraw.descriptor(root, node)),
      );
      if (layout == null) {
        _arrays[node] = _Array(uevent);
        continue;
      }
      final (:usb, :name) = Hidraw.identify(uevent, fallback: 'LampArray');
      final HidPort port;
      try {
        port = _open('$dev/$node');
      } on LightException catch (e) {
        // Asked again at the next scan: the player may be fixing it.
        if (e.status == LightStatus.noAccess) denied ??= usb;
        continue;
      }
      final array = _Array(uevent, port, layout);
      _arrays[node] = array;
      try {
        await _probe(array);
      } on LightException {
        array.lamps.clear();
      }
      // Let go meanwhile, see [close], or no lamps after all.
      if (!identical(_arrays[node], array) || array.lamps.isEmpty) {
        port.close();
        if (identical(_arrays[node], array)) _arrays[node] = _Array(uevent);
        continue;
      }
      var id = usb;
      for (var n = 2; _arrays.values.any((a) => a.device?.id == id); n++) {
        id = '$usb#$n';
      }
      array.device = LampArrayDevice(
        id: id,
        name: name,
        node: '$dev/$node',
        lampCount: array.lampCount,
        lamps: List.unmodifiable([
          for (final l in array.lamps) (id: l.id, x: l.x, y: l.y, edge: l.edge),
        ]),
      );
    }
    for (final node in [..._arrays.keys]) {
      if (!nodes.contains(node)) _drop(node);
    }
    final found = [for (final a in _arrays.values) ?a.device]
      ..sort((a, b) => a.name.compareTo(b.name));
    if (found.isEmpty && denied != null) {
      throw LightException(LightStatus.noAccess, denied);
    }
    return found;
  }

  /// Asks the device how many lamps it has, and each lamp where it is and
  /// what it is for.
  Future<void> _probe(final _Array array) async {
    final port = array.port!;
    final layout = array.layout!;
    final attributes = layout.get(port, layout.attributes);
    final count = array.lampCount = layout.value(
      attributes,
      layout.attributes,
      _lampCount,
    );
    final physical = DarkMountLayout.supports(count);
    array.minInterval = Duration(
      microseconds: layout.value(attributes, layout.attributes, _minInterval),
    );
    final lamps = <_Lamp>[];
    for (var id = 0; id < count && id < 4096; id++) {
      final request = layout.blank(layout.request);
      layout.put(request, layout.request, _lampId, id);
      port.setFeature(request);
      final r = layout.get(port, layout.response);
      int at(final int usage) => layout.value(r, layout.response, usage);
      if (at(_lampId) != id) continue;
      final purposes = at(_purposes);
      if (layout.has(layout.response, _programmable) &&
          at(_programmable) == 0) {
        continue;
      }
      // The highest level of each channel: 1 for a lamp only on or off.
      int levels(final int usage) =>
          layout.has(layout.response, usage) ? math.max(1, at(usage)) : 255;
      lamps.add(
        _Lamp(
          id,
          x: at(_positionX),
          y: at(_positionY),
          // ISO includes lamp 151, which is absent on ANSI keyboards.
          edge: physical
              ? DarkMountLayout.de.lamps[id]!.legend == null
              : purposes != 0 && purposes & _purposeControl == 0,
          red: levels(_redLevels),
          green: levels(_greenLevels),
          blue: levels(_blueLevels),
          intensity: levels(_intensityLevels),
        ),
      );
      // Others get a turn while a device with many lamps is asked.
      if (id % 16 == 15) await Future<void>.delayed(Duration.zero);
    }
    array.lamps
      ..clear()
      ..addAll(lamps);
  }

  @override
  Future<void> light(
    final LampArrayDevice device,
    final DeviceLight light,
  ) async {
    final array = _arrayOf(device);
    final port = array.port!;
    final layout = array.layout!;
    try {
      if (!array.host) {
        _autonomous(array, on: false);
        array.host = true;
        array.sent.clear();
        // HID Usage Tables §26.10.1: taking control freezes the existing
        // colours until the first update, after the minimum interval.
        array.sentAt = DateTime.now();
      }
      final changed = <_Lamp, int>{};
      for (final lamp in array.lamps) {
        final colour = light.lampColour(lamp.id, isEdge: lamp.edge);
        if (array.sent[lamp.id] != colour) changed[lamp] = colour;
      }
      if (changed.isEmpty) return;
      await array.wait();
      final colours = changed.values.toSet();
      if (colours.length == 1 &&
          layout.range != null &&
          changed.length == array.lamps.length) {
        _range(array, colours.single);
      } else {
        final lamps = changed.keys.toList();
        final capacity = layout.capacity;
        for (var i = 0; i < lamps.length; i += capacity) {
          final part = lamps.sublist(i, math.min(lamps.length, i + capacity));
          final report = layout.blank(layout.multi);
          layout
            ..put(report, layout.multi, _lampCount, part.length)
            ..put(
              report,
              layout.multi,
              _updateFlags,
              i + capacity >= lamps.length ? _updateComplete : 0,
            );
          for (var n = 0; n < part.length; n++) {
            final lamp = part[n];
            layout.put(report, layout.multi, _lampId, lamp.id, n);
            _channels(layout, report, layout.multi, lamp, changed[lamp]!, n);
          }
          port.setFeature(report);
        }
      }
      array.sent.addAll({
        for (final MapEntry(:key, :value) in changed.entries) key.id: value,
      });
      array.sentAt = DateTime.now();
    } on LightException {
      _drop(_node(device));
      rethrow;
    }
  }

  /// All lamps in [colour], with one report.
  void _range(final _Array array, final int colour) {
    final layout = array.layout!;
    final report = layout.blank(layout.range!);
    layout
      ..put(report, layout.range!, _updateFlags, _updateComplete)
      ..put(report, layout.range!, _lampIdStart, 0)
      ..put(
        report,
        layout.range!,
        _lampIdEnd,
        array.lamps.map((l) => l.id).reduce(math.max),
      );
    _channels(layout, report, layout.range!, array.lamps.first, colour, 0);
    array.port!.setFeature(report);
  }

  /// Writes [colour] as the levels of [lamp], at its [n]th place of
  /// [report].
  static void _channels(
    final _Layout layout,
    final List<int> report,
    final int reportId,
    final _Lamp lamp,
    final int colour,
    final int n,
  ) {
    int level(final int shift, final int levels) =>
        ((colour >> shift & 0xff) * levels / 255).round();
    layout
      ..put(report, reportId, _red, level(16, lamp.red), n)
      ..put(report, reportId, _green, level(8, lamp.green), n)
      ..put(report, reportId, _blue, level(0, lamp.blue), n)
      ..put(report, reportId, _intensity, lamp.intensity, n);
  }

  /// Lets the device light itself ([on]) or E.D.N.A. light it.
  static void _autonomous(final _Array array, {required final bool on}) {
    final layout = array.layout!;
    final report = layout.blank(layout.control);
    layout.put(report, layout.control, _autonomousMode, on ? 1 : 0);
    array.port!.setFeature(report);
  }

  @override
  Future<void> release(final LampArrayDevice device) async {
    final array = _arrays[_node(device)];
    if (array?.device != device || !array!.host) return;
    array
      ..host = false
      ..sent.clear();
    try {
      _autonomous(array, on: true);
    } on LightException {
      _drop(_node(device));
      rethrow;
    }
  }

  /// DeviceLights has already flushed the saved layout. Closing the handle
  /// in host mode leaves that frame on the keyboard. Switching back to
  /// autonomous mode here would immediately replace it with a firmware effect.
  @override
  Future<void> close() async {
    for (final array in _arrays.values) {
      array.port?.close();
    }
    _arrays.clear();
  }

  _Array _arrayOf(final LampArrayDevice device) {
    final array = _arrays[_node(device)];
    if (array?.port == null || array!.device != device) {
      throw const LightException(LightStatus.failed, 'unplugged');
    }
    return array;
  }

  static String _node(final LampArrayDevice device) =>
      device.node.substring(device.node.lastIndexOf('/') + 1);

  void _drop(final String node) {
    final array = _arrays.remove(node);
    if (array == null) return;
    try {
      if (array.host) _autonomous(array, on: true);
    } on LightException {
      // A disconnected device can no longer receive the handoff.
    } finally {
      array.port?.close();
    }
  }
}

/// Physical coordinates in micrometres, measured from the top left.
typedef LampPosition = ({int id, int x, int y, bool edge});

/// Layout reported by the keyboard. The HID worker keeps the native handles.
@immutable
class LampArrayDevice extends LightDevice {
  const LampArrayDevice({
    required super.id,
    required super.name,
    required this.node,
    required this.lampCount,
    required this.lamps,
  });

  /// Its hidraw device file, such as `/dev/hidraw8`.
  final String node;

  /// Includes lamps skipped because they are not programmable.
  final int lampCount;
  final List<LampPosition> lamps;
  int get edge => lamps.where((lamp) => lamp.edge).length;

  bool get knownLayout => DarkMountLayout.supports(lampCount);

  int keyCount(DarkMountLayout layout) => lamps
      .where(
        (lamp) =>
            !lamp.edge && (!knownLayout || layout.lamps.containsKey(lamp.id)),
      )
      .length;

  @override
  bool operator ==(final Object other) =>
      other is LampArrayDevice &&
      other.id == id &&
      other.node == node &&
      other.lampCount == lampCount &&
      listEquals(other.lamps, lamps);

  @override
  int get hashCode => Object.hash(id, node);
}

/// What was found at a hidraw device.
class _Array {
  _Array(this.uevent, [this.port, this.layout]);

  final String uevent;

  /// Open for a LampArray device, `null` for other devices.
  final HidPort? port;
  final _Layout? layout;
  LampArrayDevice? device;
  int lampCount = 0;
  final List<_Lamp> lamps = [];

  /// How long the device wants between updates.
  Duration minInterval = Duration.zero;
  DateTime? sentAt;

  /// Whether E.D.N.A. lights it (autonomous mode off).
  bool host = false;

  /// The colour last sent to each lamp, by its ID.
  final Map<int, int> sent = {};

  /// Waits until the device takes the next update.
  Future<void> wait() async {
    final at = sentAt;
    if (at == null || minInterval == Duration.zero) return;
    final left = minInterval - DateTime.now().difference(at);
    if (left > Duration.zero) await Future<void>.delayed(left);
  }
}

/// A lamp, as the device describes it.
class _Lamp {
  _Lamp(
    this.id, {
    required this.x,
    required this.y,
    required this.edge,
    required this.red,
    required this.green,
    required this.blue,
    required this.intensity,
  });

  final int id;

  /// Where it is, in micrometres from the top left.
  final int x, y;

  /// True for frame LEDs on either module.
  final bool edge;

  /// The highest level of each channel.
  final int red, green, blue, intensity;
}

/// Where the fields of the LampArray reports are, as the device's report
/// descriptor says.
class _Layout {
  _Layout._(this._fields);

  final Map<int, List<HidField>> _fields;
  late final int attributes, request, response, multi, control;
  int? range;

  /// How many lamps one multi-update report takes.
  int get capacity =>
      math.max(1, _fields[multi]!.where((f) => f.usage == _lampId).length);

  /// The layout of the LampArray in [fields], `null` if they have none, or
  /// not the reports needed.
  static _Layout? of(final List<HidField> fields) {
    final reports = <int, List<HidField>>{};
    for (final f in fields) {
      if (f.kind == HidReportKind.feature && f.application == _lampArray) {
        (reports[f.reportId] ??= []).add(f);
      }
    }
    int? find(final bool Function(Set<int> usages) test) {
      for (final MapEntry(:key, :value) in reports.entries) {
        if (test({for (final f in value) f.usage})) return key;
      }
      return null;
    }

    final attributes = find((u) => u.contains(_boundingWidth));
    final request = find((u) => u.length == 1 && u.contains(_lampId));
    final response = find((u) => u.contains(_positionX));
    final multi = find((u) => u.contains(_red) && !u.contains(_lampIdStart));
    final range = find((u) => u.contains(_lampIdStart));
    final control = find((u) => u.contains(_autonomousMode));
    if (attributes == null ||
        request == null ||
        response == null ||
        multi == null ||
        control == null) {
      return null;
    }
    return _Layout._(reports)
      ..attributes = attributes
      ..request = request
      ..response = response
      ..multi = multi
      ..range = range
      ..control = control;
  }

  /// Whether report [id] has a field of [usage].
  bool has(final int id, final int usage) =>
      _fields[id]!.any((f) => f.usage == usage);

  /// Report [id], all zero, with its number first, as hidraw takes it (0
  /// for devices which do not number their reports).
  List<int> blank(final int id) {
    final bits = _fields[id]!.map((f) => f.offset + f.size).reduce(math.max);
    return [id, ...List.filled((bits + 7) >> 3, 0)];
  }

  List<int> get(final HidPort port, final int id) {
    final length = blank(id).length;
    final answer = port.getFeature(id, length);
    return answer.length < length
        ? [...answer, ...List.filled(length - answer.length, 0)]
        : answer;
  }

  /// The [n]th field of [usage] in report [id], `null` if there is none.
  HidField? _field(final int id, final int usage, [final int n = 0]) {
    var i = 0;
    for (final f in _fields[id]!) {
      if (f.usage == usage && i++ == n) return f;
    }
    return null;
  }

  int value(final List<int> report, final int id, final int usage) {
    final field = _field(id, usage);
    return field == null ? 0 : readHidField(report, field, numbered: true);
  }

  void put(
    final List<int> report,
    final int id,
    final int usage,
    final int value, [
    final int n = 0,
  ]) {
    final field = _field(id, usage, n);
    if (field != null) {
      writeHidField(report, field, value, numbered: true);
    }
  }
}

// The usages of the Lighting and Illumination page (0x59) of the HID Usage
// Tables, as page << 16 | usage.
const int _lampArray = 0x590001;
const int _lampCount = 0x590003;
const int _boundingWidth = 0x590004;
const int _minInterval = 0x590008;
const int _lampId = 0x590021;
const int _positionX = 0x590023;
const int _positionY = 0x590024;
const int _purposes = 0x590026;
const int _redLevels = 0x590028;
const int _greenLevels = 0x590029;
const int _blueLevels = 0x59002a;
const int _intensityLevels = 0x59002b;
const int _programmable = 0x59002c;
const int _red = 0x590051;
const int _green = 0x590052;
const int _blue = 0x590053;
const int _intensity = 0x590054;
const int _updateFlags = 0x590055;
const int _lampIdStart = 0x590061;
const int _lampIdEnd = 0x590062;
const int _autonomousMode = 0x590071;

/// LampPurposes: a lamp for a key or button.
const int _purposeControl = 0x01;

/// LampUpdateFlags: the last report of an update.
const int _updateComplete = 0x01;
