import 'dart:async' show StreamSubscription, Timer;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/pilot_activity.dart' show PilotActivity;
import 'package:edna/window/overlay_panel.dart'
    show maxOverlayOpacity, minOverlayOpacity;

import 'x52_display.dart' show X52Display, X52Mode;
import 'x52_mode.dart' show X52ModeSelector;

/// The two wheels below the display of the X52 Pro, each for what the player
/// lets it do in the selected mode (see `EdnaAppSettings.x52ActivityWheel`
/// and `x52OverlayWheel`).
///
/// Turning the left one down switches to the next activity, up to the one
/// before: the notches are counted, and the activity changes once, when none
/// came for [settle]; the display then names it. Its click is left alone: the
/// stick itself switches between its clock and its stopwatch with it (it is
/// its Function button), and nothing sent to the stick prevents that.
///
/// Turning the right one changes how opaque the background of the overlay
/// is, which the display tells; a click switches the debug view of the
/// overlay on or off. Without the overlay it does nothing.
class X52Wheels {
  X52Wheels({
    final X52ModeSelector? selector,
    final void Function(List<String> lines, {Duration time})? notice,
    this.settle = const Duration(milliseconds: 500),
  }) : _selector = selector ?? X52ModeSelector.instance,
       _notice = notice ?? X52Display.instance.notice;

  /// The one which follows the stick.
  static final X52Wheels instance = X52Wheels();

  // Buttons 34 to 38 in libx52's controller map of the X52 Pro,
  // `BTN_TRIGGER_HAPPY` + 18 to 22: Pg Up, Pg Dn, Up, Dn and MFD SELECT.
  static const int leftUp = 0x2d2, leftDown = 0x2d3;
  static const int rightUp = 0x2d4, rightDown = 0x2d5, rightClick = 0x2d6;

  /// How much a notch changes the opacity of the overlay, in percent.
  static const int opacityStep = 5;

  final X52ModeSelector _selector;
  final void Function(List<String> lines, {Duration time}) _notice;

  /// How long a wheel must rest until the activity is switched, or the
  /// opacity saved.
  final Duration settle;

  StreamSubscription<int>? _presses;

  /// The notches of the left wheel since the last switch, down less up.
  int _notches = 0;
  Timer? _switching, _saving;

  /// Follows the wheels if [enabled].
  void configure({required final bool enabled}) {
    if (enabled == (_presses != null)) return;
    if (enabled) {
      _presses = _selector.presses.listen(_onPress);
      return;
    }
    _presses?.cancel();
    _presses = null;
    _switching?.cancel();
    _switching = null;
    _notches = 0;
    if (_saving != null) _saveOpacity();
  }

  void _onPress(final int code) {
    final settings = EdnaAppSettings();
    final mode = _selector.mode ?? X52Mode.one;
    switch (code) {
      case leftUp || leftDown when settings.x52ActivityWheel(mode):
        _notches += code == leftDown ? 1 : -1;
        _switching?.cancel();
        _switching = Timer(settle, _switchActivity);
      case rightClick when settings.x52OverlayWheel(mode):
        if (settings.gameOverlay) {
          settings.gameOverlayDebug = !settings.gameOverlayDebug;
        }
      case rightUp when settings.x52OverlayWheel(mode):
        _turnOpacity(opacityStep);
      case rightDown when settings.x52OverlayWheel(mode):
        _turnOpacity(-opacityStep);
    }
  }

  void _switchActivity() {
    _switching = null;
    final settings = EdnaAppSettings();
    const all = PilotActivity.values;
    final activity =
        all[(settings.pilotActivity.index + _notches) % all.length];
    _notches = 0;
    settings.pilotActivity = activity;
    _notice(['ACTIVITY', '> ${activity.name.toUpperCase()}', '']);
  }

  void _turnOpacity(final int by) {
    final settings = EdnaAppSettings();
    // Not while nobody sees what changes.
    if (!settings.gameOverlay) return;
    // Pressing the wheel turns it a little.
    if (_selector.isHeld(rightClick)) return;
    final now = settings.overlayAppearance.value.backgroundOpacity;
    final opacity = (now + by).clamp(minOverlayOpacity, maxOverlayOpacity);
    if (opacity == now) {
      return _noticeOpacity(by > 0 ? 'AT MAXIMUM' : 'AT MINIMUM', now);
    }
    settings.previewOverlayAppearance(backgroundOpacity: opacity);
    _noticeOpacity(by > 0 ? 'INCREASED' : 'DECREASED', opacity);
    _saving?.cancel();
    _saving = Timer(settle, _saveOpacity);
  }

  void _noticeOpacity(final String what, final int percent) => _notice([
    'HUD OPACITY',
    '> $what',
    '> $percent%',
  ], time: const Duration(seconds: 2));

  void _saveOpacity() {
    _saving?.cancel();
    _saving = null;
    EdnaAppSettings().saveOverlayAppearance();
  }
}
