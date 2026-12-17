import 'dart:async' show Timer, unawaited;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart' show Logger;

import 'device_lights.dart' show LightException, LightStatus;
import 'display_keys.dart';
import 'edna_actions.dart' show EdnaActions;
import 'action_emitter.dart' show ActionException;
import 'game_action.dart' show GameAction;
import 'hidraw.dart';

final _log = Logger();

/// The eight display keys above the numpad of the Dark Mount keyboard of
/// be quiet!: each shows a state of the ship from the game's status file,
/// and pressing it triggers the action of the game which changes it. See
/// doc/bequiet-dark-mount.md.
///
/// Linux only, through the hidraw device of the keyboard's vendor
/// interface (USB `373f:0001`, usage page `0xFF00`) and the protocol of be
/// quiet!'s IO Center, "QLink", as the community found it out (see
/// [QLink]). Only one program can have the keyboard: while IO Center has
/// it, E.D.N.A. waits.
///
/// The keys get E.D.N.A.'s pictures, one at a time and only when one
/// changes, as the keyboard keeps them in its flash memory. What the keys
/// did before (their bindings) is read first, kept in the preferences, and
/// set again when E.D.N.A. lets the keyboard go; their pictures are not:
/// IO Center sets them again.
class DarkMountKeys extends ChangeNotifier {
  DarkMountKeys({
    this.root = '/sys/class/hidraw',
    this.dev = '/dev',
    final HidPort Function(String node)? open,
    final Future<Uint8List> Function(DisplayKeyFace face)? render,
    final List<DisplayKeyFunction> Function()? functions,
    final Status Function()? status,
    final int Function()? accent,
    final int Function()? danger,
    final void Function(GameAction action)? trigger,
    final Listenable? changes,
    this.supported = true,
    this.rescan = const Duration(seconds: 5),
    this.pollEvery = const Duration(milliseconds: 20),
    this.keepAlive = const Duration(seconds: 1),
    this.settle = const Duration(milliseconds: 300),
    this.answer = const Duration(milliseconds: 500),
  }) : _open = open ?? ((final node) => Hidraw.open(node, reportSize: 64)),
       _render = render ?? renderDisplayKey,
       _functions = functions ?? (() => EdnaAppSettings().darkMountKeys),
       _status = status ?? (() => PlayerJournal().status),
       _accent = accent ?? (() => HudColors().accent.toARGB32()),
       _danger = danger ?? (() => EdnaTheme.danger.toARGB32()),
       _trigger = trigger ?? _triggerInGame,
       _changes =
           changes ??
           Listenable.merge([PlayerJournal(), EdnaAppSettings(), HudColors()]);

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

  /// How often to look for the keyboard, to read what it sent, and to tell
  /// it E.D.N.A. is still there.
  final Duration rescan, pollEvery, keepAlive;

  /// How long the ship's state has to stay before a key gets its picture:
  /// states which come and go at once do not wear the keyboard's flash.
  final Duration settle;

  /// How long the keyboard may take to answer.
  final Duration answer;

  final HidPort Function(String node) _open;
  final Future<Uint8List> Function(DisplayKeyFace face) _render;
  final List<DisplayKeyFunction> Function() _functions;
  final Status Function() _status;
  final int Function() _accent, _danger;
  final void Function(GameAction action) _trigger;
  final Listenable _changes;

  bool _enabled = false;
  Timer? _rescanTimer, _pollTimer, _keepAliveTimer, _settleTimer;

  /// The keyboard, while E.D.N.A. has it.
  QLink? _link;
  String? _node, _uevent;

  /// Whether the session is the active one; else another program has it.
  bool _active = false;

  /// Whether the keys were set up: bindings set, presses reported.
  bool _setUp = false;

  /// Each key's picture last sent, by its number.
  final Map<int, DisplayKeyFace> _shown = {};

  /// One thing at a time with the keyboard.
  Future<void> _queue = Future.value();

  DarkMountStatus get status => _state;
  DarkMountStatus _state = DarkMountStatus.off;

  /// What went wrong, or the USB IDs of a keyboard E.D.N.A. may not open.
  String? get detail => _detail;
  String? _detail;

  /// What each key shows now.
  List<DisplayKeyFace> get faces {
    final functions = _functions();
    final status = _status();
    return [
      for (var i = 0; i < displayKeyCount; i++)
        DisplayKeyFace(
          i < functions.length ? functions[i] : DisplayKeyFunction.none,
          (i < functions.length ? functions[i] : DisplayKeyFunction.none)
              .stateIn(status),
          _accent(),
          _danger(),
        ),
    ];
  }

  void configure({required final bool enabled}) {
    if (enabled == _enabled) return;
    _enabled = enabled;
    if (enabled) {
      if (!supported) return _set(DarkMountStatus.unsupported);
      _changes.addListener(_changed);
      _rescanTimer = Timer.periodic(rescan, (_) => _run(_scan));
      _run(_scan);
    } else {
      _changes.removeListener(_changed);
      for (final timer in [_rescanTimer, _settleTimer]) {
        timer?.cancel();
      }
      _rescanTimer = _settleTimer = null;
      _run(_letGo);
      _set(DarkMountStatus.off);
    }
  }

  /// Runs [task] after those before it.
  void _run(final Future<void> Function() task) {
    _queue = _queue.then((_) => task()).catchError((final Object e) {
      _log.w('Dark Mount: $e');
    });
    unawaited(_queue);
  }

  void _changed() {
    if (!_enabled) return;
    _settleTimer?.cancel();
    _settleTimer = Timer(settle, () => _run(_paint));
  }

  /// Looks for the keyboard; takes it where found, when no other program
  /// has it.
  Future<void> _scan() async {
    if (!_enabled) return;
    if (_link != null) {
      // Unplugged, or another device under its device file now.
      if (Hidraw.uevent(root, _node!) != _uevent) {
        await _letGo(restore: false);
      } else if (!_active) {
        return _activate();
      } else {
        return;
      }
    }
    String? denied;
    for (final node in Hidraw.nodes(root)) {
      final uevent = Hidraw.uevent(root, node);
      if (!_isQLink(uevent, Hidraw.descriptor(root, node))) continue;
      final HidPort port;
      try {
        port = _open('$dev/$node');
      } on LightException catch (e) {
        if (e.status == LightStatus.noAccess) denied ??= '373f:0001';
        continue;
      }
      _link = QLink(port, answer: answer, onNotice: _notice);
      _node = node;
      _uevent = uevent;
      _pollTimer = Timer.periodic(pollEvery, (_) => _poll());
      try {
        final opened = await _link!.request(
          QLink.root,
          QLink.openSession,
          const [0x34, 0x12, 0x00, 0x00, 0x01],
          session: 0,
        );
        if (opened == null || opened.length < 6) {
          throw const LightException(LightStatus.failed, 'no answer');
        }
        _link!.session = opened[4];
        _active = opened[5] == 1;
        final timeout = opened.length > 6 ? opened[6] : 2;
        _keepAliveTimer = Timer.periodic(
          timeout > 1 ? keepAlive : const Duration(milliseconds: 400),
          (_) => _run(_keepSessionAlive),
        );
        if (!_active) return _set(DarkMountStatus.otherApp);
        return await _activate();
      } on LightException catch (e) {
        await _letGo(restore: false);
        return _set(DarkMountStatus.failed, e.detail);
      }
    }
    if (denied != null) return _set(DarkMountStatus.noAccess, denied);
    _set(DarkMountStatus.notFound);
  }

  /// Sets the keys up once E.D.N.A.'s session is the active one.
  Future<void> _activate() async {
    final link = _link!;
    if (!_active) {
      final info = await link.request(QLink.root, QLink.activeSession, []);
      _active = info != null && info.isNotEmpty && info[0] == link.session;
      if (!_active) return _set(DarkMountStatus.otherApp);
    }
    final numpad = await link.request(QLink.numpad, QLink.numpadState, []);
    if (numpad == null || numpad.isEmpty || numpad[0] != 1) {
      return _set(DarkMountStatus.noNumpad);
    }
    final settings = EdnaAppSettings();
    final saved = {...settings.darkMountBindings};
    for (var i = 0; i < displayKeyCount; i++) {
      final key = [displayKeyId(i), 0];
      final name = '${displayKeyId(i)}';
      if (!saved.containsKey(name)) {
        final binding = await link.request(
          QLink.bindings,
          QLink.getBinding,
          key,
        );
        if (binding == null) {
          throw const LightException(LightStatus.failed, 'no binding');
        }
        saved[name] = binding;
        // Kept before it is changed: set again even after a crash.
        settings.darkMountBindings = saved;
      }
      // "Disable": no key press for the computer, the press is reported.
      await link.request(QLink.bindings, QLink.setBinding, [...key, 0, 0]);
    }
    await link.request(QLink.macros, QLink.startRecording, const [8, 9, 0xb]);
    _setUp = true;
    _shown.clear();
    _set(DarkMountStatus.ready);
    await _paint();
  }

  Future<void> _keepSessionAlive() async {
    final link = _link;
    if (link == null) return;
    try {
      await link.request(QLink.root, QLink.keepAlive, const [], wait: false);
    } on LightException {
      await _letGo(restore: false);
      _set(DarkMountStatus.notFound);
    }
  }

  /// Sends the pictures of the keys which changed.
  Future<void> _paint() async {
    final link = _link;
    if (link == null || !_setUp) return;
    final faces = this.faces;
    for (var i = 0; i < faces.length; i++) {
      if (_shown[i] == faces[i]) continue;
      final jpeg = await _render(faces[i]);
      if (!identical(_link, link) || !_setUp) return;
      try {
        await link.sendImage(displayKeyId(i), jpeg, displayKeySize);
        _shown[i] = faces[i];
      } on LightException catch (e) {
        _shown.remove(i);
        _set(DarkMountStatus.failed, e.detail);
        return;
      }
    }
    _set(DarkMountStatus.ready);
  }

  void _poll() {
    try {
      _link?.poll();
    } on LightException {
      _run(() async {
        await _letGo(restore: false);
        _set(DarkMountStatus.notFound);
      });
    }
  }

  /// What the keyboard says by itself: a display key pressed, or the
  /// session given to E.D.N.A.
  void _notice(final int feature, final int command, final List<int> data) {
    if (feature == QLink.bindings && command == QLink.actionFired) {
      if (data.isEmpty) return;
      final i = data[0] - displayKeyId(0);
      if (i < 0 || i >= displayKeyCount || !_setUp) return;
      final functions = _functions();
      final action = i < functions.length ? functions[i].action : null;
      if (action != null) _trigger(action);
    } else if (feature == QLink.root && command == QLink.sessionChanged) {
      if (!_active && _link != null) _run(_activate);
    }
    // Key presses while recording, and everything else: not kept.
  }

  /// Gives the keys their bindings back and closes the keyboard; [restore]
  /// only where it is still there.
  Future<void> _letGo({final bool restore = true}) async {
    final link = _link;
    _pollTimer?.cancel();
    _keepAliveTimer?.cancel();
    _pollTimer = _keepAliveTimer = null;
    _link = null;
    _node = _uevent = null;
    _shown.clear();
    final wasSetUp = _setUp;
    _setUp = _active = false;
    if (link == null) return;
    if (restore && wasSetUp) {
      try {
        await link.request(QLink.macros, QLink.stopRecording, const []);
        final settings = EdnaAppSettings();
        final saved = {...settings.darkMountBindings};
        for (final MapEntry<String, List<int>>(:key, :value)
            in saved.entries.toList()) {
          final id = int.tryParse(key);
          // The binding as read, for the key it was read for.
          if (id != null && value.length >= 3) {
            await link.request(QLink.bindings, QLink.setBinding, [
              id,
              0,
              ...value.sublist(2),
            ]);
          }
          saved.remove(key);
        }
        settings.darkMountBindings = saved;
      } on LightException {
        // Unplugged: set again next time.
      }
    }
    link.close();
  }

  void _set(final DarkMountStatus state, [final String? detail]) {
    if (state == _state && detail == _detail) return;
    if (!_enabled && state != DarkMountStatus.off) return;
    _state = state;
    _detail = detail;
    notifyListeners();
  }

  static void _triggerInGame(final GameAction action) {
    unawaited(
      EdnaActions().trigger(action).catchError((final Object e) {
        if (e is! ActionException) throw e;
        _log.i('Dark Mount: ${e.message}');
      }),
    );
  }

  /// Whether a hidraw device is the vendor interface of the Dark Mount: be
  /// quiet!'s USB IDs, usage page `0xFF00`.
  static bool _isQLink(final String uevent, final List<int> descriptor) {
    if (!uevent.toUpperCase().contains('HID_ID=0003:0000373F:00000001')) {
      return false;
    }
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
  ready,
  failed,
}

/// How many display keys the numpad has.
const int displayKeyCount = 8;

/// The number the keyboard knows display key [i] by, left to right, top row
/// first.
int displayKeyId(final int i) => 0x6d + i;

/// The protocol of IO Center with the keyboards of be quiet!, as the
/// community found it out (OnyxIO, darkmount-linux-oss, OverMount; see
/// doc/bequiet-dark-mount.md): messages of
/// `[status][request][feature][command][data…]`, in reports of 64 bytes
/// of `[length][sequence][session][up to 59 bytes][CRC-16/MODBUS]`.
class QLink {
  QLink(this._port, {required this.answer, required this.onNotice});

  final HidPort _port;
  final Duration answer;

  /// Messages the keyboard sends by itself: feature, command, data.
  final void Function(int feature, int command, List<int> data) onNotice;

  int session = 0;
  int _request = 0;

  /// Frames of a message which go on in the next.
  final List<int> _partial = [];

  /// Answers read while waiting for another.
  final Map<int, List<int>> _answers = {};

  // Features and commands.
  static const int root = 0x01;
  static const int openSession = 0x01;
  static const int sessionChanged = 0x01;
  static const int keepAlive = 0x03;
  static const int activeSession = 0x06;
  static const int bindings = 0x11;
  static const int setBinding = 0x02;
  static const int actionFired = 0x02;
  static const int getBinding = 0x06;
  static const int macros = 0x12;
  static const int startRecording = 0x09;
  static const int stopRecording = 0x0a;
  static const int numpad = 0x20;
  static const int numpadState = 0x01;
  static const int setImage = 0x02;

  /// The most of a message one report carries.
  static const int framePayload = 59;

  /// The most of a picture one request carries.
  static const int imageChunk = 248;

  /// Sends a request and waits for its answer, unless not to [wait]: the
  /// answer's data, `null` if none came in time. Throws a
  /// [LightException] where the keyboard refuses, or cannot be written.
  Future<List<int>?> request(
    final int feature,
    final int command,
    final List<int> data, {
    final int? session,
    final bool wait = true,
  }) async {
    _request = _request % 255 + 1;
    final id = _request;
    for (final frame in frames(session ?? this.session, [
      0,
      id,
      feature,
      command,
      ...data,
    ])) {
      _port.write(frame);
    }
    if (!wait) return null;
    final deadline = DateTime.now().add(answer);
    while (true) {
      poll();
      final message = _answers.remove(id);
      if (message != null) {
        if (message[0] != 0) {
          throw LightException(
            LightStatus.failed,
            'status ${message[0]} for $feature/$command',
          );
        }
        return message.sublist(4);
      }
      if (DateTime.now().isAfter(deadline)) return null;
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  /// Sends a picture for display key [key]: its size and format, then the
  /// JPEG, in pieces of [imageChunk] bytes.
  Future<void> sendImage(
    final int key,
    final Uint8List jpeg,
    final int side,
  ) async {
    final stream = [
      ..._u32(9 + jpeg.length),
      side & 0xff,
      side >> 8,
      side & 0xff,
      side >> 8,
      3, // JPEG
      ...jpeg,
    ];
    for (var offset = 0; offset < stream.length; offset += imageChunk) {
      final end = offset + imageChunk < stream.length
          ? offset + imageChunk
          : stream.length;
      final answer = await request(numpad, setImage, [
        key & 0xff,
        key >> 8,
        ..._u32(offset),
        ...stream.sublist(offset, end),
      ]);
      if (answer == null) {
        throw const LightException(LightStatus.failed, 'picture not taken');
      }
    }
  }

  static List<int> _u32(final int v) => [
    v & 0xff,
    v >> 8 & 0xff,
    v >> 16 & 0xff,
    v >> 24 & 0xff,
  ];

  /// Reads what the keyboard sent: answers are kept for [request], the
  /// rest goes to [onNotice].
  void poll() {
    for (List<int>? report; (report = _port.read()) != null;) {
      final message = take(report!);
      if (message == null || message.length < 4) continue;
      if (message[1] == 0) {
        onNotice(message[2], message[3], message.sublist(4));
      } else {
        _answers[message[1]] = message;
      }
    }
  }

  /// Adds a report to the message under way; the whole message once its
  /// last report came, `null` before, and for reports which are not sound.
  List<int>? take(final List<int> report) {
    if (report.length < 64 || report[0] < 2 || report[0] > 61) return null;
    if (crc(report.sublist(0, 62)) != (report[62] | report[63] << 8)) {
      _partial.clear();
      return null;
    }
    if (report[1] & 0x7f == 0) _partial.clear();
    _partial.addAll(report.sublist(3, report[0] + 1));
    if (report[1] & 0x80 != 0) return null;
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

  void close() => _port.close();
}
