import 'dart:math' as math;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/input/x52_display.dart'
    show
        X52Colour,
        X52Light,
        X52Mode,
        X52Status,
        x52MaxBacklightTimeout,
        x52MaxBrightness;
import 'package:edna/input/x52_mode.dart' show X52ModeSelector;
import 'package:edna/input/x52_mode_actions.dart' show X52ModeAction;
import 'package:edna/input/x52_mouse.dart' show X52Mouse;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'package:edna/widgets/hud_toggle.dart';
import 'package:material_ui/material_ui.dart';

/// The drawing of the X52 Pro, in the orange of the HUD on transparency, so
/// that it can be recoloured like the HUD; [X52Control.at] is in its pixels.
const String x52Picture = 'assets/images/x52_pro.webp';
const Size _pictureSize = Size(928, 1075);

/// A control of the X52 Pro with something to set, and where it is on
/// [x52Picture], in its pixels; on the [stick], else on the throttle. The
/// colour of its [light], if it has one; else the backlight of the display
/// (`mfd`), the ministick as a mouse (`ministick`) or the pinkie switch as
/// Shift (`pinkie`), what the mode selector sets in the game (`mode`), or
/// the wheels below the display (`leftWheel`, `rightWheel`).
/// The callouts of the throttle are on the left, those of the stick on the
/// right, unless [onLeft] says otherwise.
class X52Control {
  const X52Control(
    this.id,
    this.at, {
    required this.stick,
    this.light,
    this.onLeft,
  });

  final String id;
  final Offset at;
  final bool stick;
  final X52Light? light;

  /// Whether its callout is on the left, if not as its device says.
  final bool? onLeft;

  /// Whether its callout is on the left of the drawing.
  bool get left => onLeft ?? !stick;

  /// The display has a second slider and its label.
  double get _height => id == 'mfd' ? 118 : 66;

  String get label => switch (id) {
    'fire' => tr('Fire button'),
    'a' => tr('Button A'),
    'b' => tr('Button B'),
    'pov2' => tr('POV hat 2'),
    't1t2' => tr('Toggles T1 and T2'),
    't3t4' => tr('Toggles T3 and T4'),
    't5t6' => tr('Toggles T5 and T6'),
    'throttleLights' => tr('Lights of the throttle scale'),
    'd' => tr('Button D'),
    'e' => tr('Button E'),
    'clutch' => tr('Clutch button (i)'),
    'ministick' => tr('Ministick as mouse'),
    'pinkie' => tr('Pinkie switch as Shift'),
    'mfd' => tr('Display'),
    'mode' => tr('Mode selector'),
    'leftWheel' => tr('Left wheel: activity'),
    'rightWheel' => tr('Right wheel: overlay'),
    _ => id,
  };
}

const List<X52Control> x52Controls = [
  // The stick. The wheel of the mode selector is on the right of its head;
  // its callout has the free room on the left, above the throttle.
  X52Control('mode', Offset(732, 68), stick: true, onLeft: true),
  X52Control('fire', Offset(675, 100), stick: true, light: X52Light.fire),
  X52Control('a', Offset(714, 95), stick: true, light: X52Light.a),
  X52Control('pov2', Offset(647, 122), stick: true, light: X52Light.pov2),
  X52Control('b', Offset(710, 142), stick: true, light: X52Light.b),
  X52Control('pinkie', Offset(720, 400), stick: true),
  X52Control('t5t6', Offset(790, 642), stick: true, light: X52Light.t5t6),
  X52Control('t3t4', Offset(742, 662), stick: true, light: X52Light.t3t4),
  X52Control('t1t2', Offset(697, 685), stick: true, light: X52Light.t1t2),
  // The throttle.
  X52Control('e', Offset(260, 405), stick: false, light: X52Light.e),
  X52Control('d', Offset(317, 450), stick: false, light: X52Light.d),
  X52Control('ministick', Offset(322, 482), stick: false),
  X52Control('clutch', Offset(360, 520), stick: false, light: X52Light.clutch),
  X52Control('mfd', Offset(415, 795), stick: false),
  X52Control('leftWheel', Offset(440, 905), stick: false),
  X52Control('rightWheel', Offset(520, 862), stick: false),
  X52Control(
    'throttleLights',
    Offset(262, 800),
    stick: false,
    light: X52Light.throttle,
  ),
];

/// The card, in its own units: scaled to the width there is.
const Size _card = Size(1200, 800);
const double _calloutWidth = 250;
const double _margin = 8;
const double _gap = 6;

/// How wide the card is drawn: as wide as there is room, but no narrower
/// than [_minWidth] (it scrolls then) and no wider than [_maxWidth].
const double _minWidth = 760, _maxWidth = 1320;

/// The drawing, in the units of the card: as high as the card, centred.
final double _pictureScale = _card.height / _pictureSize.height;
final Rect _picture = Rect.fromLTWH(
  (_card.width - _pictureSize.width * _pictureScale) / 2,
  0,
  _pictureSize.width * _pictureScale,
  _card.height,
);

/// Where [control] is on the card.
Offset _onCard(final X52Control control) =>
    _picture.topLeft + control.at * _pictureScale;

/// The callouts of one side of the card, top to bottom, each as near to
/// the height of its control as the others leave room for.
Map<String, Rect> _layout(
  final List<X52Control> controls, {
  required final bool left,
}) {
  final sorted = [...controls]
    ..sort((a, b) => _onCard(a).dy.compareTo(_onCard(b).dy));
  final tops = <double>[];
  var next = _margin;
  for (final control in sorted) {
    final top = math.max(next, _onCard(control).dy - control._height / 2);
    tops.add(top);
    next = top + control._height + _gap;
  }
  // Too low at the end: moved up as far as needed.
  var limit = _card.height - _margin;
  for (var i = sorted.length - 1; i >= 0; i--) {
    tops[i] = math.min(tops[i], limit - sorted[i]._height);
    limit = tops[i] - _gap;
  }
  final x = left ? _margin : _card.width - _margin - _calloutWidth;
  return {
    for (var i = 0; i < sorted.length; i++)
      sorted[i].id: Rect.fromLTWH(x, tops[i], _calloutWidth, sorted[i]._height),
  };
}

/// The callouts, by the id of their control, see [X52Control.left].
final Map<String, Rect> _callouts = {
  ..._layout(x52Controls.where((final c) => c.left).toList(), left: true),
  ..._layout(x52Controls.where((final c) => !c.left).toList(), left: false),
};

/// For tests: the callouts on the card, by the id of their control.
@visibleForTesting
Map<String, Rect> get x52Callouts => _callouts;

/// For tests: the card.
@visibleForTesting
Size get x52Card => _card;

/// [picture] in the colours of the app, see `HudColors.pictureMatrix`.
Widget _recoloured(final Widget picture) => switch (HudColors().pictureMatrix) {
  null => picture,
  final matrix => ColorFiltered(
    colorFilter: ColorFilter.matrix(matrix),
    child: picture,
  ),
};

/// The X52 Pro as on a printed bindings card: its drawing, and around it a
/// callout for each control with a line to it. Pointing at a callout - or
/// tapping it - highlights its line and its control; the callouts of
/// controls with a light choose its colour, see
/// `EdnaAppSettings.x52Colours`, in [mode].
class X52LightsEditor extends StatefulWidget {
  const X52LightsEditor({super.key, required this.mode});

  final X52Mode mode;

  @override
  State<X52LightsEditor> createState() => _X52LightsEditorState();
}

class _X52LightsEditorState extends State<X52LightsEditor> {
  /// The control whose callout is pointed at or was tapped.
  String? _selected;

  void _select(final String? id) {
    if (id != _selected) setState(() => _selected = id);
  }

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([EdnaAppSettings(), HudColors()]),
    builder: (final context, _) {
      final colours = EdnaAppSettings().x52Colours(widget.mode);
      return LayoutBuilder(
        builder: (final context, final constraints) {
          final width = constraints.maxWidth.clamp(_minWidth, _maxWidth);
          final card = SizedBox(
            width: width,
            height: width * _card.height / _card.width,
            child: FittedBox(
              child: SizedBox.fromSize(
                size: _card,
                child: Stack(
                  children: [
                    Positioned.fromRect(
                      rect: _picture,
                      child: _recoloured(
                        Image.asset(
                          x52Picture,
                          fit: BoxFit.contain,
                          semanticLabel: tr('Drawing of the X52 Pro'),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _LinesPainter(
                            selected: _selected,
                            accent: EdnaTheme.orange,
                            line: EdnaTheme.label,
                          ),
                        ),
                      ),
                    ),
                    for (final control in x52Controls)
                      Positioned.fromRect(
                        rect: _callouts[control.id]!,
                        child: _Callout(
                          mode: widget.mode,
                          control: control,
                          selected: control.id == _selected,
                          colour: switch (control.light) {
                            null => null,
                            final light => colours[light] ?? light.powerOn,
                          },
                          onEnter: () => _select(control.id),
                          onExit: () {
                            if (_selected == control.id) _select(null);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
          return constraints.maxWidth < _minWidth
              ? SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: card,
                )
              : card;
        },
      );
    },
  );
}

/// How a light of [colour] is drawn; `null` if dark.
Color? _glow(final X52Colour colour) => switch (colour) {
  X52Colour.off => null,
  X52Colour.on => const Color(0xFFFFF1DC),
  X52Colour.green => const Color(0xFF3CD070),
  X52Colour.amber => const Color(0xFFFFB300),
  X52Colour.red => const Color(0xFFFF3B30),
};

String _colourName(final X52Colour colour) => switch (colour) {
  X52Colour.off => tr('Off'),
  X52Colour.on => tr('On'),
  X52Colour.green => tr('Green'),
  X52Colour.amber => tr('Amber'),
  X52Colour.red => tr('Red'),
};

/// The callout of one control: its name and, if it has a light, the
/// colours it can have, the current one ringed.
class _Callout extends StatelessWidget {
  const _Callout({
    required this.mode,
    required this.control,
    required this.selected,
    required this.colour,
    required this.onEnter,
    required this.onExit,
  });

  final X52Mode mode;
  final X52Control control;
  final bool selected;

  /// The colour of its light; `null` if it has none.
  final X52Colour? colour;

  /// Pointed at or tapped; and no more pointed at.
  final VoidCallback onEnter, onExit;

  @override
  Widget build(final BuildContext context) {
    final light = control.light;
    final settings = EdnaAppSettings();
    final theme = Theme.of(context);
    return MouseRegion(
      onEnter: (_) => onEnter(),
      onExit: (_) => onExit(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onEnter,
        child: AnimatedContainer(
          key: ValueKey('x52-callout-${control.id}'),
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: selected
                ? Color.lerp(EdnaTheme.panelBg, EdnaTheme.orange, 0.14)
                : EdnaTheme.panelBg.withValues(alpha: 0.88),
            border: Border.all(
              color: selected ? EdnaTheme.orange : EdnaTheme.panelBorder,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                control.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: EdnaTheme.fontLarge,
                  height: 1.25,
                  color: selected
                      ? EdnaTheme.orange
                      : EdnaTheme.textHighEmphasis,
                ),
              ),
              if (control.id == 'mfd')
                _Backlight(mode: mode, onEnter: onEnter, onExit: onExit)
              else if (control.id == 'ministick')
                _MouseMode(mode: mode, onEnter: onEnter, onExit: onExit)
              else if (control.id == 'pinkie')
                _Switch(
                  id: 'x52-pinkie-shift',
                  value: settings.x52PinkieShift(mode),
                  onChanged: (final on) => settings.setX52PinkieShift(mode, on),
                  onEnter: onEnter,
                  onExit: onExit,
                  tooltip: tr(
                    'Holds Shift for bindings with Shift in the game, and '
                    'lights SHIFT on the display.',
                  ),
                )
              else if (control.id == 'leftWheel')
                _Switch(
                  id: 'x52-activity-wheel',
                  value: settings.x52ActivityWheel(mode),
                  onChanged: (final on) =>
                      settings.setX52ActivityWheel(mode, on),
                  onEnter: onEnter,
                  onExit: onExit,
                  tooltip: tr(
                    'Turn the wheel to switch the activity: down for the next, '
                    'up for the one before. The display names the new one.',
                  ),
                )
              else if (control.id == 'rightWheel')
                _Switch(
                  id: 'x52-overlay-wheel',
                  value: settings.x52OverlayWheel(mode),
                  onChanged: (final on) =>
                      settings.setX52OverlayWheel(mode, on),
                  onEnter: onEnter,
                  onExit: onExit,
                  tooltip: tr(
                    'Turn the wheel to change the opacity of the background '
                    'of the overlay, from 30 to 100 %; click it to switch '
                    'the debug view of the overlay on or off.',
                  ),
                )
              else if (control.id == 'mode')
                _ModeAction(mode: mode, onEnter: onEnter, onExit: onExit)
              else if (light != null)
                Row(
                  children: [
                    for (final c in light.colours)
                      _Swatch(
                        c,
                        key: ValueKey('x52-colour-${light.name}-${c.name}'),
                        selected: c == colour,
                        onTap: () {
                          onEnter();
                          settings.setX52Colour(mode, light, c);
                        },
                        // Working a colour with the keys lights its line.
                        onFocus: (final on) => on ? onEnter() : onExit(),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// How bright the display is and how long it stays lit after a text change.
class _Backlight extends StatelessWidget {
  const _Backlight({
    required this.mode,
    required this.onEnter,
    required this.onExit,
  });

  final X52Mode mode;
  final VoidCallback onEnter, onExit;

  Widget _slider(final IconData icon, final Slider slider) => SizedBox(
    height: 32,
    child: Row(
      children: [
        Icon(icon, size: 18, color: EdnaTheme.label),
        Expanded(child: slider),
      ],
    ),
  );

  String _timeout(final double value) => value.round() == 0
      ? tr('Backlight always on')
      : tr('Backlight off after {seconds} s', {'seconds': value.round()});

  @override
  Widget build(final BuildContext context) {
    final settings = EdnaAppSettings();
    final brightness = settings.x52Brightness(mode);
    final timeout = settings.x52BacklightTimeout(mode).toDouble();
    return Focus(
      onFocusChange: (final on) => on ? onEnter() : onExit(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _slider(
            Icons.brightness_6_outlined,
            Slider(
              key: const ValueKey('x52-brightness'),
              value: brightness.toDouble(),
              max: x52MaxBrightness.toDouble(),
              divisions: 16,
              label: '${(brightness * 100 / x52MaxBrightness).round()} %',
              onChangeStart: (_) => onEnter(),
              onChanged: (final value) =>
                  settings.setX52Brightness(mode, value.round()),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _timeout(timeout),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          _slider(
            Icons.timer_outlined,
            Slider(
              key: const ValueKey('x52-backlight-timeout'),
              value: timeout,
              max: x52MaxBacklightTimeout.toDouble(),
              divisions: x52MaxBacklightTimeout,
              semanticFormatterCallback: _timeout,
              onChangeStart: (_) => onEnter(),
              onChanged: (final value) =>
                  settings.setX52BacklightTimeout(mode, value.round()),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// Whether the ministick moves the pointer, and what keeps it from doing so.
class _MouseMode extends StatelessWidget {
  const _MouseMode({
    required this.mode,
    required this.onEnter,
    required this.onExit,
  });

  final X52Mode mode;
  final VoidCallback onEnter, onExit;

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: X52Mouse.instance,
    builder: (final context, _) {
      final on = EdnaAppSettings().x52Mouse(mode);
      final mouse = X52Mouse.instance;
      final problem = !on
          ? null
          : switch (mouse.status) {
              X52Status.noAccess => tr('No access'),
              X52Status.notFound => tr('Ministick not found'),
              X52Status.failed => tr('Failed'),
              _ => null,
            };
      return SizedBox(
        height: 32,
        child: Row(
          children: [
            Focus(
              onFocusChange: (final on) => on ? onEnter() : onExit(),
              child: HudToggle(
                key: const ValueKey('x52-mouse'),
                value: on,
                onChanged: (final value) {
                  onEnter();
                  EdnaAppSettings().setX52Mouse(mode, value);
                },
              ),
            ),
            const SizedBox(width: 8),
            if (problem != null)
              Expanded(
                child: Tooltip(
                  message: mouse.detail ?? problem,
                  child: Text(
                    problem,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: EdnaTheme.fontSmall,
                      color: EdnaTheme.warn,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// A switch for what a control does, explained in its [tooltip].
class _Switch extends StatelessWidget {
  const _Switch({
    required this.id,
    required this.value,
    required this.onChanged,
    required this.onEnter,
    required this.onExit,
    required this.tooltip,
  });

  /// The key of the toggle.
  final String id;
  final bool value;
  final ValueChanged<bool> onChanged;
  final VoidCallback onEnter, onExit;
  final String tooltip;

  @override
  Widget build(final BuildContext context) => SizedBox(
    height: 32,
    child: Row(
      children: [
        Focus(
          onFocusChange: (final on) => on ? onEnter() : onExit(),
          child: Tooltip(
            message: tooltip,
            child: HudToggle(
              key: ValueKey(id),
              value: value,
              onChanged: (final value) {
                onEnter();
                onChanged(value);
              },
            ),
          ),
        ),
      ],
    ),
  );
}

/// What turning the mode selector to [mode] sets in the game, see
/// `X52ModeActions`.
class _ModeAction extends StatelessWidget {
  const _ModeAction({
    required this.mode,
    required this.onEnter,
    required this.onExit,
  });

  final X52Mode mode;
  final VoidCallback onEnter, onExit;

  @override
  Widget build(final BuildContext context) => SizedBox(
    height: 32,
    child: Focus(
      onFocusChange: (final on) => on ? onEnter() : onExit(),
      child: Tooltip(
        message: tr(
          'Set when the selector rests on this mode, and again on boarding '
          'the ship or SRV and on entering supercruise, where the FSS '
          'opens. E.D.N.A. presses the toggles of the game only if needed, '
          'and leaves what you set with them in between.',
        ),
        child: DropdownButton<X52ModeAction>(
          key: const ValueKey('x52-mode-action'),
          underline: const SizedBox.shrink(),
          isDense: true,
          isExpanded: true,
          value: EdnaAppSettings().x52ModeAction(mode),
          onTap: onEnter,
          onChanged: (final action) => action == null
              ? null
              : EdnaAppSettings().setX52ModeAction(mode, action),
          items: [
            for (final action in X52ModeAction.values)
              DropdownMenuItem(
                value: action,
                child: Text(
                  action.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// A button in the colour of a light, struck through if dark; ringed, with
/// room between ring and colour, if [selected].
class _Swatch extends StatelessWidget {
  const _Swatch(
    this.colour, {
    super.key,
    required this.selected,
    required this.onTap,
    required this.onFocus,
  });

  final X52Colour colour;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<bool> onFocus;

  @override
  Widget build(final BuildContext context) => Tooltip(
    message: _colourName(colour),
    child: Semantics(
      selected: selected,
      child: InkResponse(
        onTap: onTap,
        onFocusChange: onFocus,
        radius: 17,
        child: Padding(
          padding: const EdgeInsets.only(right: 6),
          child: CustomPaint(
            size: const Size.square(32),
            painter: _SwatchPainter(colour, selected: selected),
          ),
        ),
      ),
    ),
  );
}

class _SwatchPainter extends CustomPainter {
  _SwatchPainter(this.colour, {required this.selected});

  final X52Colour colour;
  final bool selected;

  @override
  void paint(final Canvas canvas, final Size size) {
    final centre = size.center(Offset.zero);
    const radius = 9.0;
    final glow = _glow(colour);
    canvas
      ..drawCircle(
        centre,
        radius,
        Paint()..color = glow ?? const Color(0xFF1C1814),
      )
      // A fine light edge: dark colours stand out of the dark callout.
      ..drawCircle(
        centre,
        radius,
        Paint()
          ..color = Colors.white.withValues(alpha: glow == null ? 0.55 : 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    if (glow == null) {
      canvas.drawLine(
        centre + const Offset(-radius, radius) * 0.6,
        centre + const Offset(radius, -radius) * 0.6,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.55)
          ..strokeWidth = 1.5,
      );
    }
    if (selected) {
      // White: it stands out of green, amber and red alike.
      canvas.drawCircle(
        centre,
        radius + 5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(final _SwatchPainter old) =>
      old.colour != colour || old.selected != selected;
}

/// The lines from the callouts to their controls, and a mark on each; that
/// of the [selected] control lit.
class _LinesPainter extends CustomPainter {
  _LinesPainter({
    required this.selected,
    required this.accent,
    required this.line,
  });

  final String? selected;
  final Color accent;
  final Color line;

  @override
  void paint(final Canvas canvas, final Size size) {
    // The selected one last: on top of the others.
    final ordered = [
      ...x52Controls.where((final c) => c.id != selected),
      ...x52Controls.where((final c) => c.id == selected),
    ];
    for (final control in ordered) {
      final lit = control.id == selected;
      final box = _callouts[control.id]!;
      final target = _onCard(control);
      final start = control.left ? box.centerRight : box.centerLeft;
      // Out of the callout level first, then on to the control.
      final knee = start + Offset(control.left ? 14 : -14, 0);
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..lineTo(knee.dx, knee.dy)
        ..lineTo(target.dx, target.dy);
      // Quiet unless selected: there are many.
      final colour = lit ? accent : line.withValues(alpha: 0.4);
      if (lit) {
        // A dark edge keeps the line readable on the drawing.
        canvas.drawPath(
          path,
          Paint()
            ..color = Colors.black.withValues(alpha: 0.6)
            ..strokeWidth = 5
            ..style = PaintingStyle.stroke,
        );
      }
      canvas
        ..drawPath(
          path,
          Paint()
            ..color = colour
            ..strokeWidth = lit ? 2.5 : 1
            ..style = PaintingStyle.stroke,
        )
        ..drawCircle(target, lit ? 4 : 2.5, Paint()..color = colour);
      if (lit) {
        canvas
          ..drawCircle(
            target,
            13,
            Paint()..color = accent.withValues(alpha: 0.25),
          )
          ..drawCircle(
            target,
            13,
            Paint()
              ..color = accent
              ..strokeWidth = 2
              ..style = PaintingStyle.stroke,
          );
      }
    }
  }

  @override
  bool shouldRepaint(final _LinesPainter old) =>
      old.selected != selected || old.accent != accent || old.line != line;
}

/// One page of the [X52LightsEditor] per mode of the stick, behind tabs in
/// the colours its LED shows the modes in. It opens on the mode selected on
/// the stick and follows the selector; the clock is the same in every mode.
class X52ModePages extends StatefulWidget {
  const X52ModePages({super.key});

  @override
  State<X52ModePages> createState() => _X52ModePagesState();
}

class _X52ModePagesState extends State<X52ModePages> {
  final _selector = X52ModeSelector.instance;
  late X52Mode _shown = _selector.mode ?? X52Mode.one;

  @override
  void initState() {
    super.initState();
    _selector.addListener(_follow);
  }

  @override
  void dispose() {
    _selector.removeListener(_follow);
    super.dispose();
  }

  void _follow() {
    if (_selector.mode case final mode?) setState(() => _shown = mode);
  }

  @override
  Widget build(final BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Row(
          children: [
            for (final mode in X52Mode.values)
              Expanded(
                child: _ModeTab(
                  mode: mode,
                  selected: mode == _shown,
                  onStick: mode == _selector.mode,
                  onTap: () => setState(() => _shown = mode),
                ),
              ),
          ],
        ),
      ),
      X52LightsEditor(key: ValueKey(_shown), mode: _shown),
    ],
  );
}

/// The tab of [mode]: framed in the colour of its LED, filled with it when
/// [selected]; a lit dot if [onStick], the mode selected on the stick.
class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.mode,
    required this.selected,
    required this.onStick,
    required this.onTap,
  });

  final X52Mode mode;
  final bool selected, onStick;
  final VoidCallback onTap;

  @override
  Widget build(final BuildContext context) {
    final colour = Color(mode.argb);
    final ink = selected ? EdnaTheme.bgBlack : colour;
    final label = tr('Mode {n}', {'n': mode.number});
    return Semantics(
      selected: selected,
      button: true,
      label: onStick ? '$label, ${tr('selected on the stick')}' : label,
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('x52-mode-${mode.number}'),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? colour : colour.withValues(alpha: 0.08),
            border: Border.all(color: colour),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (onStick) ...[
                Tooltip(
                  message: tr('selected on the stick'),
                  child: Icon(Icons.circle, size: 10, color: ink),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  fontFamily: EdnaTheme.fontFamily,
                  letterSpacing: 1,
                  color: ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
