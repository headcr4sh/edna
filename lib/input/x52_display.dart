import 'dart:async' show Timer;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/frontier/capi_model.dart' show shipTypeName;
import 'package:edna/exploration/hyperspace_leg.dart'
    show HyperspaceLeg, hyperspaceCountdownDuration, hyperspaceJumpDuration;
import 'package:edna/l10n/dates.dart'
    show TimeDisplay, formatCountdown, gameYearOffset;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/station/landing_pad.dart'
    show LandingPadAssignment, dockingTimeLeft;
import 'package:edna/ship/ship_model.dart' show ShipLoadout;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/version.dart' show ednaVersion;
import 'package:flutter/foundation.dart';

import 'x52_mode.dart' show X52ModeSelector;
import 'x52_usb_stub.dart' if (dart.library.ffi) 'x52_usb_native.dart' as usb;

/// The multi-function display (MFD) and the button lights of a
/// Saitek/Logitech X52 or X52 Pro. With the player's leave, a server instance
/// on Linux greets the commander, then shows the current star system
/// (see [x52Wrap]) - or the jump in progress ([x52JumpLines]), the docking
/// with the assigned pad and where it is ([x52DockingLines]), the station
/// docked at -, tells of a switch of ships, lights the buttons in the
/// colours the player chose and flashes them red while the game reports
/// danger (see [x52Danger]). Its clock and date follow the time E.D.N.A. shows,
/// the game's or the device's, the same in every mode (see
/// [x52ClockCommands]); lights and display follow the mode selected on the
/// stick, see [X52ModeSelector].
///
/// The stick is written with vendor requests over USB, as libx52 by
/// Nirenjan Krishnan does (credited in `bundledAssets`): no driver and no claim on the stick,
/// which keeps working as a joystick. On Windows the Logitech driver owns
/// the device; E.D.N.A. does not drive it there.
///
/// The button lights keep their last state when E.D.N.A. releases the stick.
/// The MFD backlight has its own brightness and optional timeout.
class X52Display extends ChangeNotifier {
  X52Display({
    final X52Open? open,
    final String? Function()? system,
    final bool Function()? danger,
    final LandingPadAssignment? Function()? docking,
    final bool Function()? autodocking,
    final bool Function()? landingGearDown,
    final HyperspaceLeg? Function()? jumpingTo,
    final String? Function()? dockedAt,
    final ShipLoadout? Function()? ship,
    final Map<X52Light, X52Colour> Function()? colours,
    final int Function()? brightness,
    final int Function()? backlightTimeout,
    final TimeDisplay Function()? timeDisplay,
    final DateTime Function()? now,
    final bool Function()? shift,
    final void Function(bool down)? shiftKey,
    final Listenable? changes,
    this.retry = const Duration(seconds: 5),
    this.messageFor = const Duration(seconds: 10),
    this.flashEvery = const Duration(milliseconds: 500),
  }) : _open = open ?? usb.openX52,
       _system = system ?? (() => SessionStorage().currentGalaxySystem?.name),
       _danger = danger ?? (() => x52Danger(PlayerJournal().status)),
       _docking = docking ?? _currentDocking,
       _autodocking =
           autodocking ?? (() => SessionStorage().dockingTracker.autodocking),
       _landingGearDown =
           landingGearDown ?? (() => PlayerJournal().status.landingGearDown),
       _jumpingTo = jumpingTo ?? _currentJump,
       _dockedAt = dockedAt ?? _currentStation,
       _ship = ship ?? _currentShip,
       _colours =
           colours ?? (() => EdnaAppSettings().x52Colours(_selectedMode())),
       _brightness =
           brightness ??
           (() => EdnaAppSettings().x52Brightness(_selectedMode())),
       _backlightTimeout =
           backlightTimeout ??
           (() => EdnaAppSettings().x52BacklightTimeout(_selectedMode())),
       _timeDisplay = timeDisplay ?? (() => EdnaAppSettings().timeDisplay),
       _now = now ?? DateTime.now,
       _shift =
           shift ??
           (() =>
               X52ModeSelector.instance.pinkie &&
               EdnaAppSettings().x52PinkieShift(_selectedMode())),
       _shiftKey = shiftKey ?? usb.x52ShiftKey,
       _changes =
           changes ??
           Listenable.merge([
             SessionStorage(),
             PlayerJournal(),
             EdnaAppSettings(),
             X52ModeSelector.instance,
           ]);

  /// The one which drives the stick.
  static X52Display get instance => _instance;
  static X52Display _instance = X52Display();

  /// Tests may set another.
  @visibleForTesting
  static set instance(final X52Display display) => _instance = display;

  /// Whether this platform can drive the display at all: Linux.
  static bool get supported => usb.x52Supported;

  final X52Open _open;
  final String? Function() _system;
  final bool Function() _danger;
  final LandingPadAssignment? Function() _docking;
  final bool Function() _autodocking;
  final bool Function() _landingGearDown;
  final HyperspaceLeg? Function() _jumpingTo;
  final String? Function() _dockedAt;
  final ShipLoadout? Function() _ship;
  final Map<X52Light, X52Colour> Function() _colours;
  final int Function() _brightness;
  final int Function() _backlightTimeout;
  final TimeDisplay Function() _timeDisplay;
  final DateTime Function() _now;

  /// Whether the pinkie switch holds Shift now, and how Shift is held.
  final bool Function() _shift;
  final void Function(bool down) _shiftKey;
  final Listenable _changes;

  /// The mode selected on the stick; the first while that is not known.
  static X52Mode _selectedMode() =>
      X52ModeSelector.instance.mode ?? X52Mode.one;

  /// Where the ship jumps to, while it does: not the player's carrier.
  static HyperspaceLeg? _currentJump() {
    final session = SessionStorage();
    final jump = session.isLoading ? null : session.hyperspaceJump;
    return jump?.carrier == null ? jump : null;
  }

  /// The station the ship is docked at, while it is.
  static String? _currentStation() {
    final session = SessionStorage();
    if (session.isLoading || !PlayerJournal().status.docked) return null;
    return session.docked?.localised('StationName');
  }

  /// The pad assigned for docking, once the journal was read.
  static LandingPadAssignment? _currentDocking() {
    final session = SessionStorage();
    return session.isLoading ? null : session.dockingTracker.granted;
  }

  /// The ship flown, once the journal was read: the switches while it is
  /// read are history.
  static ShipLoadout? _currentShip() {
    final session = SessionStorage();
    return session.isLoading ? null : session.ship;
  }

  /// How long to wait before looking for the stick again; and how often to
  /// see whether it is still there, see [X52Device.attached].
  final Duration retry;

  /// How long a message stays on the display: the greeting, once per run of
  /// E.D.N.A., and the switch of ships. None if zero.
  final Duration messageFor;

  /// How long the buttons stay red, and dark, while flashing.
  final Duration flashEvery;

  X52Device? _device;
  Timer? _retryTimer, _watchTimer, _messageTimer, _flashTimer, _clockTimer;
  Timer? _tickTimer, _noticeTimer;
  List<String>? _notice;

  /// The requests which last set the clock; `null` where unknown.
  List<(int, int)>? _clockBy;

  /// Whether Shift is held for the pinkie switch; whether the display's
  /// SHIFT indicator was last lit, `null` where unknown.
  bool _shifted = false;
  bool? _shownShift;
  bool _enabled = false, _welcomed = false;

  Timer? _backlightTimer;
  int _timeoutSeconds = 0;
  int? _sentBrightness;

  /// How the buttons were last lit, and the requests which did it; `null`
  /// where unknown.
  X52Lights? _lit;
  List<(int, int)>? _litBy;

  /// The three lines of the message shown instead of the system, if any.
  List<String> Function()? _message;

  /// The last ship seen, to tell a switch; `null` while the journal is read,
  /// so that a new commander's ship is no switch.
  ShipLoadout? _lastShip;

  /// The lines as last written, `null` where unknown.
  final List<String?> _shown = [null, null, null];
  final List<String?> _lineText = [null, null, null];
  final List<Timer?> _scrollTimers = [null, null, null];

  X52Status _status = X52Status.off;
  X52Status get status => _status;

  /// The name of the stick ([X52Status.ready]) or what went wrong.
  String? get detail => _detail;
  String? _detail;

  /// Shows the greeting, the current system and danger if [enabled]. Otherwise
  /// clear the display and release the stick without touching the button LEDs.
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
      _noticeTimer?.cancel();
      _noticeTimer = null;
      _notice = null;
      for (var line = 1; line <= 3; line++) {
        _write(line, '');
      }
      // No timer will remain to turn off an empty display.
      if (_backlightTimer != null) _setBacklight(0);
      _holdShift(false);
      if (_shownShift ?? true) _send([(0xfd, 0x50)]);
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
    // Unplugged while nothing is written: noticed all the same.
    _watchTimer = Timer.periodic(retry, (_) {
      if (_device?.attached ?? true) return;
      _disconnect(X52Status.notFound);
      _retryLater();
    });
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

  /// Shows [lines] for [time] whatever else there is to show: the
  /// answer to what the player just did on the stick.
  void notice(
    final List<String> lines, {
    final Duration time = const Duration(seconds: 3),
  }) {
    if (_device == null) return;
    _notice = lines;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(time, () {
      _noticeTimer = null;
      _notice = null;
      _update();
    });
    _update();
  }

  void _update() {
    _holdShift(_enabled && _shift());
    if (_device == null) return;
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
    final lines = _lines();
    _tick();
    var changed = false;
    for (var line = 1; line <= 3; line++) {
      if (_updateLine(line, lines[line - 1])) changed = true;
      if (_device == null) return;
    }
    _updateBacklight(textChanged: changed);
    if (_device == null) return;
    _setClock();
    if (_device == null) return;
    if (_shownShift != _shifted && _send([(0xfd, _shifted ? 0x51 : 0x50)])) {
      _shownShift = _shifted;
    }
    if (_device == null) return;
    if (!_danger()) {
      _stopFlashing();
      _light(X52Lights.normal);
    } else if (_flashTimer == null) {
      _flashTimer = Timer.periodic(flashEvery, (_) => _flash());
      _flash();
    }
  }

  /// What the display shows, the first that applies: a [notice], the jump, the
  /// docking, a message, the station docked at, the system.
  List<String> _lines() {
    if (_notice case final notice?) return notice;
    if (_jumpingTo() case final jump?) {
      return x52JumpLines(jump, now: _now());
    }
    if (_docking() case final docking?) {
      return x52DockingLines(
        docking,
        landingGearDown: _landingGearDown(),
        autodocking: _autodocking(),
        now: _now(),
      );
    }
    if (_message?.call() case final message?) return message;
    if (_dockedAt() case final station?) return x52Wrap(station);
    return x52Wrap(_system() ?? '');
  }

  /// Counts the jump or the docking down, every second while there is one.
  void _tick() {
    if (_jumpingTo() == null && _docking() == null) {
      _tickTimer?.cancel();
      _tickTimer = null;
    } else {
      _tickTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        _update();
      });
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

  /// Lights the buttons in the colours the player chose.
  void _light(final X52Lights lights) {
    final commands = x52LightCommands(lights, colours: _colours());
    if (listEquals(commands, _litBy) || !_send(commands)) return;
    _lit = lights;
    _litBy = commands;
  }

  /// Updates a line's source text and starts scrolling it if needed.
  bool _updateLine(final int line, final String text) {
    final index = line - 1;
    final value = _x52Ascii(text);
    if (_lineText[index] == value) return false;
    _lineText[index] = value;
    _scrollTimers[index]?.cancel();
    _scrollTimers[index] = null;
    final changed = _write(line, value);
    if (value.length > x52LineLength && _device != null) {
      // Scrolling only changes which part of the same text is visible.
      _scrollTimers[index] = Timer.periodic(
        const Duration(milliseconds: 500),
        (timer) => _write(line, value, scrollStep: timer.tick),
      );
      return true;
    }
    return changed;
  }

  /// Whether this actually changed a line on the display.
  bool _write(final int line, final String text, {final int scrollStep = 0}) {
    final shown = x52Text(text, scrollStep: scrollStep);
    if (_shown[line - 1] == shown || !_send(x52LineCommands(line, shown))) {
      return false;
    }
    _shown[line - 1] = shown;
    return true;
  }

  /// Only a new message wakes a timed-out display. Unrelated game and HUD
  /// updates never extend the countdown. Zero restores continuous lighting.
  void _updateBacklight({required final bool textChanged}) {
    final seconds = _backlightTimeout();
    if (textChanged || seconds != _timeoutSeconds) {
      final awake = _timeoutSeconds == 0 || _backlightTimer != null;
      _timeoutSeconds = seconds;
      _backlightTimer?.cancel();
      _backlightTimer = null;
      if (seconds > 0 && (textChanged || awake)) {
        _backlightTimer = Timer(Duration(seconds: seconds), () {
          _backlightTimer = null;
          _setBacklight(0);
        });
      }
    }
    if (seconds == 0 || _backlightTimer != null) _setBacklight(_brightness());
  }

  /// Holds Shift [down] for the pinkie switch, or lets go of it.
  void _holdShift(final bool down) {
    if (down == _shifted) return;
    _shifted = down;
    try {
      _shiftKey(down);
    } on Object catch (error) {
      // Without uinput there is no keyboard to hold Shift on.
      debugPrint('E.D.N.A. X52: Shift cannot be held: $error');
    }
  }

  /// Sets the clock and date when they change, and again at the next minute.
  void _setClock() {
    final now = _now();
    final commands = x52ClockCommands(now, _timeDisplay());
    if (listEquals(commands, _clockBy) && _clockTimer != null) return;
    if (!listEquals(commands, _clockBy) && !_send(commands)) return;
    _clockBy = commands;
    _clockTimer?.cancel();
    _clockTimer = Timer(
      Duration(seconds: 60 - now.second, milliseconds: -now.millisecond),
      () {
        _clockTimer = null;
        _setClock();
      },
    );
  }

  void _setBacklight(final int brightness) {
    final value = brightness.clamp(0, x52MaxBrightness);
    if (value != _sentBrightness && _send([(0xb1, value)])) {
      _sentBrightness = value;
    }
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
    _stopFlashing();
    _tickTimer?.cancel();
    _tickTimer = null;
    for (final timer in _scrollTimers) {
      timer?.cancel();
    }
    _scrollTimers.fillRange(0, 3, null);
    _lineText.fillRange(0, 3, null);
    _backlightTimer?.cancel();
    _backlightTimer = null;
    _sentBrightness = null;
    _clockTimer?.cancel();
    _clockTimer = null;
    _clockBy = null;
    _shownShift = null;
    _watchTimer?.cancel();
    _watchTimer = null;
    _device?.close();
    _device = null;
    _lit = null;
    _litBy = null;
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

/// [left] on the left of a line, [right] on its right.
String _spread(final String left, final String right) =>
    '$left${right.padLeft(x52LineLength - left.length)}';

/// The FSD countdown, then the estimated flight time, with the destination.
List<String> x52JumpLines(
  final HyperspaceLeg jump, {
  required final DateTime now,
}) {
  final elapsed = now.difference(jump.startedAt).inSeconds;
  final secondsElapsed = elapsed < 0 ? 0 : elapsed;
  final countdown = hyperspaceCountdownDuration.inSeconds;
  final arrival = hyperspaceJumpDuration.inSeconds;
  final status = switch (secondsElapsed) {
    _ when secondsElapsed < countdown =>
      'Jump in ${countdown - secondsElapsed}s',
    _ when secondsElapsed < arrival =>
      'Jumping: ETA ${arrival - secondsElapsed}s',
    _ => 'Jumping',
  };
  return [status, ...x52Wrap(jump.destination, lineCount: 2)];
}

/// The display while the player docks at the pad [docking]: the seconds
/// left to land, by [now] - estimated, see `dockingTimeLeft` - and every
/// other second a warning while the landing gear is up during manual docking;
/// the pad with the entrance lights (green on the right), and its position
/// when the station layout is known (see `landingPadPosition`).
List<String> x52DockingLines(
  final LandingPadAssignment docking, {
  required final bool landingGearDown,
  final bool autodocking = false,
  required final DateTime now,
}) {
  final left = dockingTimeLeft(docking, now);
  final label = autodocking ? '> AUTODOCK' : '> DOCKING';
  final countdown = left == null
      ? label
      : _spread(label, formatCountdown(left));
  final pad = 'Pad #${docking.pad}';
  final position = docking.position;
  return [
    !autodocking && !landingGearDown && (left == null || left.inSeconds.isEven)
        ? '!LANDING GEAR!'
        : countdown,
    // The entrance as the pad is told: red lights left, green right.
    position == null ? pad : _spread(pad, '[R←→G]'),
    switch (position) {
      (:final clock, :final distance) => "$clock o'clock ${distance.name}",
      null => '',
    },
  ];
}

/// What the display calls [ship]: its ID, else its name, else its type.
String x52ShipName(final ShipLoadout ship) =>
    ship.ident ?? ship.name ?? shipTypeName(ship.ship);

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

  /// Whether it is still connected.
  bool get attached;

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

/// A frame of [text] on one line. Each [scrollStep] moves one character
/// along a long line, reversing at either end. Arrows mark hidden text.
String x52Text(final String text, {final int scrollStep = 0}) {
  final value = _x52Ascii(text);
  if (value.length <= x52LineLength) return value;
  final lastOffset = value.length - x52LineLength;
  final cycle = 2 * lastOffset;
  final step = scrollStep % cycle;
  final offset = step <= lastOffset ? step : cycle - step;
  final left = offset == 0 ? '' : '←';
  final right = offset == lastOffset ? '' : '→';
  final start = offset + left.length;
  final end = offset + x52LineLength - right.length;
  return '$left${value.substring(start, end)}$right';
}

/// [text] trimmed, in the characters the display has: printable ASCII
/// but the tilde, which it lacks, and the arrows → and ←; other characters
/// as `?`. Their codes on the display: see [x52LineCommands].
String _x52Ascii(final String text) => String.fromCharCodes([
  for (final rune in text.trim().runes)
    rune == 0x2192 || rune == 0x2190 || (rune >= 0x20 && rune < 0x7e)
        ? rune
        : 0x3f,
]);

/// [text] spread over [lineCount] lines, broken between words where possible.
/// The last line keeps the remaining text for scrolling.
List<String> x52Wrap(final String text, {final int lineCount = 3}) {
  RangeError.checkValueInInterval(lineCount, 1, 3, 'lineCount');
  final lines = <String>[];
  var remaining = _x52Ascii(text).replaceAll(RegExp(' +'), ' ');
  while (lines.length < lineCount - 1) {
    var end = remaining.length;
    if (end > x52LineLength) {
      final space = remaining.lastIndexOf(' ', x52LineLength);
      end = space > 0 ? space : x52LineLength;
    }
    lines.add(remaining.substring(0, end));
    remaining = remaining.substring(end).trimLeft();
  }
  return [...lines, remaining];
}

/// The vendor requests (index, value) which set the first clock of the
/// display to [now] in 24 hours and the date to day, month and year, as
/// [display] tells the time: the game's (UTC, its year) or the device's.
/// The other two clocks are offsets from the first: none, so that the
/// display shows the same time whichever clock it is on.
List<(int, int)> x52ClockCommands(
  final DateTime now,
  final TimeDisplay display,
) {
  final game = display == TimeDisplay.game;
  final t = game ? now.toUtc() : now.toLocal();
  final year = (t.year + (game ? gameYearOffset : 0)) % 100;
  return [
    (0xc0, 0x8000 | t.hour << 8 | t.minute),
    (0xc1, 0x8000),
    (0xc2, 0x8000),
    (0xc4, t.month << 8 | t.day),
    (0xc8, year),
  ];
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
  // The arrows are at 0x7E and 0x7F, see libx52's `x52_char_map.cfg`.
  final codes = [
    for (final rune in x52Text(text).runes)
      switch (rune) {
        0x2192 => 0x7e,
        0x2190 => 0x7f,
        _ => rune,
      },
  ];
  return [
    (index | 0x08, 0),
    for (var i = 0; i < codes.length; i += 2)
      (index, codes[i] | (i + 1 < codes.length ? codes[i + 1] : 0x20) << 8),
  ];
}

/// How the buttons are lit.
enum X52Lights {
  /// In their colours, see `EdnaAppSettings.x52Colours`: as after power-on unless
  /// the player chose others.
  normal,

  /// The buttons red, flashing in danger; fire and throttle in their
  /// colours.
  red,

  /// All dark.
  off,
}

/// The lights of an X52 Pro, by the bit of their red light - or their only
/// one - as libx52 numbers them: [coloured] ones have a green light in the
/// next bit.
enum X52Light {
  fire(0x01, coloured: false),
  a(0x02),
  b(0x04),
  d(0x06),
  e(0x08),
  t1t2(0x0a),
  t3t4(0x0c),
  t5t6(0x0e),
  pov2(0x10),
  clutch(0x12),
  throttle(0x14, coloured: false);

  const X52Light(this.bit, {this.coloured = true});

  /// The bit of its LED.
  final int bit;

  /// Whether it has a red and a green light, else just one.
  final bool coloured;

  /// The colours it can have.
  List<X52Colour> get colours => coloured
      ? const [X52Colour.off, X52Colour.green, X52Colour.amber, X52Colour.red]
      : const [X52Colour.off, X52Colour.on];

  /// Its colour after power-on: green, or on.
  X52Colour get powerOn => coloured ? X52Colour.green : X52Colour.on;
}

/// The colour of an [X52Light]: [on] for those with one light, the others
/// for those with a red and a green one; amber is both.
enum X52Colour { off, on, green, amber, red }

/// The modes of the X52's mode selector, in the colour its LED shows them
/// in: red, purple, blue. The stick lights that LED itself; E.D.N.A. cannot
/// set it. While one is selected the stick holds its button down: buttons
/// 27 to 29 in libx52's controller map, `BTN_TRIGGER_HAPPY` + 11 to 13, as
/// measured on an X52 Pro. The stick reports them only with its next
/// report: until something on it moves, the mode is not known.
enum X52Mode {
  one(0x2cb, 0xFFFF3B30),
  two(0x2cc, 0xFFB15CFF),
  three(0x2cd, 0xFF3D8BFF);

  const X52Mode(this.code, this.argb);

  /// The code of its button (`BTN_*`).
  final int code;

  /// The colour of the LED in this mode, as 0xAARRGGBB.
  final int argb;

  /// Its number on the stick: 1 to 3.
  int get number => index + 1;
}

/// The brightest the display can be (index `0xb1`), as after power-on, the
/// most libx52 allows; 0 is dark.
const int x52MaxBrightness = 128;

/// Longest selectable MFD backlight timeout, in seconds.
const int x52MaxBacklightTimeout = 120;

/// The vendor requests (index, value) which light the buttons as [lights]
/// says, in [colours] where it leaves them theirs (the colour after
/// power-on where [colours] has none): index `0xb8`, the bit of the light
/// in the high byte, 1 for on in the low byte. Every button LED runs at
/// full brightness (index `0xb2`), independently of the MFD (index `0xb1`).
List<(int, int)> x52LightCommands(
  final X52Lights lights, {
  final Map<X52Light, X52Colour> colours = const {},
}) {
  (int, int) led(final int bit, final bool on) =>
      (0xb8, (on ? 1 : 0) | bit << 8);
  return [
    for (final light in X52Light.values)
      if (lights == X52Lights.off) ...[
        led(light.bit, false),
        if (light.coloured) led(light.bit + 1, false),
      ] else if (light.coloured && lights == X52Lights.red) ...[
        led(light.bit, true),
        led(light.bit + 1, false),
      ] else
        ...switch (colours[light] ?? light.powerOn) {
          final colour when light.coloured => [
            led(
              light.bit,
              colour == X52Colour.red || colour == X52Colour.amber,
            ),
            led(
              light.bit + 1,
              colour == X52Colour.green || colour == X52Colour.amber,
            ),
          ],
          final colour => [led(light.bit, colour != X52Colour.off)],
        },
    // The LEDs at full brightness: after power-on the throttle's stay dark
    // until this is sent, whatever their bits say (see gx52's protocol.md).
    (0xb2, x52MaxBrightness),
  ];
}
