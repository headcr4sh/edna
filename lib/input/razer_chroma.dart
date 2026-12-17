import 'dart:async' show Timer, unawaited;
import 'dart:math' as math;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/status/hyperspace_painter.dart' show HyperspacePainter;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'package:flutter/foundation.dart';

import 'razer_chroma_sdk.dart' show RazerChromaSdk;
import 'razer_sysfs.dart' show RazerSysfs;
import 'x52_display.dart' show x52Danger;

/// The Razer Chroma devices of this computer in the colours of E.D.N.A.: the
/// HUD colour, flashing red in danger as the X52 does (see [x52Danger]), and
/// breathing in the colours of the hyperspace tunnel during a jump.
///
/// On Linux the devices are written through the files of the OpenRazer
/// kernel driver, see [RazerSysfs]; on Windows through the Chroma SDK of
/// Razer Synapse, see [RazerChromaSdk]. Where the devices cannot breathe by
/// themselves, E.D.N.A. lets them, a few times a second.
class RazerChroma extends ChangeNotifier {
  RazerChroma({
    final RazerBackend? backend,
    final int Function()? accent,
    final bool Function()? danger,
    final bool Function()? jumping,
    final Set<String> Function()? off,
    final Listenable? changes,
    this.rescan = const Duration(seconds: 5),
    this.flashEvery = const Duration(milliseconds: 500),
    this.breathFrame = const Duration(milliseconds: 100),
    this.breathEvery = const Duration(seconds: 8),
  }) : _backend =
           backend ??
           (defaultTargetPlatform == TargetPlatform.windows
               ? RazerChromaSdk()
               : RazerSysfs()),
       _accent = accent ?? (() => HudColors().accent.toARGB32()),
       _danger = danger ?? (() => x52Danger(PlayerJournal().status)),
       _jumping = jumping ?? _inHyperspace,
       _off = off ?? (() => EdnaAppSettings().razerChromaOff),
       _changes =
           changes ??
           Listenable.merge([
             SessionStorage(),
             PlayerJournal(),
             EdnaAppSettings(),
             HudColors(),
           ]);

  /// The one which lights the devices.
  static RazerChroma get instance => _instance;
  static RazerChroma _instance = RazerChroma();

  /// Tests may set another.
  @visibleForTesting
  static set instance(final RazerChroma chroma) => _instance = chroma;

  /// Whether this platform can light the devices at all: Linux and Windows.
  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows);

  /// The colours the hyperspace tunnel of the jump view is painted in, the
  /// devices breathe from one to the other.
  static final jumpColours = (
    HyperspacePainter.colours[1].toARGB32(),
    HyperspacePainter.colours[2].toARGB32(),
  );

  /// The red the devices flash in danger, as the buttons of the X52.
  static const dangerColour = 0xFFFF0000;

  final RazerBackend _backend;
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

  bool _enabled = false;
  Timer? _rescanTimer, _flashTimer, _breathTimer;
  bool _flashOn = false;
  int _breathFrames = 0;

  /// What the backend was last let go with; the next scan waits for it.
  Future<void> _closed = Future.value();
  bool _scanning = false;

  /// How each device was last lit, by [RazerDevice.id].
  final Map<String, RazerLight> _shown = {};

  /// How the devices are to be lit, and the writing of it, if under way.
  RazerLight? _wanted;
  Future<void>? _writing;
  bool _busy = false;

  /// The devices found, those turned off included.
  List<RazerDevice> get devices => _devices;
  List<RazerDevice> _devices = const [];

  RazerStatus get status => _status;
  RazerStatus _status = RazerStatus.off;

  /// What went wrong, for [RazerStatus.failed].
  String? get detail => _detail;
  String? _detail;

  /// Lights the devices if [enabled]. Otherwise lets them go: on Windows,
  /// Synapse lights them as before; on Linux they keep the HUD colour, as
  /// their own lighting cannot be read back.
  void configure({required final bool enabled}) {
    if (enabled == _enabled) return;
    _enabled = enabled;
    if (enabled) {
      if (!supported) return _set(RazerStatus.unsupported);
      _status = RazerStatus.ready;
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
      _set(RazerStatus.off);
    }
  }

  /// Looks for the devices, and lights new ones.
  Future<void> _scan() async {
    if (_scanning) return;
    _scanning = true;
    try {
      await _closed;
      final found = await _backend.devices();
      if (!_enabled) return;
      if (found == null) {
        _devices = const [];
        _shown.clear();
        return _set(RazerStatus.noDriver);
      }
      if (!listEquals(
        [for (final d in found) d.id],
        [for (final d in _devices) d.id],
      )) {
        _devices = found;
        _shown.removeWhere((final id, _) => !found.any((d) => d.id == id));
        notifyListeners();
      }
      if (found.isEmpty) return _set(RazerStatus.notFound);
      // Found again: how they are lit tells the rest.
      if (_status == RazerStatus.noDriver || _status == RazerStatus.notFound) {
        _set(RazerStatus.ready);
      }
      _update();
    } finally {
      _scanning = false;
    }
  }

  /// The light when nothing is going on: the HUD colour.
  RazerLight _calm() => RazerLight.static(_accent());

  void _update() {
    if (!_enabled) return;
    if (_danger()) {
      _stopBreathing();
      if (_flashTimer != null) return;
      _flashTimer = Timer.periodic(flashEvery, (_) => _flash());
      return _flash();
    }
    _stopFlashing();
    if (!_jumping()) {
      _stopBreathing();
      return _light(_calm());
    }
    final (first, second) = jumpColours;
    if (_backend.breathes) return _light(RazerLight.breath(first, second));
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
    _light(RazerLight.static(_dim(t < .5 ? first : second, strength)));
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

  /// Turns the devices red, or dark; stops when the danger is over, as the
  /// game may have stopped writing its status.
  void _flash() {
    if (!_danger()) return _update();
    _flashOn = !_flashOn;
    _light(RazerLight.static(_flashOn ? dangerColour : 0xFF000000));
  }

  void _stopFlashing() {
    _flashTimer?.cancel();
    _flashTimer = null;
    _flashOn = false;
  }

  /// Lights the devices which are not turned off, each once; the latest
  /// [light] wins over those not yet written.
  void _light(final RazerLight light) {
    _wanted = light;
    if (!_busy) _writing = _write();
  }

  Future<void> _write() async {
    _busy = true;
    try {
      while (true) {
        final light = _wanted!;
        final off = _off();
        _shown.removeWhere((final id, _) => off.contains(id));
        final todo = [
          for (final device in _devices)
            if (!off.contains(device.id) && _shown[device.id] != light) device,
        ];
        if (todo.isEmpty) return;
        RazerException? problem;
        var lit = false;
        for (final device in todo) {
          try {
            await _backend.light(device, light);
            _shown[device.id] = light;
            lit = true;
          } on RazerException catch (e) {
            _shown.remove(device.id);
            problem = e;
          }
          if (!identical(_wanted, light)) break;
        }
        if (problem != null) {
          _set(problem.status, problem.detail);
        } else if (lit && _enabled) {
          _set(RazerStatus.ready);
        }
        // Tried again at the next change or scan.
        if (problem != null || identical(_wanted, light)) return;
      }
    } finally {
      _busy = false;
    }
  }

  void _set(final RazerStatus status, [final String? detail]) {
    if (status == _status && detail == _detail) return;
    if (!_enabled && status != RazerStatus.off) return;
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

/// How E.D.N.A. reaches the devices: the OpenRazer driver, or Synapse.
abstract interface class RazerBackend {
  /// The devices with lights; `null` if the driver, or Synapse, is not there.
  Future<List<RazerDevice>?> devices();

  /// Lights [device]; throws a [RazerException] where that fails.
  Future<void> light(RazerDevice device, RazerLight light);

  /// Whether the devices breathe by themselves.
  bool get breathes;

  /// Whether the devices get their own lighting back on [close].
  bool get restoresOnClose;

  /// Lets the devices go.
  Future<void> close();
}

/// Why [RazerBackend.light] failed.
class RazerException implements Exception {
  const RazerException(this.status, [this.detail]);

  final RazerStatus status;
  final String? detail;

  @override
  String toString() => 'RazerException: ${status.name} ${detail ?? ''}';
}

/// How Razer devices are lit: in one colour, or breathing between [colour]
/// and [second] - or in and out of [colour] alone.
@immutable
class RazerLight {
  const RazerLight.static(this.colour) : second = null, breathes = false;
  const RazerLight.breath(this.colour, [this.second]) : breathes = true;

  /// As ARGB; the alpha is ignored.
  final int colour;
  final int? second;
  final bool breathes;

  @override
  bool operator ==(final Object other) =>
      other is RazerLight &&
      other.colour == colour &&
      other.second == second &&
      other.breathes == breathes;

  @override
  int get hashCode => Object.hash(colour, second, breathes);
}

/// How the Razer devices are doing.
enum RazerStatus {
  /// Not asked to light anything.
  off,

  /// Not on this platform, see [RazerChroma.supported].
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

/// The kinds of devices the Chroma SDK of Synapse lights, all of a kind at
/// once: it does not tell the devices apart, nor which are connected.
enum RazerKind {
  keyboard,
  mouse,
  headset,
  mousepad,
  keypad,
  chromalink;

  String get label => switch (this) {
    keyboard => tr('Keyboards'),
    mouse => tr('Mice'),
    headset => tr('Headsets'),
    mousepad => tr('Mouse mats'),
    keypad => tr('Keypads'),
    chromalink => 'Chroma Link',
  };
}

/// A Razer device with lights, or with the Chroma SDK all of a [kind].
@immutable
class RazerDevice {
  const RazerDevice({
    required this.id,
    required this.name,
    this.zones = const [],
    this.kind,
  });

  /// Of all devices of [kind]: their name is its label.
  RazerDevice.ofKind(RazerKind this.kind)
    : id = kind.name,
      name = '',
      zones = const [];

  /// Its serial number, else its USB vendor and product ID; or the [kind]:
  /// what the player's choice to leave it alone is kept by.
  final String id;

  /// As the driver calls it, such as "Razer Lancehead Tournament Edition".
  final String name;
  final List<RazerZone> zones;
  final RazerKind? kind;

  /// What the preferences call it.
  String get label => kind?.label ?? name;
}

/// A lighting zone of a [RazerDevice], in the OpenRazer driver: all of it,
/// or its logo, scroll wheel, sides or backlight.
@immutable
class RazerZone {
  const RazerZone(this.prefix, {required this.breathes});

  /// The path of the device's directory and the zone's prefix of the effect
  /// files, such as `…/0003:1532:0060.0027/logo_`.
  final String prefix;

  /// Whether the zone can breathe.
  final bool breathes;

  /// The file of the [effect], such as `static`.
  String file(final String effect) => '${prefix}matrix_effect_$effect';
}
