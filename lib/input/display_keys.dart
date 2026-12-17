import 'dart:typed_data' show Uint8List;
import 'dart:ui' as ui;

import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as img;

import 'game_action.dart';

/// What a display key of the Dark Mount shows, and what it does when
/// pressed: a state of the ship from the game's status file and, for most,
/// the action of the game which changes it (see `DarkMountKeys`).
enum DisplayKeyFunction {
  landingGear(Icons.flight_land, GameAction.landingGear, _landingGear),
  cargoScoop(Icons.inventory_2_outlined, GameAction.cargoScoop, _cargoScoop),
  hardpoints(Icons.gps_fixed, GameAction.hardpoints, _hardpoints),
  flightAssist(
    Icons.assistant_navigation,
    GameAction.flightAssist,
    _flightAssist,
    on: 'ON',
    off: 'OFF',
  ),
  shipLights(
    Icons.lightbulb,
    GameAction.shipLights,
    _lights,
    on: 'ON',
    off: 'OFF',
  ),
  nightVision(
    Icons.remove_red_eye,
    GameAction.nightVision,
    _nightVision,
    on: 'ON',
    off: 'OFF',
  ),
  supercruise(
    Icons.rocket_launch,
    GameAction.supercruise,
    _supercruise,
    on: 'ON',
    off: 'OFF',
  ),
  massLock(
    Icons.lock,
    null,
    _massLock,
    on: 'LOCKED',
    off: 'CLEAR',
    alert: true,
  ),
  silentRunning(
    Icons.visibility_off,
    null,
    _silentRunning,
    on: 'ON',
    off: 'OFF',
  ),
  shields(Icons.security, null, _shields, on: 'ONLINE', off: 'OFFLINE'),

  /// A dark key which does nothing.
  none(null, null, _never);

  const DisplayKeyFunction(
    this.icon,
    this.action,
    this._state, {
    this.on = 'DEPLOYED',
    this.off = 'RETRACTED',
    this.alert = false,
  });

  final IconData? icon;

  /// What pressing the key triggers in the game; `null` for states the
  /// player cannot change with a key.
  final GameAction? action;
  final bool Function(Status status) _state;
  final String on, off;

  /// Whether "on" is bad news: shown in the colour of danger.
  final bool alert;

  /// The key's title in the language of the player.
  String get title => switch (this) {
    landingGear => tr('LANDING GEAR'),
    cargoScoop => tr('CARGO SCOOP'),
    hardpoints => tr('HARDPOINTS'),
    flightAssist => tr('FLIGHT ASSIST'),
    shipLights => tr('SHIP LIGHTS'),
    nightVision => tr('NIGHT VISION'),
    supercruise => tr('SUPERCRUISE'),
    massLock => tr('MASS LOCK'),
    silentRunning => tr('SILENT RUNNING'),
    shields => tr('SHIELDS'),
    none => tr('Nothing'),
  };

  /// The word for [state] in the language of the player; a dash where the
  /// game writes no status.
  String stateText(final bool? state) => switch (state) {
    null => '—',
    true => _word(on),
    false => _word(off),
  };

  static String _word(final String word) => switch (word) {
    'ON' => tr('ON'),
    'OFF' => tr('OFF'),
    'LOCKED' => tr('LOCKED'),
    'CLEAR' => tr('CLEAR'),
    'ONLINE' => tr('ONLINE'),
    'OFFLINE' => tr('OFFLINE'),
    'DEPLOYED' => tr('DEPLOYED'),
    _ => tr('RETRACTED'),
  };

  /// Its state in [status]; `null` while the game writes none.
  bool? stateIn(final Status status) =>
      this == none || status.offline ? null : _state(status);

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
    massLock,
  ];
}

bool _landingGear(final Status s) => s.landingGearDown;
bool _cargoScoop(final Status s) => s.cargoScoopDeployed;
bool _hardpoints(final Status s) => s.hardpointsDeployed;
bool _flightAssist(final Status s) => !s.flightAssistOff;
bool _lights(final Status s) => s.lightsOn;
bool _nightVision(final Status s) => s.nightVision;
bool _supercruise(final Status s) => s.supercruise;
bool _massLock(final Status s) => s.fsdMassLocked;
bool _silentRunning(final Status s) => s.silentRunning;
bool _shields(final Status s) => s.shieldsUp;
bool _never(final Status s) => false;

/// What one display key shows: everything its picture depends on.
@immutable
class DisplayKeyFace {
  const DisplayKeyFace(this.function, this.state, this.accent, this.danger);

  final DisplayKeyFunction function;

  /// `null` while the game writes no status.
  final bool? state;

  /// The HUD colour and the colour of danger, as ARGB.
  final int accent, danger;

  @override
  bool operator ==(final Object other) =>
      other is DisplayKeyFace &&
      other.function == function &&
      other.state == state &&
      other.accent == accent &&
      other.danger == danger;

  @override
  int get hashCode => Object.hash(function, state, accent, danger);
}

/// Paints a [DisplayKeyFace] as the game's HUD would: lit in its colour
/// while on, dim while off.
class DisplayKeyPainter extends CustomPainter {
  const DisplayKeyPainter(this.face);

  final DisplayKeyFace face;

  @override
  void paint(final Canvas canvas, final Size size) {
    final s = size.shortestSide;
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.black);
    final function = face.function;
    if (function == DisplayKeyFunction.none) return;
    final colour = Color(
      face.state == true && function.alert ? face.danger : face.accent,
    );
    final on = face.state == true;
    final ink = on ? colour : Color.lerp(Colors.black, colour, .45)!;
    final frame = (Offset.zero & size).deflate(s * .04);
    if (on) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(frame, Radius.circular(s * .08)),
        Paint()..color = colour.withValues(alpha: .18),
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(frame, Radius.circular(s * .08)),
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * (on ? .05 : .025),
    );
    void text(
      final String text,
      final double top,
      final double height,
      final TextStyle style,
    ) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: style.copyWith(fontSize: height),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        maxLines: 1,
      )..layout();
      final scale = (size.width * .84 / painter.width).clamp(0.0, 1.0);
      canvas
        ..save()
        ..translate(size.width / 2, top + height / 2)
        ..scale(scale);
      painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
      canvas.restore();
      painter.dispose();
    }

    final icon = function.icon;
    if (icon != null) {
      text(
        String.fromCharCode(icon.codePoint),
        s * .1,
        s * .4,
        TextStyle(
          color: ink,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
        ),
      );
    }
    const font = TextStyle(fontFamily: EdnaTheme.fontFamily);
    text(
      function.title,
      s * .55,
      s * .13,
      font.copyWith(color: ink.withValues(alpha: on ? 1 : .8)),
    );
    text(
      function.stateText(face.state),
      s * .72,
      s * .16,
      font.copyWith(color: on ? colour : ink, fontWeight: FontWeight.bold),
    );
  }

  @override
  bool shouldRepaint(final DisplayKeyPainter old) => old.face != face;
}

/// The size of the displays: 120 by 120 pixels since firmware 1.29.
const int displayKeySize = 120;

/// [face] as the keyboard takes it: a JPEG of [displayKeySize] pixels,
/// turned a quarter clockwise, as the displays are mounted turned a
/// quarter the other way.
Future<Uint8List> renderDisplayKey(final DisplayKeyFace face) async {
  const side = displayKeySize;
  final recorder = ui.PictureRecorder();
  DisplayKeyPainter(
    face,
  ).paint(Canvas(recorder), const Size(side + .0, side + .0));
  final picture = recorder.endRecording();
  final image = await picture.toImage(side, side);
  picture.dispose();
  final data = await image.toByteData();
  image.dispose();
  return encodeDisplayKey(data!.buffer.asUint8List(), side);
}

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
