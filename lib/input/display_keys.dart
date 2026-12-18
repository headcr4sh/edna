import 'dart:typed_data' show Uint8List;
import 'dart:ui' as ui;

import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/hud_colors.dart' show HudColorMatrix;
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show kLinuxToPhysicalKey;
import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as img;

import 'input_bindings.dart' show InputActionKind, InputBinding, InputPreset;
import 'linux_key_codes.dart';

/// QLink StandardKey carries a USB keyboard usage and a modifier mask.
typedef DisplayKeyShortcut = ({int usage, int modifiers});

const DisplayKeyShortcut disabledDisplayKey = (usage: 0, modifiers: 0);

int? _keyboardUsage(InputBinding binding) {
  if (!binding.isKeyboard) return null;
  final code = LinuxKeyCodes.resolve(binding.key);
  if (code == null || LinuxKeyCodes.isMouseButton(code)) return null;
  // Flutter's Linux table takes XKB keycodes (evdev + 8). Only use
  // the USB HID Keyboard/Keypad page (0x07).
  final hid = kLinuxToPhysicalKey[code + 8]?.usbHidUsage;
  if (hid == null || hid < 0x70004 || hid > 0x700ff) return null;
  return hid & 0xff;
}

DisplayKeyShortcut? _shortcut(InputBinding binding) {
  final usage = _keyboardUsage(binding);
  if (usage == null) return null;
  var modifiers = 0;
  for (final modifier in binding.modifiers) {
    // HID usages E0–E7 map to bits 0–7 (left then right Ctrl, Shift,
    // Alt and GUI). Never drop an unsupported part of a combination.
    final key = _keyboardUsage(modifier);
    if (key == null ||
        key < 0xe0 ||
        key > 0xe7 ||
        modifier.modifiers.isNotEmpty) {
      return null;
    }
    modifiers |= 1 << (key - 0xe0);
  }
  return (usage: usage, modifiers: modifiers);
}

/// A fixed icon for a Dark Mount display key and the optional action it triggers.
enum DisplayKeyFunction {
  landingGear(Icons.flight_land, 'LandingGearToggle', 'Landing gear'),
  cargoScoop.drawn(_cargoCanister, 'ToggleCargoScoop', 'Cargo scoop'),
  hardpoints(Icons.gps_fixed, 'DeployHardpointToggle', 'Hardpoints'),
  flightAssist(
    Icons.assistant_navigation,
    'ToggleFlightAssist',
    'Flight assist',
  ),
  shipLights.drawn(_highBeam, 'ShipSpotLightToggle', 'Ship lights'),
  nightVision(Icons.remove_red_eye, 'NightVisionToggle', 'Night vision'),
  supercruise(Icons.rocket_launch, 'Supercruise', 'Supercruise'),
  fsd(Icons.double_arrow, 'HyperSuperCombination', 'Frame Shift Drive'),
  hyperspace(Icons.auto_awesome, 'Hyperspace', 'Hyperspace jump'),
  nextSystem(
    Icons.route,
    'TargetNextRouteSystem',
    'Target next system in route',
  ),
  galaxyMap.drawn(_spiralGalaxy, 'GalaxyMapOpen', 'Galaxy Map'),
  systemMap(Icons.public, 'SystemMapOpen', 'System Map'),
  fss(Icons.radar, 'ExplorationFSSEnter', 'Full Spectrum System Scanner'),
  orbitLines.drawn(_orbit, 'OrbitLinesToggle', 'Toggle orbit lines'),
  cockpitMode(Icons.swap_horiz, 'PlayerHUDModeToggle', 'Switch cockpit mode'),
  highestThreat(
    Icons.crisis_alert,
    'SelectHighestThreat',
    'Target highest threat',
  ),
  heatSink(Icons.ac_unit, 'DeployHeatSink', 'Heat Sink Launcher'),
  chaff(Icons.grain, 'FireChaffLauncher', 'Chaff Launcher'),
  shieldCell(Icons.shield, 'UseShieldCell', 'Shield Cell Bank'),
  none(null, null, 'Nothing');

  const DisplayKeyFunction(this.icon, this.bindingName, this._title)
    : drawing = null;
  const DisplayKeyFunction.drawn(this.drawing, this.bindingName, this._title)
    : icon = null;

  final IconData? icon;
  final void Function(Canvas, Paint)? drawing;
  final String? bindingName;
  final String _title;
  String get title => tr(_title);

  Widget menuIcon(Color colour) {
    final draw = drawing;
    if (draw == null) return Icon(icon ?? Icons.clear, color: colour);
    return CustomPaint(
      size: const Size.square(24),
      painter: _KeySymbol(draw, colour),
    );
  }

  /// The function stored under [name], `null` for an unknown name.
  static DisplayKeyFunction? byName(final String name) {
    for (final f in values) {
      if (f.name == name) return f;
    }
    return null;
  }

  /// What the keys show until the player chooses, left to right, top row
  /// first.
  static const defaults = [
    landingGear,
    cargoScoop,
    hardpoints,
    flightAssist,
    shipLights,
    nightVision,
    supercruise,
    none,
  ];

  /// Use the first supported shortcut in the menu and on the keyboard.
  /// Unavailable actions have a null shortcut. The "Nothing" option
  /// explicitly disables the key and stays selectable.
  ({DisplayKeyShortcut? shortcut, String? label}) assignment(
    InputPreset? preset,
  ) {
    final action = bindingName;
    if (action == null) return (shortcut: disabledDisplayKey, label: null);
    final control = preset?[action];
    if (control != null && control.kind == InputActionKind.button) {
      for (final binding in control.bindings) {
        final shortcut = _shortcut(binding);
        if (shortcut != null) {
          return (shortcut: shortcut, label: binding.label);
        }
      }
    }
    final bindings = control?.bindings;
    final other =
        bindings?.where((b) => b.isKeyboard).firstOrNull ??
        bindings?.firstOrNull;
    return (shortcut: null, label: other?.label);
  }
}

/// Draw in the same 24 logical pixels as a Material icon.
class _KeySymbol extends CustomPainter {
  const _KeySymbol(this.draw, this.colour, {this.scale = 1});

  final void Function(Canvas, Paint) draw;
  final Color colour;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.shortestSide * scale / 24);
    draw(canvas, Paint()..color = colour);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_KeySymbol old) =>
      old.draw != draw || old.colour != colour || old.scale != scale;
}

// A pentagonal cargo canister seen end-on at an angle, with hidden edges
// omitted in the style of the original Elite.
void _cargoCanister(Canvas canvas, Paint paint) {
  final wireframe = Path()
    ..moveTo(-8.7, 0)
    ..lineTo(1.7, -10.4)
    ..lineTo(8.1, -8.1)
    ..lineTo(10.4, -1.7)
    ..lineTo(0, 8.7)
    ..lineTo(-4.9, 10.3)
    ..lineTo(-10.3, 4.9)
    ..close()
    ..moveTo(-8.7, 0)
    ..lineTo(-2.3, 2.3)
    ..lineTo(0, 8.7)
    ..moveTo(-2.3, 2.3)
    ..lineTo(8.1, -8.1);
  canvas.drawPath(
    wireframe,
    paint
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.5,
  );
}

void _highBeam(Canvas canvas, Paint paint) {
  paint
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  canvas.drawPath(
    Path()
      ..moveTo(0, -9)
      ..cubicTo(5, -9, 10.5, -6.5, 10.5, 0)
      ..cubicTo(10.5, 6.5, 5, 9, 0, 9)
      ..quadraticBezierTo(-2.2, 0, 0, -9)
      ..close(),
    paint,
  );
  for (double y = -8; y <= 8; y += 4) {
    canvas.drawLine(Offset(-10.5, y), Offset(-4.7 + y * y / 80, y), paint);
  }
}

void _spiralGalaxy(Canvas canvas, Paint paint) {
  canvas.drawCircle(Offset.zero, 2.45, paint);
  final arm = Path()
    ..moveTo(0, -3.9)
    ..cubicTo(2.5, -3.9, 4.1, -2, 4.1, 0)
    ..cubicTo(4.1, 3.8, 1.3, 5.6, -1.6, 5.6)
    ..cubicTo(-5.3, 5.6, -7.5, 2.4, -7.5, -1)
    ..cubicTo(-7.5, -6.8, -3.1, -10.7, 2, -11)
    ..cubicTo(-6.1, -11.6, -10.6, -6.1, -10.6, -.6)
    ..cubicTo(-10.6, 5, -6.3, 8.5, -1.6, 8.5)
    ..cubicTo(2.7, 8.5, 6.5, 5, 6.5, 0)
    ..cubicTo(6.5, -3.2, 3.8, -5.7, 0, -3.9)
    ..close();
  canvas.drawPath(arm, paint);
  canvas.scale(-1, -1);
  canvas.drawPath(arm, paint);
}

void _orbit(Canvas canvas, Paint paint) {
  canvas.drawCircle(Offset.zero, 3.8, paint);
  canvas.drawCircle(const Offset(6.36, -6.36), 2.5, paint);
  canvas.drawCircle(
    Offset.zero,
    9,
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6,
  );
}

/// The same fixed artwork in the preferences and on the keyboard. Changing
/// the HUD colour must not require writing to the keyboard's flash.
class DisplayKeyPainter extends CustomPainter {
  const DisplayKeyPainter(this.function);

  final DisplayKeyFunction function;

  @override
  void paint(final Canvas canvas, final Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = Colors.black);
    if (function == DisplayKeyFunction.none) return;

    const orange = HudColorMatrix.defaultHud;
    final side = size.shortestSide;
    final frame = RRect.fromRectAndRadius(
      bounds.deflate(side * .04),
      Radius.circular(side * .08),
    );
    canvas.drawRRect(frame, Paint()..color = orange.withValues(alpha: .18));
    canvas.drawRRect(
      frame,
      Paint()
        ..color = orange
        ..style = PaintingStyle.stroke
        ..strokeWidth = side * .05,
    );
    final draw = function.drawing;
    if (draw != null) {
      _KeySymbol(draw, orange, scale: .70).paint(canvas, size);
      return;
    }
    final icon = function.icon!;
    final painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          color: orange,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: side * .70,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, bounds.center - painter.size.center(Offset.zero));
    painter.dispose();
  }

  @override
  bool shouldRepaint(final DisplayKeyPainter old) => old.function != function;
}

/// The size of the displays: 120 by 120 pixels since firmware 1.29.
const int displayKeySize = 120;

/// [function] as the keyboard takes it: a JPEG of [displayKeySize] pixels,
/// turned a quarter clockwise, as the displays are mounted turned a
/// quarter the other way.
Future<Uint8List> renderDisplayKey(final DisplayKeyFunction function) async {
  const side = displayKeySize;
  final recorder = ui.PictureRecorder();
  DisplayKeyPainter(
    function,
  ).paint(Canvas(recorder), const Size(side + .0, side + .0));
  final picture = recorder.endRecording();
  final image = await picture.toImage(side, side);
  picture.dispose();
  final data = await image.toByteData();
  image.dispose();
  return compute(
    _encode,
    data!.buffer.asUint8List(),
    debugLabel: 'Display key JPEG',
  );
}

Uint8List _encode(Uint8List pixels) => encodeDisplayKey(pixels, displayKeySize);

/// The RGBA [pixels] of a square of [side] pixels as the keyboard takes
/// them, see [renderDisplayKey].
Uint8List encodeDisplayKey(final Uint8List pixels, final int side) {
  final picture = img.Image.fromBytes(
    width: side,
    height: side,
    bytes: pixels.buffer,
    bytesOffset: pixels.offsetInBytes,
    numChannels: 4,
  );
  return img.encodeJpg(img.copyRotate(picture, angle: 90), quality: 90);
}
