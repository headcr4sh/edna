import 'dart:async' show Timer;

import 'package:edna/frontier/capi_model.dart' show shipTypeName;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/player_journal/status.dart' show PlayerLocation, Status;
import 'package:edna/ship/ship_model.dart' show ShipLoadout;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/version.dart' show ednaVersion;
import 'package:flutter/foundation.dart';

import 'x52_usb_stub.dart' if (dart.library.ffi) 'x52_usb_native.dart' as usb;

/// The multi-function display (MFD) and the button lights of a
/// Saitek/Logitech X52 or X52 Pro. With the player's leave, a server instance
/// on Linux greets the commander, then shows the current star system
/// (see [x52Wrap]), tells of a switch of ships, lights the buttons for the HUD mode
/// (see [x52HudLights]) and flashes them red while the game reports danger
/// (see [x52Danger]).
///
/// The stick is written with vendor requests over USB, as libx52 by
/// Nirenjan Krishnan does (credited in `bundledAssets`): no driver and no claim on the stick,
/// which keeps working as a joystick. On Windows the Logitech driver owns
/// the device; E.D.N.A. does not drive it there.
///
/// The stick cannot be asked which colours its buttons have: when E.D.N.A.
/// lets go of it, they get the colours they have after power-on, see
/// [X52Lights.normal].
class X52Display extends ChangeNotifier {
  X52Display({
    final X52Open? open,
    final String? Function()? system,
    final bool Function()? danger,
    final X52Lights Function()? lights,
    final ShipLoadout? Function()? ship,
    final Listenable? changes,
    this.retry = const Duration(seconds: 5),
    this.messageFor = const Duration(seconds: 10),
    this.flashEvery = const Duration(milliseconds: 500),
  }) : _open = open ?? usb.openX52,
       _system = system ?? (() => SessionStorage().currentGalaxySystem?.name),
       _danger = danger ?? (() => x52Danger(PlayerJournal().status)),
       _lights = lights ?? (() => x52HudLights(PlayerJournal().status)),
       _ship = ship ?? _currentShip,
       _changes =
           changes ?? Listenable.merge([SessionStorage(), PlayerJournal()]);

  static final X52Display instance = X52Display();

  /// Whether this platform can drive the display at all: Linux.
  static bool get supported => usb.x52Supported;

  final X52Open _open;
  final String? Function() _system;
  final bool Function() _danger;
  final X52Lights Function() _lights;
  final ShipLoadout? Function() _ship;
  final Listenable _changes;

  /// The ship flown, once the journal was read: the switches while it is
  /// read are history.
  static ShipLoadout? _currentShip() {
    final session = SessionStorage();
    return session.isLoading ? null : session.ship;
  }

  /// How long to wait before looking for the stick again.
  final Duration retry;

  /// How long a message stays on the display: the greeting, once per run of
  /// E.D.N.A., and the switch of ships. None if zero.
  final Duration messageFor;

  /// How long the buttons stay red, and dark, while flashing.
  final Duration flashEvery;

  X52Device? _device;
  Timer? _retryTimer, _messageTimer, _flashTimer;
  bool _enabled = false, _welcomed = false;

  /// How the buttons were last lit, `null` where unknown.
  X52Lights? _lit;

  /// The three lines of the message shown instead of the system, if any.
  List<String> Function()? _message;

  /// The last ship seen, to tell a switch; `null` while the journal is read,
  /// so that a new commander's ship is no switch.
  ShipLoadout? _lastShip;

  /// The lines as last written, `null` where unknown.
  final List<String?> _shown = [null, null, null];

  X52Status _status = X52Status.off;
  X52Status get status => _status;

  /// The name of the stick ([X52Status.ready]) or what went wrong.
  String? get detail => _detail;
  String? _detail;

  /// Shows the greeting, the current system and danger if [enabled]; lets go
  /// of the stick otherwise, with its display cleared and its buttons lit as
  /// normal.
  void configure({required final bool enabled}) {
    if (enabled == _enabled) return;
    _enabled = enabled;
    if (enabled) {
      _changes.addListener(_update);
      _connect();
    } else {
      _changes.removeListener(_update);
      _retryTimer?.cancel();
      _retryTimer = null;
      _messageTimer?.cancel();
      _messageTimer = null;
      _message = null;
      _stopFlashing();
      _light(X52Lights.normal);
      for (var line = 1; line <= 3; line++) {
        _write(line, '');
      }
      _disconnect(X52Status.off);
    }
  }

  void _connect() {
    if (!supported) return _set(X52Status.unsupported);
    final opened = _open();
    if (opened.device != null) return _connected(opened);
    _set(opened.status, opened.detail);
    _retryLater();
  }

  void _retryLater() {
    _retryTimer ??= Timer.periodic(retry, (_) {
      final again = _open();
      if (again.device == null) return _set(again.status, again.detail);
      _retryTimer?.cancel();
      _retryTimer = null;
      _connected(again);
    });
  }

  void _connected(final X52Opened opened) {
    _device = opened.device;
    _shown.fillRange(0, 3, null);
    _set(opened.status, opened.detail);
    if (!_welcomed) {
      _welcomed = true;
      _show(() => ['E.D.N.A.', 'v$ednaVersion', '>> o7 CMDR']);
    }
    _update();
  }

  /// Shows the [lines] for [messageFor] instead of the system; they are
  /// asked for again on every change.
  void _show(final List<String> Function() lines) {
    if (messageFor <= Duration.zero) return;
    _message = lines;
    _messageTimer?.cancel();
    _messageTimer = Timer(messageFor, () {
      _messageTimer = null;
      _message = null;
      _update();
    });
  }

  void _update() {
    final ship = _ship();
    final last = _lastShip;
    _lastShip = ship;
    if (ship?.shipId != null &&
        last?.shipId != null &&
        ship!.shipId != last!.shipId) {
      _show(
        () => [
          'SWITCHING SHIP',
          '< ${x52ShipName(last)}',
          if (_lastShip case final ship?) x52ShipName(ship) else '',
        ],
      );
    }
    final lines = _message?.call() ?? x52Wrap(_system() ?? '');
    for (var line = 1; line <= 3; line++) {
      _write(line, lines[line - 1]);
    }
    if (!_danger()) {
      _stopFlashing();
      _light(_lights());
    } else if (_flashTimer == null) {
      _flashTimer = Timer.periodic(flashEvery, (_) => _flash());
      _flash();
    }
  }

  /// Turns the buttons red, or dark; stops when the danger is over, as the
  /// game may have stopped writing its status.
  void _flash() {
    if (!_danger()) return _update();
    _light(_lit == X52Lights.red ? X52Lights.off : X52Lights.red);
  }

  void _stopFlashing() {
    _flashTimer?.cancel();
    _flashTimer = null;
  }

  /// Lights the buttons as [lights] says unless they are lit so already.
  void _light(final X52Lights lights) {
    if (lights != _lit && _send(x52LightCommands(lights))) _lit = lights;
  }

  /// Writes [text] to [line] unless it is there already.
  void _write(final int line, final String text) {
    final shown = x52Text(text);
    if (_device == null || _shown[line - 1] == shown) return;
    if (_send(x52LineCommands(line, shown))) _shown[line - 1] = shown;
  }

  /// Sends [commands] to the stick, if there is one. Returns whether they all
  /// went through.
  bool _send(final List<(int, int)> commands) {
    final device = _device;
    if (device == null) return false;
    try {
      for (final (index, value) in commands) {
        device.command(index, value);
      }
      return true;
    } on X52Exception catch (e) {
      // Unplugged, or taken away: looked for again, a little later.
      _disconnect(e.status, e.message);
      if (_enabled) _retryLater();
      return false;
    }
  }

  void _disconnect(final X52Status status, [final String? detail]) {
    _device?.close();
    _device = null;
    _lit = null;
    _shown.fillRange(0, 3, null);
    _set(status, detail);
  }

  void _set(final X52Status status, [final String? detail]) {
    if (status == _status && detail == _detail) return;
    _status = status;
    _detail = detail;
    notifyListeners();
  }
}

/// What the display calls [ship]: its ID, else its name, else its type.
String x52ShipName(final ShipLoadout ship) =>
    ship.ident ?? ship.name ?? shipTypeName(ship.ship);

/// How the buttons are lit for [status]: red in a ship with the HUD in
/// combat mode, as after power-on otherwise. The stick has no blue for the
/// analysis mode; its lights are red and green.
X52Lights x52HudLights(final Status status) =>
    status.online &&
        status.location == PlayerLocation.ship &&
        status.hudInCombatMode
    ? X52Lights.red
    : X52Lights.normal;

/// Whether [status] tells of danger worth flashing the buttons for: the
/// game's own danger flag, an interdiction, overheating, or low oxygen or
/// health on foot.
bool x52Danger(final Status status) =>
    status.online &&
    (status.inDanger ||
        status.beingInterdicted ||
        status.overHeating ||
        status.lowOxygen ||
        status.lowHealth);

/// How the display of the stick is doing.
enum X52Status {
  /// Not asked to show anything.
  off,

  /// Not on this platform, see [X52Display.supported].
  unsupported,

  /// No X52 is connected - or none can be seen.
  notFound,

  /// An X52 is connected, but E.D.N.A. may not write to it (udev).
  noAccess,

  /// Shown on the display.
  ready,

  /// Writing failed for another reason.
  failed,
}

/// An X52 opened for writing.
abstract interface class X52Device {
  /// Sends the vendor request `0x91` with [index] and [value]; throws an
  /// [X52Exception] if that fails.
  void command(int index, int value);

  void close();
}

/// Opens the first X52 there is: the device, or why there is none.
typedef X52Open = X52Opened Function();

typedef X52Opened = ({X52Device? device, X52Status status, String? detail});

class X52Exception implements Exception {
  const X52Exception(this.status, this.message);

  final X52Status status;
  final String message;

  @override
  String toString() => 'X52Exception($status, $message)';
}

/// The USB ids of the sticks with the display: X52 Pro, X52 (two revisions).
const int x52Vendor = 0x06a3;
const Set<int> x52Products = {0x0762, 0x0255, 0x075c};

/// Characters per line.
const int x52LineLength = 16;

/// The udev rule which lets the user at the seat write to the stick.
const String x52UdevRule =
    'SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="06a3", '
    'ATTR{idProduct}=="0762|0255|075c", TAG+="uaccess"';

/// [text] as the display can show it: printable ASCII, other characters as
/// `?`, at most [x52LineLength] of them; longer text ends in `...`.
String x52Text(final String text) {
  final chars = _x52Ascii(text).runes.toList();
  if (chars.length <= x52LineLength) return String.fromCharCodes(chars);
  return '${String.fromCharCodes(chars.take(x52LineLength - 3)).trimRight()}...';
}

/// [text] trimmed, as printable ASCII, other characters as `?`.
String _x52Ascii(final String text) => String.fromCharCodes([
  for (final rune in text.trim().runes)
    rune >= 0x20 && rune < 0x7f ? rune : 0x3f,
]);

/// [text] spread over the three lines, broken between words where it can be;
/// text longer than the display ends in `...`.
List<String> x52Wrap(final String text) {
  final lines = <String>[];
  var line = '';
  for (var word in _x52Ascii(text).split(RegExp(r'\s+'))) {
    if (line.isNotEmpty && line.length + 1 + word.length <= x52LineLength) {
      line += ' $word';
      continue;
    }
    if (line.isNotEmpty) lines.add(line);
    while (word.length > x52LineLength) {
      lines.add(word.substring(0, x52LineLength));
      word = word.substring(x52LineLength);
    }
    line = word;
  }
  lines.add(line);
  while (lines.length < 3) {
    lines.add('');
  }
  return [lines[0], lines[1], x52Text(lines.skip(2).join(' '))];
}

/// The vendor requests (index, value) which show [text] (see [x52Text]) on
/// [line] (1 to 3): the line is cleared, then written two characters at a
/// time, the first in the low byte.
List<(int, int)> x52LineCommands(final int line, final String text) {
  final index = switch (line) {
    1 => 0xd1,
    2 => 0xd2,
    3 => 0xd4,
    _ => throw ArgumentError.value(line, 'line', 'not 1 to 3'),
  };
  final codes = x52Text(text).codeUnits;
  return [
    (index | 0x08, 0),
    for (var i = 0; i < codes.length; i += 2)
      (index, codes[i] | (i + 1 < codes.length ? codes[i + 1] : 0x20) << 8),
  ];
}

/// How the buttons are lit.
enum X52Lights {
  /// As after power-on: the buttons green, fire and throttle lit.
  normal,

  /// The buttons red, fire and throttle lit.
  red,

  /// All dark.
  off,
}

/// The buttons with a red and a green light, by the bit of the red one; the
/// green one is the next bit.
const List<int> _x52Coloured = [
  0x02, 0x04, 0x06, 0x08, // A, B, D, E
  0x0a, 0x0c, 0x0e, // T1/T2, T3/T4, T5/T6
  0x10, 0x12, // POV 2, clutch (i)
];

/// The lights which are only on or off: fire, throttle.
const List<int> _x52Plain = [0x01, 0x14];

/// The vendor requests (index, value) which light the buttons as [lights]
/// says: index `0xb8`, the bit of the light in the high byte, 1 for on in
/// the low byte.
List<(int, int)> x52LightCommands(final X52Lights lights) {
  (int, int) led(final int bit, final bool on) =>
      (0xb8, (on ? 1 : 0) | bit << 8);
  final lit = lights != X52Lights.off;
  return [
    for (final red in _x52Coloured) ...[
      led(red, lights == X52Lights.red),
      led(red + 1, lights == X52Lights.normal),
    ],
    for (final bit in _x52Plain) led(bit, lit),
  ];
}
