import 'dart:async' show FutureOr, Timer, unawaited;

import 'package:archive/archive.dart' show getCrc32;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart' show Logger;

import 'dark_mount_colours.dart' show isDarkMount;
import 'dark_mount_layout.dart';
import 'device_lights.dart' show DeviceLights, LightException, LightStatus;
import 'lamp_array.dart' show LampArrayDevice;
import 'display_keys.dart';
import 'input_bindings.dart' show InputBindings;
import 'hid_worker.dart';
import 'hidraw.dart';

final _log = Logger();

/// The eight display keys above the numpad of the Dark Mount keyboard of
/// be quiet! Each shows its assigned icon and can trigger a game action.
/// See doc/bequiet-dark-mount.md.
///
/// Linux only, through the hidraw device of the keyboard's vendor
/// interface (USB `373f:0001`, usage page `0xFF00`) and the protocol of be
/// quiet!'s IO Center, "QLink", as the community found it out (see
/// [QLink]). Only one program can have the keyboard: while IO Center has
/// it, E.D.N.A. waits.
///
/// The keyboard stores the pictures and sends the assigned keystrokes
/// itself. Update only changed assignments and leave them in place on exit.
class DarkMountKeys extends ChangeNotifier {
  DarkMountKeys({
    this.root = '/sys/class/hidraw',
    this.dev = '/dev',
    this._open,
    final Future<Uint8List> Function(DisplayKeyFunction function)? render,
    this.supported = true,
    this.rescan = const Duration(seconds: 5),
    this.keepAlive = const Duration(seconds: 1),
    this.answer = const Duration(milliseconds: 500),
  }) : _render = render ?? renderDisplayKey;

  static DarkMountKeys get instance => _instance;
  static DarkMountKeys _instance = DarkMountKeys(supported: Hidraw.supported);

  /// Tests may set another.
  @visibleForTesting
  static set instance(final DarkMountKeys keys) => _instance = keys;

  /// Where the kernel lists the hidraw devices, and where their device files
  /// are.
  final String root, dev;

  /// Whether this platform has hidraw.
  final bool supported;

  /// Check for device changes and keep the session alive during uploads.
  final Duration rescan, keepAlive;

  /// How long the keyboard may take to answer.
  final Duration answer;

  final HidPort Function(String node)? _open;
  final Future<Uint8List> Function(DisplayKeyFunction function) _render;
  InputBindings? _bindings;
  final _settings = EdnaAppSettings();

  bool _enabled = false;
  Timer? _rescanTimer;

  // Remember synced keys only while the same keyboard stays connected.
  // The keyboard needs no open USB session between edits.
  String? _node, _uevent;
  bool _setUp = false;
  final _programmed = <int, DisplayKeyShortcut>{};

  // The JPEG comment is written in the first chunk. On an interrupted
  // upload it can already match even though the image is incomplete.
  final _interrupted = <int>{};
  int _retries = 0;
  bool _queued = false;

  List<({DisplayKeyFunction function, DisplayKeyShortcut shortcut})>
  _assignments = const [];

  // Forget comparisons whenever we reconnect. Another program can have
  // replaced a picture even if the assignment hasn't changed.
  final _checked = <int, DisplayKeyFunction>{};

  /// One thing at a time with the keyboard.
  Future<void> _queue = Future.value();

  DarkMountStatus get status => _state;
  DarkMountStatus _state = DarkMountStatus.off;

  /// What went wrong, or the USB IDs of a keyboard E.D.N.A. may not open.
  String? get detail => _detail;
  String? _detail;

  DeviceLights<LampArrayDevice>? _lights;
  LampArrayDevice? _keyboard;
  DarkMountLayout? _layout;
  DarkMountLayout? get layout => _layout;

  void configure({
    required final bool enabled,
    InputBindings? bindings,
    DeviceLights<LampArrayDevice>? lights,
  }) {
    if (_lights != lights) {
      _lights?.removeListener(_keyboardChanged);
      _lights = lights;
      _lights?.addListener(_keyboardChanged);
      _keyboardChanged();
    }
    if (!enabled) {
      if (_enabled) _stop();
      return;
    }
    if (!supported) {
      _enabled = true;
      return _set(DarkMountStatus.unsupported);
    }
    if (_enabled && identical(_bindings, bindings)) return;
    if (!_enabled) _settings.addListener(_changed);
    _enabled = true;
    _bindings?.removeListener(_changed);
    _bindings = bindings;
    _bindings?.addListener(_changed);
    _changed();
    _scheduleScan();
  }

  // Only probe on a new LampArray connection. Repainting the editor,
  // changing a colour or turning assignments off must not reopen QLink.
  void _keyboardChanged() {
    final device = _lights?.devices.firstOrNull;
    if (identical(device, _keyboard)) return;
    if (_enabled && _keyboard != null) {
      _run(_forget);
      _scheduleScan();
    }
    _keyboard = device;
    _layout = null;
    if (!supported || device == null || !device.knownLayout) return;
    _run(() async {
      if (!identical(device, _keyboard)) return;
      try {
        final layout = await _readLayout(device.id);
        if (identical(device, _keyboard) && layout != null) {
          _layout = layout;
          notifyListeners();
        }
      } on LightException {
        // The layout selector remains available if QLink cannot answer.
      }
    });
  }

  /// Read the keyboard layout independently of any display key assignments.
  Future<DarkMountLayout?> _readLayout(String usb) async {
    bool matches(String uevent) =>
        Hidraw.identify(uevent, fallback: '').usb == usb;
    for (final node in Hidraw.nodes(root)) {
      final uevent = Hidraw.uevent(root, node);
      if (!matches(uevent) ||
          !_isQLink(uevent, Hidraw.descriptor(root, node))) {
        continue;
      }
      final link = _connect('$dev/$node', answer, _open);
      try {
        if (await link.open(keepAlive)) {
          return DarkMountLayout.fromReport(
            await link.request(QLink.keyboard, QLink.getLayout, const []),
          );
        }
      } finally {
        await link.close((q) => q.close());
      }
      break;
    }
    return null;
  }

  void _stop() {
    _bindings?.removeListener(_changed);
    _bindings = null;
    _assignments = const [];
    _enabled = false;
    _settings.removeListener(_changed);
    _rescanTimer?.cancel();
    _rescanTimer = null;
    _run(_forget);
    _set(DarkMountStatus.off);
  }

  /// Never reopen or reset keys that the player switched off.
  Future<void> close() {
    if (_enabled) _stop();
    _lights?.removeListener(_keyboardChanged);
    _lights = null;
    _keyboardChanged();
    return _queue;
  }

  /// Runs [task] after those before it.
  void _run(final FutureOr<void> Function() task) {
    _queue = _queue.then((_) => task()).catchError((final Object e) {
      _log.w('Dark Mount: $e');
    });
    unawaited(_queue);
  }

  void _changed() {
    if (!_enabled) return;
    final preset = _bindings?.preset;
    // Do not mistake a missing or still loading preset for eight empty keys.
    final assignments = [
      if (preset != null)
        for (final function in _settings.darkMountKeys)
          (
            function: function,
            shortcut:
                function.assignment(preset).shortcut ?? disabledDisplayKey,
          ),
    ];
    if (listEquals(_assignments, assignments)) return;
    _assignments = assignments;
    _scheduleScan();
  }

  /// Coalesce edits during a transfer. Retry incomplete keys after a delay
  /// instead of accumulating scans while the device is busy.
  void _scheduleScan() {
    if (!_enabled || _queued) return;
    _queued = true;
    _rescanTimer?.cancel();
    _run(() async {
      _queued = false;
      if (!_enabled) return;
      try {
        await _scan();
      } on LightException catch (e) {
        _set(DarkMountStatus.failed, e.detail);
      } finally {
        if (_enabled && !_queued) {
          _retries = status == DarkMountStatus.failed
              ? (_retries + 1).clamp(1, 5)
              : 0;
          final delay = rescan * (_retries == 0 ? 1 : 1 << (_retries - 1));
          _rescanTimer = Timer(delay, _scheduleScan);
        }
      }
    });
  }

  /// Open a short session only while applying changes.
  Future<void> _scan() async {
    if (!_enabled) return;
    if (_assignments.isEmpty) return _set(DarkMountStatus.waitingForBindings);
    if (_keyboard?.lampCount == DarkMountLayout.mainCount) {
      return _set(DarkMountStatus.noNumpad);
    }
    if (_node != null && Hidraw.uevent(root, _node!) != _uevent) _forget();
    // A rescan only checks for unplugging. No USB traffic while up to date.
    if (_setUp &&
        _assignments.indexed.every((entry) {
          final (i, assignment) = entry;
          return _checked[i] == assignment.function &&
              _programmed[i] == assignment.shortcut;
        })) {
      return _set(DarkMountStatus.ready);
    }
    String? denied;
    for (final node in Hidraw.nodes(root)) {
      if (!_enabled) return;
      final uevent = Hidraw.uevent(root, node);
      if (!_isQLink(uevent, Hidraw.descriptor(root, node))) continue;
      if (_node != node || _uevent != uevent) _forget();
      _node = node;
      _uevent = uevent;
      try {
        final link = _connect('$dev/$node', answer, _open);
        try {
          if (!await link.open(keepAlive)) {
            return _set(DarkMountStatus.otherApp);
          }
          await _program(link);
        } finally {
          await link.close((q) => q.close());
        }
      } on LightException catch (e) {
        if (e.status != LightStatus.noAccess) rethrow;
        denied = '373f:0001';
        continue;
      }
      return;
    }
    if (denied != null) return _set(DarkMountStatus.noAccess, denied);
    _set(DarkMountStatus.notFound);
  }

  static HidWorker<QLink> _connect(
    String path,
    Duration answer,
    HidPort Function(String)? open,
  ) {
    QLink connect(HidPort port) => QLink(port, answer: answer);
    if (open != null) return HidWorker.local(connect(open(path)));
    return HidWorker(() => connect(Hidraw.open(path, reportSize: 64)));
  }

  Future<void> _program(HidWorker<QLink> link) async {
    if (!_enabled || _assignments.isEmpty) return;
    // A rejected command affects only that key. A transport failure
    // invalidates the session and requires a fresh connection.
    final failures = <String>[];
    void failed(int index, LightException error) {
      if (error is _ImageWriteError) _interrupted.add(index);
      final problem = error is _ImageWriteError ? error.cause : error;
      final reason = 'B${index + 1} · ${problem.detail}';
      if (problem is! _ReplyError) throw LightException(problem.status, reason);
      failures.add(reason);
    }

    _setUp = false;
    final assignments = _assignments;
    bool current() => _enabled && identical(assignments, _assignments);
    for (var i = 0; i < assignments.length; i++) {
      if (!current()) return;
      final (:function, :shortcut) = assignments[i];
      final key = displayKeyId(i);
      if (_checked[i] != function) {
        final jpeg = await _render(function);
        if (!current()) return;
        _checked.remove(i);
        try {
          await link.syncImage(key, jpeg, _interrupted.contains(i));
          _interrupted.remove(i);
          _checked[i] = function;
        } on LightException catch (e) {
          failed(i, e);
        }
      }
      if (!current()) return;
      if (_programmed[i] == shortcut) continue;
      _programmed.remove(i);
      try {
        // Dark Mount Setup skips the write only for an exact match.
        final wanted = shortcut == disabledDisplayKey
            ? [key, 0, 0]
            : [key, 0, 1, shortcut.modifiers, shortcut.usage];
        final stored = await link.request(QLink.bindings, QLink.getBinding, [
          key,
          0,
        ]);
        if (!current()) return;
        if (!listEquals(stored, wanted)) {
          await link.request(QLink.bindings, QLink.setBinding, wanted);
        }
        _programmed[i] = shortcut;
      } on LightException catch (e) {
        failed(i, e);
      }
    }
    if (!current()) return;
    if (_programmed.isNotEmpty) {
      // Enable custom bindings only when necessary, as Dark Mount Setup does.
      final config = await link.request(
        QLink.bindings,
        QLink.getConfig,
        const [],
      );
      if (!current()) return;
      if (!listEquals(config, const [1])) {
        await link.request(QLink.bindings, QLink.setConfig, const [1]);
      }
      _setUp = true;
    }
    if (failures.isNotEmpty) {
      _set(DarkMountStatus.failed, failures.join(' / '));
    } else if (_enabled && !_queued) {
      _set(DarkMountStatus.ready);
    }
  }

  void _forget() {
    _node = _uevent = null;
    _setUp = false;
    _checked.clear();
    _programmed.clear();
  }

  void _set(final DarkMountStatus state, [final String? detail]) {
    if (state == _state && detail == _detail) return;
    if (!_enabled && state != DarkMountStatus.off) return;
    if (state == DarkMountStatus.failed) _log.w('Dark Mount: $detail');
    _state = state;
    _detail = detail;
    notifyListeners();
  }

  /// Whether a hidraw device is the vendor interface of the Dark Mount: be
  /// quiet!'s USB IDs, usage page `0xFF00`.
  static bool _isQLink(final String uevent, final List<int> descriptor) {
    if (!isDarkMount(uevent)) return false;
    for (var i = 0; i + 2 < descriptor.length; i++) {
      if (descriptor[i] == 0x06 &&
          descriptor[i + 1] == 0x00 &&
          descriptor[i + 2] == 0xff) {
        return true;
      }
    }
    return false;
  }
}

// Only capture the parameters of each operation in the worker message.
extension on HidWorker<QLink> {
  Future<bool> open(Duration keep) => run((q) => q.open(keep));

  Future<void> syncImage(int key, Uint8List jpeg, bool interrupted) => run(
    (q) => q.syncImage(key, jpeg, displayKeySize, interrupted: interrupted),
  );

  Future<List<int>> request(int feature, int command, List<int> data) =>
      run((q) => q.request(feature, command, data));
}

/// How the display keys are doing.
enum DarkMountStatus {
  off,
  unsupported,
  notFound,
  noAccess,

  /// Another program, such as IO Center, has the keyboard.
  otherApp,

  /// The numpad with the display keys is not attached.
  noNumpad,
  waitingForBindings,
  ready,
  failed,
}

/// How many display keys the numpad has.
const int displayKeyCount = 8;

/// The number the keyboard knows display key [i] by, left to right, top row
/// first.
int displayKeyId(final int i) => 0x6d + i;

/// A failed command on an otherwise live link. Transport errors instead
/// invalidate the entire session, including failures during an image write.
class _ReplyError extends LightException {
  const _ReplyError(String reason) : super(LightStatus.failed, reason);
}

class _ImageWriteError extends LightException {
  _ImageWriteError(this.cause) : super(cause.status, cause.detail);
  final LightException cause;
}

/// The protocol of IO Center with the keyboards of be quiet!, as the
/// community found it out (OnyxIO, darkmount-linux-oss, OverMount; see
/// doc/bequiet-dark-mount.md): messages of
/// `[status][request][feature][command][data…]`, in reports of 64 bytes
/// of `[length][sequence][session][up to 59 bytes][CRC-16/MODBUS]`.
class QLink {
  QLink(this._port, {required this.answer});
  final HidPort _port;
  final Duration answer;
  LightException? _heartbeatError;

  int session = 0;
  int _request = 0;

  /// Frames of a message which go on in the next.
  final List<int> _partial = [];
  int _nextFrame = 0;

  Timer? _timer;
  final _heartbeat = Stopwatch();
  Duration _interval = Duration.zero;
  bool _waiting = false;

  // Features and commands.
  static const int root = 0x01;
  static const int openSession = 0x01;
  static const int closeSession = 0x02;
  static const int keepAlive = 0x03;
  static const int keyboard = 0x07;
  static const int getLayout = 0x01;
  static const int bindings = 0x11;
  static const int setBinding = 0x02;
  static const int getConfig = 0x04;
  static const int setConfig = 0x05;
  static const int getBinding = 0x06;
  static const int numpad = 0x20;
  static const int setImage = 0x02;
  static const int getImage = 0x03;

  /// The most of a message one report carries.
  static const int framePayload = 59;

  /// The most of a picture one request carries.
  static const int imageChunk = 1024;

  Future<bool> open(Duration keepEvery) async {
    const nonce = [0x34, 0x12, 0, 0];
    final opened = await request(root, openSession, [...nonce, 1]);
    if (opened.length < 6 ||
        !listEquals(opened.take(4).toList(), nonce) ||
        opened[4] == 0) {
      throw const LightException(LightStatus.failed, 'invalid session');
    }
    session = opened[4];
    _interval = opened.length > 6 && opened[6] <= 1
        ? const Duration(milliseconds: 400)
        : keepEvery;
    _heartbeat.start();
    _timer = Timer.periodic(_interval, (timer) {
      if (_waiting) return;
      try {
        _keepAlive();
      } on LightException catch (e) {
        timer.cancel();
        _heartbeatError = e;
      }
    });
    return opened[5] == 1;
  }

  /// Send between requests as well as when idle. A large upload must not
  /// queue the heartbeat behind all eight images or split a USB message.
  void _keepAlive() {
    if (_heartbeat.isRunning && _heartbeat.elapsed >= _interval) {
      _send(root, keepAlive, const []);
      _heartbeat.reset();
    }
  }

  int _send(int feature, int command, List<int> data) {
    _request = _request % 127 + 1;
    for (final frame in frames(session, [
      0,
      _request,
      feature,
      command,
      ...data,
    ])) {
      _port.write(frame);
    }
    return _request;
  }

  Future<List<int>> request(int feature, int command, List<int> data) async {
    if (_heartbeatError case final error?) throw error;
    _keepAlive();
    final id = _send(feature, command, data);
    final elapsed = Stopwatch()..start();
    _waiting = true;
    try {
      while (true) {
        final message = _poll(id, feature, command);
        if (message != null) {
          // GetBinding reports status 5 for a key without a stored mapping.
          if (feature == bindings && command == getBinding && message[0] == 5) {
            return const [];
          }
          if (message[0] != 0) {
            throw _ReplyError('status ${message[0]} for $feature/$command');
          }
          return message.sublist(4);
        }
        if (elapsed.elapsed >= answer) {
          throw LightException(
            LightStatus.failed,
            'no answer for $feature/$command',
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    } finally {
      _waiting = false;
    }
  }

  /// The Dark Mount Setup JPEG identifier. Its COM segment follows SOI.
  /// The CRC covers the original, untagged JPEG, including SOI.
  static List<int> _identifier(Uint8List jpeg) {
    final checksum = getCrc32(jpeg);
    return [
      0xff,
      0xd8,
      0xff,
      0xfe,
      0,
      16,
      ...'darkmount'.codeUnits,
      1,
      ..._u32(checksum).reversed,
    ];
  }

  /// The firmware returns only the nine-byte device header at offset zero.
  /// Read the JPEG comment separately, and only if the header matches.
  Future<void> syncImage(
    int key,
    Uint8List jpeg,
    int side, {
    required bool interrupted,
  }) async {
    if (jpeg.length < 2 || jpeg[0] != 0xff || jpeg[1] != 0xd8) {
      throw const LightException(LightStatus.failed, 'invalid display JPEG');
    }
    final id = [key & 0xff, key >> 8];
    final marker = _identifier(jpeg);
    final length = 9 + marker.length + jpeg.length - 2;
    if (length > 32768) {
      throw const LightException(LightStatus.failed, 'display JPEG too large');
    }
    final header = [
      ..._u32(length),
      side & 0xff,
      side >> 8,
      side & 0xff,
      side >> 8,
      3,
    ];
    Future<bool> matches(int offset, List<int> expected) async {
      final current = await request(numpad, getImage, [
        ...id,
        ..._u32(offset),
        ..._u32(expected.length),
      ]);
      if (current.length != expected.length) {
        throw const _ReplyError('incomplete image identifier');
      }
      return listEquals(current, expected);
    }

    if (!interrupted &&
        await matches(0, header) &&
        await matches(header.length, marker)) {
      return;
    }

    Future<void> write(int offset, List<int> bytes) async {
      try {
        await request(numpad, setImage, [...id, ..._u32(offset), ...bytes]);
      } on LightException catch (e) {
        throw _ImageWriteError(e);
      }
    }

    await write(0, header);
    final tagged = [...marker, ...jpeg.skip(2)];
    for (var at = 0; at < tagged.length; at += imageChunk) {
      final end = (at + imageChunk).clamp(0, tagged.length);
      await write(header.length + at, tagged.sublist(at, end));
    }
  }

  static List<int> _u32(final int v) => [
    v & 0xff,
    v >> 8 & 0xff,
    v >> 16 & 0xff,
    v >> 24 & 0xff,
  ];

  /// Only the current request can have a reply pending. Discard delayed
  /// replies (including heartbeats) before their sequence number is reused.
  List<int>? _poll(int id, int feature, int command) {
    for (var i = 0; i < 64; i++) {
      final report = _port.read();
      if (report == null) break;
      final message = take(report);
      if (message == null || message.length < 4) continue;
      if (message[1] == id && message[2] == feature && message[3] == command) {
        return message;
      }
    }
    return null;
  }

  /// Adds a report to the message under way; the whole message once its
  /// last report came, `null` before, and for reports which are not sound.
  List<int>? take(final List<int> report) {
    if (report.length < 64 ||
        report[0] < 2 ||
        report[0] > 61 ||
        crc(report.sublist(0, 62)) != (report[62] | report[63] << 8)) {
      _partial.clear();
      _nextFrame = 0;
      return null;
    }
    final sequence = report[1] & 0x7f;
    if (sequence == 0) {
      _partial.clear();
    } else if (sequence != _nextFrame) {
      _partial.clear();
      _nextFrame = 0;
      return null;
    }
    _partial.addAll(report.sublist(3, report[0] + 1));
    if (report[1] & 0x80 != 0) {
      _nextFrame = sequence + 1;
      return null;
    }
    _nextFrame = 0;
    final message = [..._partial];
    _partial.clear();
    return message;
  }

  /// [message] in reports for [session].
  static List<List<int>> frames(final int session, final List<int> message) {
    final frames = <List<int>>[];
    for (var at = 0, n = 0; at < message.length || n == 0; n++) {
      final end = at + framePayload < message.length
          ? at + framePayload
          : message.length;
      final frame = List.filled(64, 0);
      frame[0] = 2 + end - at;
      frame[1] = (n & 0x7f) | (end < message.length ? 0x80 : 0);
      frame[2] = session;
      frame.setRange(3, 3 + end - at, message.sublist(at, end));
      final sum = crc(frame.sublist(0, 62));
      frame[62] = sum & 0xff;
      frame[63] = sum >> 8;
      frames.add(frame);
      at = end;
    }
    return frames;
  }

  /// CRC-16/MODBUS.
  static int crc(final List<int> bytes) {
    var crc = 0xffff;
    for (final b in bytes) {
      crc ^= b;
      for (var i = 0; i < 8; i++) {
        crc = crc & 1 != 0 ? crc >> 1 ^ 0xa001 : crc >> 1;
      }
    }
    return crc;
  }

  Future<void> close() async {
    _timer?.cancel();
    _heartbeat.stop();
    try {
      if (session != 0) await request(root, closeSession, const []);
    } finally {
      _port.close();
    }
  }
}
