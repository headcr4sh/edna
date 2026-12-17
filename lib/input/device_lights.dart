import 'dart:async' show Timer, unawaited;
import 'dart:math' as math;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/status/hyperspace_painter.dart' show HyperspacePainter;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'package:flutter/foundation.dart';

import 'hidraw.dart' show Hidraw;
import 'lamp_array.dart' show LampArray, LampArrayDevice;
import 'qmk_via.dart' show QmkLights, QmkVia;
import 'razer_chroma.dart' show RazerDevice;
import 'razer_chroma_sdk.dart' show RazerChromaSdk;
import 'razer_sysfs.dart' show RazerSysfs;
import 'x52_display.dart' show x52Danger;

/// The lit devices of this computer in the colours of E.D.N.A.: the HUD
/// colour, flashing red in danger as the X52 does (see [x52Danger]), and
/// breathing in the colours of the hyperspace tunnel during a jump.
///
/// [razer] lights Razer devices: on Linux through the files of the OpenRazer
/// kernel driver, see [RazerSysfs]; on Windows through the Chroma SDK of
/// Razer Synapse, see [RazerChromaSdk]. [qmk] lights the light groups of
/// keyboards with QMK and VIA, see [QmkVia]. [lampArray] lights devices
/// with the HID LampArray interface, such as the Dark Mount of be quiet!,
/// see [LampArray]: in danger only their edge runs red, the keys stay calm
/// (see [alarm]). Where the devices cannot breathe by themselves, E.D.N.A.
/// lets them, a few times a second.
class DeviceLights<D extends LightDevice> extends ChangeNotifier {
  DeviceLights({
    required this._backend,
    final Set<String> Function()? off,
    this.supported = true,
    this.alarm = false,
    final int Function()? accent,
    final bool Function()? danger,
    final bool Function()? jumping,
    final Listenable? changes,
    this.rescan = const Duration(seconds: 5),
    this.flashEvery = const Duration(milliseconds: 500),
    this.breathFrame = const Duration(milliseconds: 100),
    this.breathEvery = const Duration(seconds: 8),
    this.alarmFrame = const Duration(milliseconds: 50),
    this.alarmLap = const Duration(milliseconds: 1200),
  }) : _accent = accent ?? (() => HudColors().accent.toARGB32()),
       _danger = danger ?? (() => x52Danger(PlayerJournal().status)),
       _jumping = jumping ?? _inHyperspace,
       _off = off ?? (() => const {}),
       _changes =
           changes ??
           Listenable.merge([
             SessionStorage(),
             PlayerJournal(),
             EdnaAppSettings(),
             HudColors(),
           ]);

  /// The one which lights Razer devices.
  static DeviceLights<RazerDevice> get razer => _razer;
  static DeviceLights<RazerDevice> _razer = DeviceLights(
    backend: defaultTargetPlatform == TargetPlatform.windows
        ? RazerChromaSdk()
        : RazerSysfs(),
    off: () => EdnaAppSettings().razerChromaOff,
    supported: _desktop(windows: true),
  );

  /// Tests may set another.
  @visibleForTesting
  static set razer(final DeviceLights<RazerDevice> lights) => _razer = lights;

  /// The one which lights keyboards with QMK and VIA.
  static DeviceLights<QmkLights> get qmk => _qmk;
  static DeviceLights<QmkLights> _qmk = DeviceLights(
    backend: QmkVia(),
    off: () => EdnaAppSettings().qmkLightsOff,
    supported: QmkVia.supported,
  );

  /// Tests may set another.
  @visibleForTesting
  static set qmk(final DeviceLights<QmkLights> lights) => _qmk = lights;

  /// The one which lights devices with the HID LampArray interface.
  static DeviceLights<LampArrayDevice> get lampArray => _lampArray;
  static DeviceLights<LampArrayDevice> _lampArray = DeviceLights(
    backend: LampArray(),
    off: () => EdnaAppSettings().lampArrayOff,
    supported: Hidraw.supported,
    alarm: true,
  );

  /// Tests may set another.
  @visibleForTesting
  static set lampArray(final DeviceLights<LampArrayDevice> lights) =>
      _lampArray = lights;

  /// Whether this is Linux, or Windows if [windows].
  static bool _desktop({required final bool windows}) =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          windows && defaultTargetPlatform == TargetPlatform.windows);

  /// Whether this platform can light the devices at all.
  final bool supported;

  /// Whether danger is shown as a red light running around the edge of the
  /// devices, [DeviceLight.alarm], rather than by flashing them all: the
  /// backend lights each frame.
  final bool alarm;

  /// The colours the hyperspace tunnel of the jump view is painted in, the
  /// devices breathe from one to the other.
  static final jumpColours = (
    HyperspacePainter.colours[1].toARGB32(),
    HyperspacePainter.colours[2].toARGB32(),
  );

  /// The red the devices flash in danger, as the buttons of the X52.
  static const dangerColour = 0xFFFF0000;

  final LightBackend<D> _backend;
  final int Function() _accent;
  final bool Function() _danger;
  final bool Function() _jumping;
  final Set<String> Function() _off;
  final Listenable _changes;

  /// How often to look for devices plugged in or out.
  final Duration rescan;

  /// How long the devices stay red, and dark, while flashing.
  final Duration flashEvery;

  /// How often E.D.N.A. changes the colour while the devices breathe, where
  /// they cannot by themselves; and how long one breath in both colours
  /// takes.
  final Duration breathFrame, breathEvery;

  /// How often the light running around the edge moves in danger, and how
  /// long one lap takes, see [alarm].
  final Duration alarmFrame, alarmLap;

  bool _enabled = false;
  Timer? _rescanTimer, _flashTimer, _breathTimer;
  bool _flashOn = false;
  int _alarmFrames = 0;
  int _breathFrames = 0;

  /// What the backend was last let go with; the next scan waits for it.
  Future<void> _closed = Future.value();
  bool _scanning = false;

  /// Whether the last scan failed, see [LightBackend.devices].
  bool _scanFailed = false;

  /// How each device was last lit, by [LightDevice.id].
  final Map<String, DeviceLight> _shown = {};

  /// How the devices are to be lit, and the writing of it, if under way.
  DeviceLight? _wanted;
  Future<void>? _writing;
  bool _busy = false;

  /// The devices found, those turned off included.
  List<D> get devices => _devices;
  List<D> _devices = const [];

  LightStatus get status => _status;
  LightStatus _status = LightStatus.off;

  /// What went wrong, for [LightStatus.failed].
  String? get detail => _detail;
  String? _detail;

  /// Lights the devices if [enabled]. Otherwise lets them go: Synapse and
  /// VIA keyboards get their own lighting back; OpenRazer's keep the HUD
  /// colour, as their own lighting cannot be read back.
  void configure({required final bool enabled}) {
    if (enabled == _enabled) return;
    _enabled = enabled;
    if (enabled) {
      if (!supported) return _set(LightStatus.unsupported);
      _status = LightStatus.ready;
      _changes.addListener(_update);
      _rescanTimer = Timer.periodic(rescan, (_) => unawaited(_scan()));
      unawaited(_scan());
    } else {
      _changes.removeListener(_update);
      _rescanTimer?.cancel();
      _rescanTimer = null;
      _stopFlashing();
      _stopBreathing();
      if (!_backend.restoresOnClose) _light(_calm());
      final written = _writing ?? Future<void>.value();
      _closed = written.then((_) async {
        _shown.clear();
        _devices = const [];
        await _backend.close();
      });
      _set(LightStatus.off);
    }
  }

  /// Looks for the devices, and lights new ones.
  Future<void> _scan() async {
    if (_scanning) return;
    _scanning = true;
    try {
      await _closed;
      final List<D>? found;
      try {
        found = await _backend.devices();
      } on LightException catch (e) {
        if (!_enabled) return;
        _forget();
        _scanFailed = true;
        return _set(e.status, e.detail);
      }
      if (!_enabled) return;
      if (found == null) {
        _forget();
        return _set(LightStatus.noDriver);
      }
      if (!listEquals(
        [for (final d in found) d.id],
        [for (final d in _devices) d.id],
      )) {
        final ids = {for (final d in found) d.id};
        _devices = found;
        _shown.removeWhere((final id, _) => !ids.contains(id));
        notifyListeners();
      }
      if (found.isEmpty) return _set(LightStatus.notFound);
      // Found again: how they are lit tells the rest.
      if (_status == LightStatus.noDriver ||
          _status == LightStatus.notFound ||
          _scanFailed) {
        _scanFailed = false;
        _set(LightStatus.ready);
      }
      _update();
    } finally {
      _scanning = false;
    }
  }

  /// No devices any more.
  void _forget() {
    if (_devices.isNotEmpty) {
      _devices = const [];
      notifyListeners();
    }
    _shown.clear();
  }

  /// The light when nothing is going on: the HUD colour.
  DeviceLight _calm() => DeviceLight.static(_accent());

  void _update() {
    if (!_enabled) return;
    if (_danger()) {
      _stopBreathing();
      if (_flashTimer != null) return;
      final every = alarm ? alarmFrame : flashEvery;
      _flashTimer = Timer.periodic(every, (_) => _flash());
      return _flash();
    }
    _stopFlashing();
    if (!_jumping()) {
      _stopBreathing();
      return _light(_calm());
    }
    final (first, second) = jumpColours;
    if (_backend.breathes) return _light(DeviceLight.breath(first, second));
    if (_breathTimer != null) return;
    _breathTimer = Timer.periodic(breathFrame, (_) => _breathe());
    _breathe();
  }

  /// One frame of breathing: in and out in the first colour, then in the
  /// second, as devices which breathe by themselves do.
  void _breathe() {
    final frames = math.max(
      1,
      breathEvery.inMicroseconds ~/ breathFrame.inMicroseconds,
    );
    final t = (_breathFrames++ % frames) / frames;
    final (first, second) = jumpColours;
    final strength = math.pow(math.sin(2 * math.pi * t), 2).toDouble();
    _light(DeviceLight.static(_dim(t < .5 ? first : second, strength)));
  }

  /// [argb] at [strength], in steps few enough for repeated frames.
  static int _dim(final int argb, final double strength) {
    final s = (strength * 16).round() / 16;
    int channel(final int shift) => ((argb >> shift & 0xff) * s).round();
    return 0xff000000 | channel(16) << 16 | channel(8) << 8 | channel(0);
  }

  void _stopBreathing() {
    _breathTimer?.cancel();
    _breathTimer = null;
    _breathFrames = 0;
  }

  /// Turns the devices red, or dark, or moves the light around their edge;
  /// stops when the danger is over, as the game may have stopped writing its
  /// status.
  void _flash() {
    if (!_danger()) return _update();
    if (alarm) {
      final frames = math.max(
        1,
        alarmLap.inMicroseconds ~/ alarmFrame.inMicroseconds,
      );
      final phase = (_alarmFrames++ % frames) / frames;
      return _light(DeviceLight.alarm(_accent(), phase));
    }
    _flashOn = !_flashOn;
    _light(DeviceLight.static(_flashOn ? dangerColour : 0xFF000000));
  }

  void _stopFlashing() {
    _flashTimer?.cancel();
    _flashTimer = null;
    _flashOn = false;
    _alarmFrames = 0;
  }

  /// Lights the devices which are not turned off, each once; the latest
  /// [light] wins over those not yet written.
  void _light(final DeviceLight light) {
    _wanted = light;
    if (!_busy) _writing = _write();
  }

  Future<void> _write() async {
    _busy = true;
    try {
      while (true) {
        final light = _wanted!;
        final off = _off();
        for (final device in _devices) {
          if (off.contains(device.id) && _shown.remove(device.id) != null) {
            try {
              await _backend.release(device);
            } on LightException {
              // Unplugged, most likely: it has its own lighting back.
            }
          }
        }
        final todo = [
          for (final device in _devices)
            if (!off.contains(device.id) && _shown[device.id] != light) device,
        ];
        if (todo.isEmpty) return;
        LightException? problem;
        var lit = false;
        for (final device in todo) {
          try {
            await _backend.light(device, light);
            _shown[device.id] = light;
            lit = true;
          } on LightException catch (e) {
            _shown.remove(device.id);
            problem = e;
          }
          if (!identical(_wanted, light)) break;
        }
        if (problem != null) {
          _set(problem.status, problem.detail);
        } else if (lit && _enabled) {
          _set(LightStatus.ready);
        }
        // Tried again at the next change or scan.
        if (problem != null || identical(_wanted, light)) return;
      }
    } finally {
      _busy = false;
    }
  }

  void _set(final LightStatus status, [final String? detail]) {
    if (status == _status && detail == _detail) return;
    if (!_enabled && status != LightStatus.off) return;
    _status = status;
    _detail = detail;
    notifyListeners();
  }

  static bool _inHyperspace() {
    final session = SessionStorage();
    return session.hyperspaceJump != null &&
        session.isGameRunning &&
        !session.isLoading;
  }
}

/// How E.D.N.A. reaches the devices: the OpenRazer driver, Synapse, VIA.
abstract interface class LightBackend<D extends LightDevice> {
  /// The devices with lights; `null` if the driver, or Synapse, is not there.
  /// Throws a [LightException] where they cannot be asked.
  Future<List<D>?> devices();

  /// Lights [device]; throws a [LightException] where that fails.
  Future<void> light(D device, DeviceLight light);

  /// Gives [device], turned off in the preferences, its own lighting back
  /// where the backend can.
  Future<void> release(D device);

  /// Whether the devices breathe by themselves.
  bool get breathes;

  /// Whether the devices get their own lighting back on [close].
  bool get restoresOnClose;

  /// Lets the devices go.
  Future<void> close();
}

/// Why [LightBackend.light] failed.
class LightException implements Exception {
  const LightException(this.status, [this.detail]);

  final LightStatus status;
  final String? detail;

  @override
  String toString() => 'LightException: ${status.name} ${detail ?? ''}';
}

/// How devices are lit: in one colour, or breathing between [colour]
/// and [second] - or in and out of [colour] alone; or in danger, with the
/// keys in [colour] and a red light running around the edge, at [phase].
@immutable
class DeviceLight {
  const DeviceLight.static(this.colour)
    : second = null,
      breathes = false,
      phase = null;
  const DeviceLight.breath(this.colour, [this.second])
    : breathes = true,
      phase = null;

  /// Danger, see `DeviceLights.alarm`: the head of the light running around
  /// the edge is at [phase], from 0 to 1 once around.
  const DeviceLight.alarm(this.colour, double this.phase)
    : second = null,
      breathes = false;

  /// As ARGB; the alpha is ignored.
  final int colour;
  final int? second;
  final bool breathes;
  final double? phase;

  @override
  bool operator ==(final Object other) =>
      other is DeviceLight &&
      other.colour == colour &&
      other.second == second &&
      other.breathes == breathes &&
      other.phase == phase;

  @override
  int get hashCode => Object.hash(colour, second, breathes, phase);
}

/// How the devices are doing.
enum LightStatus {
  /// Not asked to light anything.
  off,

  /// Not on this platform, see [DeviceLights.supported].
  unsupported,

  /// The OpenRazer driver is not loaded (Linux), Synapse with its Chroma SDK
  /// does not answer (Windows).
  noDriver,

  /// The driver is loaded, but no device with lights is connected.
  notFound,

  /// Devices are connected, but E.D.N.A. may not write to them.
  noAccess,

  /// Lit.
  ready,

  /// Writing failed for another reason.
  failed,
}

/// A device with lights, or a part of one lit on its own: what the player
/// can leave alone in the preferences.
@immutable
class LightDevice {
  const LightDevice({required this.id, required this.name});

  /// What the player's choice to leave it alone is kept by: for Razer its
  /// serial number, else its USB vendor and product ID, or the kind of
  /// devices.
  final String id;

  /// As the driver or the device calls it, such as "Razer Lancehead
  /// Tournament Edition".
  final String name;

  /// What the preferences call it.
  String get label => name;
}
