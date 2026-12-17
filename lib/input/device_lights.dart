import 'dart:async' show Timer, unawaited;
import 'dart:math' as math;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/status/hyperspace_painter.dart' show HyperspacePainter;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'package:flutter/foundation.dart';

import 'hidraw.dart' show Hidraw;
import 'lamp_array.dart' show BackgroundLampArray, LampArray, LampArrayDevice;
import 'qmk_via.dart' show QmkLights, QmkVia;
import 'razer_chroma.dart' show RazerDevice;
import 'razer_chroma_sdk.dart' show RazerChromaSdk;
import 'razer_sysfs.dart' show RazerSysfs;
import 'x52_display.dart' show x52Danger;

enum LightPreview { danger, jump }

/// The lit devices of this computer in the colours of E.D.N.A.: the HUD
/// colour, flashing red in danger as the X52 does (see [x52Danger]), and
/// breathing in the colours of the hyperspace tunnel during a jump.
///
/// [razer] lights Razer devices: on Linux through the files of the OpenRazer
/// kernel driver, see [RazerSysfs]; on Windows through the Chroma SDK of
/// Razer Synapse, see [RazerChromaSdk]. [qmk] lights the light groups of
/// keyboards with QMK and VIA, see [QmkVia]. [lampArray] lights devices
/// on the Dark Mount of be quiet! through [LampArray]. Both effects
/// pulse on the edge LEDs only, leaving the keys in their own colours.
class DeviceLights<D extends LightDevice> extends ChangeNotifier {
  DeviceLights({
    required this._backend,
    final Set<String> Function()? off,
    this.supported = true,
    this._lampColours,
    final int Function()? accent,
    final bool Function()? danger,
    final bool Function()? jumping,
    final Listenable? changes,
    this.rescan = const Duration(seconds: 5),
    this.flashEvery = const Duration(milliseconds: 500),
    this.breathFrame = const Duration(milliseconds: 100),
    this.breathEvery = const Duration(seconds: 8),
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

  /// The Dark Mount's lights, through its HID LampArray interface.
  static DeviceLights<LampArrayDevice> get lampArray => _lampArray;
  static DeviceLights<LampArrayDevice> _lampArray = DeviceLights(
    backend: BackgroundLampArray(),
    lampColours: () => EdnaAppSettings().darkMountColours,
    supported: Hidraw.supported,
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

  /// The colours the hyperspace tunnel of the jump view is painted in, the
  /// devices breathe from one to the other.
  static final jumpColours = (
    HyperspacePainter.colours[1].toARGB32(),
    HyperspacePainter.colours[2].toARGB32(),
  );

  /// The red the devices flash in danger, as the buttons of the X52.
  static const dangerColour = 0xFFFF0000;

  final LightBackend<D> _backend;
  final Map<int, int> Function()? _lampColours;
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

  Timer? _edgeTimer;
  _EdgePulse? _pulse;

  bool _enabled = false;
  LightPreview? _preview;
  final _previewFrame = ValueNotifier<DeviceLight?>(null);

  /// Preview frames are separate from device and connection notifications.
  /// Only the edge LEDs need to repaint while an effect is running.
  ValueListenable<DeviceLight?> get previewFrame => _previewFrame;
  bool get previewing => _previewFrame.value != null;

  /// Preview one effect at a time. Real danger always takes priority.
  void preview(LightPreview? effect) {
    if (!_enabled || !supported || _preview == effect) return;
    _preview = effect;
    // The timer also finishes the transition when the preview tab closes.
    if (effect == null && _edgeTimer != null) return;
    _update();
  }

  bool get _inDanger => _preview == LightPreview.danger || _danger();

  Timer? _rescanTimer, _flashTimer, _breathTimer;
  bool _flashOn = false;
  int _breathFrames = 0;

  /// Finish the previous handoff before starting another scan.
  Future<void>? _closing;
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
  /// VIA keyboards get their own lighting back. OpenRazer and Dark Mount
  /// keep the configured idle lighting.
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
      _preview = null;
      _changes.removeListener(_update);
      _rescanTimer?.cancel();
      _rescanTimer = null;
      _stopFlashing();
      _stopBreathing();
      _edgeTimer?.cancel();
      _edgeTimer = null;
      _closing ??= _release().whenComplete(() => _closing = null);
      _set(LightStatus.off);
    }
  }

  Future<void> _release() async {
    // Finish an active edge effect before handing the keyboard back.
    while (_pulse != null && _devices.isNotEmpty) {
      await Future<void>.delayed(_EdgePulse.frame);
      _stepEdge(null);
    }
    _pulse = null;
    if (!_backend.restoresOnClose) _light(_frame());
    await _writing;
    _shown.clear();
    _devices = const [];
    await _backend.close();
  }

  /// Wait for any pending frame and the handoff to the device on exit.
  Future<void> close() {
    configure(enabled: false);
    return _closing ?? Future.value();
  }

  /// Looks for the devices, and lights new ones.
  Future<void> _scan() async {
    if (_scanning) return;
    _scanning = true;
    try {
      await _closing;
      if (!_enabled) return;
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
      // Lamp positions can change when a keyboard reconnects on a new node.
      Object identity(D d) => d is LampArrayDevice ? d : d.id;
      if (!listEquals(
        found.map(identity).toList(),
        _devices.map(identity).toList(),
      )) {
        final previous = _devices.map(identity).toSet();
        final unchanged = {
          for (final d in found)
            if (previous.contains(identity(d))) d.id,
        };
        _devices = found;
        _shown.removeWhere((final id, _) => !unchanged.contains(id));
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

  /// The saved lighting with the current edge effect, if any.
  DeviceLight _frame() => DeviceLight.static(
    _accent(),
    lamps: _lampColours?.call(),
    edge: _pulse?.light,
  );

  LightPreview? get _effect => _inDanger
      ? LightPreview.danger
      : _preview == LightPreview.jump || _jumping()
      ? LightPreview.jump
      : null;

  void _stepEdge(LightPreview? target) {
    // Coalesce intermediate frames at the device's update rate. Only
    // hold at black until it has actually been sent before changing hue.
    if (_busy && _pulse!.isBlack) return;
    if (_pulse!.step(target)) {
      _edgeTimer?.cancel();
      _edgeTimer = null;
      _pulse = null;
    }
    _light(_frame());
  }

  void _update() {
    if (!_enabled || _closing != null) return;
    if (_lampColours != null) {
      if (_pulse == null && _effect != null) {
        _pulse = _EdgePulse();
        _edgeTimer = Timer.periodic(
          _EdgePulse.frame,
          (_) => _stepEdge(_effect),
        );
      }
      return _light(_frame());
    }
    if (_inDanger) {
      _stopBreathing();
      if (_flashTimer != null) return;
      _flashTimer = Timer.periodic(flashEvery, (_) => _flash());
      return _flash();
    }
    _stopFlashing();
    if (_preview != LightPreview.jump && !_jumping()) {
      _stopBreathing();
      return _light(_frame());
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

  /// Stop flashing when the game stops reporting danger.
  void _flash() {
    if (!_inDanger) return _update();
    _flashOn = !_flashOn;
    _light(DeviceLight.static(_flashOn ? dangerColour : 0xFF000000));
  }

  void _stopFlashing() {
    _flashTimer?.cancel();
    _flashTimer = null;
    _flashOn = false;
  }

  /// Lights the devices which are not turned off, each once; the latest
  /// [light] wins over those not yet written.
  void _light(final DeviceLight light) {
    final wasPreviewing = previewing;
    if (_preview != null || wasPreviewing) {
      final returning = light.edge != null && _effect == null;
      _previewFrame.value = _preview != null || returning ? light : null;
      if (previewing != wasPreviewing) notifyListeners();
    }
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
        // A new effect can start while a device is being released.
        if (!identical(_wanted, light)) continue;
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

/// Each edge LED fades its own saved colour when `colour` is null.
typedef EdgeLight = ({int? colour, double strength});

/// The source changes only at black. A new effect can take over at any
/// point in a pulse, or while the previous colours are fading back in.
class _EdgePulse {
  static const frame = Duration(milliseconds: 20);
  LightPreview? _source;
  int _level = 100;
  bool _rising = false;
  bool get isBlack => _level == 0;

  EdgeLight get light => (
    colour: switch (_source) {
      null => null,
      LightPreview.danger => 0xff0000,
      LightPreview.jump => 0x0000ff,
    },
    strength: (1 - math.cos(math.pi * _level / 100)) / 2,
  );

  /// A full fade takes 200 ms and a pulse one second. Return true
  /// once the original colours have been fully restored.
  bool step(LightPreview? target) {
    if (_source != target) {
      _level = math.max(0, _level - 10);
    } else if (_source == null) {
      _level = math.min(100, _level + 10);
    } else {
      _level = (_level + (_rising ? 4 : -4)).clamp(0, 100);
    }
    if (_level == 0) {
      _source = target;
      _rising = true;
    } else if (_level == 100) {
      _rising = false;
    }
    return _source == null && _level == 100;
  }
}

/// One lighting frame. Only LampArray supports individual lamp colours
/// and a separate effect on the edge.
@immutable
class DeviceLight {
  const DeviceLight.static(this.colour, {this.lamps, this.edge})
    : second = null,
      breathes = false;
  const DeviceLight.breath(this.colour, [this.second])
    : breathes = true,
      lamps = null,
      edge = null;

  /// As ARGB; the alpha is ignored.
  final int colour;
  final int? second;
  final bool breathes;
  final EdgeLight? edge;
  final Map<int, int>? lamps;

  /// The same RGB value for a HID update and the on-screen preview.
  int lampColour(int id, {required bool isEdge}) {
    final saved = lamps?[id] ?? colour;
    final effect = edge;
    if (!isEdge || effect == null) return saved & 0xffffff;
    final rgb = effect.colour ?? saved;
    int channel(int shift) => ((rgb >> shift & 255) * effect.strength).round();
    return channel(16) << 16 | channel(8) << 8 | channel(0);
  }

  @override
  bool operator ==(final Object other) =>
      other is DeviceLight &&
      other.colour == colour &&
      other.second == second &&
      other.breathes == breathes &&
      other.lamps == lamps &&
      other.edge == edge;

  @override
  int get hashCode => Object.hash(colour, second, breathes, edge, lamps);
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
