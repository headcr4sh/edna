import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

/// The light of the cockpit: bloom around lit lines, the slow breathing of the
/// holographic displays and the flicker with which a panel comes up.
abstract final class HudFx {
  /// Keeps everything still: tests wait for the screen to settle, which a
  /// breathing backdrop never does.
  static bool still = false;

  /// Whether to animate in [context]: unless the system asks for less motion.
  static bool animate(final BuildContext context) =>
      !still && !MediaQuery.disableAnimationsOf(context);

  /// The bloom of a lit element of the colour [color]: a tight bright core
  /// and a wide soft halo.
  static List<BoxShadow> bloom(
    final Color color, {
    final double strength = 1,
  }) => [
    BoxShadow(
      color: color.withValues(alpha: 0.45 * strength),
      blurRadius: 6 * strength,
    ),
    BoxShadow(
      color: color.withValues(alpha: 0.22 * strength),
      blurRadius: 18 * strength,
      spreadRadius: 1,
    ),
  ];

  /// The glow of lettering of the colour [color].
  static List<Shadow> textBloom(
    final Color color, {
    final double strength = 1,
  }) => [
    Shadow(color: color.withValues(alpha: 0.7 * strength), blurRadius: 4),
    Shadow(color: color.withValues(alpha: 0.35 * strength), blurRadius: 14),
  ];

  /// How long a panel takes to come up. An estimate, like the steps of
  /// [flicker]: nobody wrote down those of the game.
  static const Duration revealTime = Duration(milliseconds: 520);

  /// How bright a hologram is while it comes up, for the progress [t] from 0
  /// to 1: it flickers a few times before it holds.
  static double flicker(final double t) {
    if (t >= 1) return 1;
    const keys = [0.0, 0.7, 0.15, 0.9, 0.45, 1.0, 0.8, 1.0];
    final x = t * (keys.length - 1);
    final i = x.floor();
    return ui.lerpDouble(keys[i], keys[i + 1], x - i)!;
  }
}

/// Ticks at most [fps] times a second while [HudFx.animate], so that the
/// ambient light of the backdrop costs little: it changes slowly, 60 frames a
/// second would not look any different.
class _AmbientClock extends ChangeNotifier {
  _AmbientClock(final TickerProvider vsync) {
    _ticker = vsync.createTicker(_tick);
  }

  static const int fps = 30;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  Duration _elapsed = Duration.zero;

  /// Seconds since the clock started.
  double get seconds => _elapsed.inMicroseconds / 1e6;

  void _tick(final Duration elapsed) {
    if (elapsed - _last < Duration(microseconds: 1000000 ~/ fps)) return;
    _last = elapsed;
    _elapsed = elapsed;
    notifyListeners();
  }

  set running(final bool value) {
    if (value && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!value && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

/// The screen of a cockpit rather than a sheet of paper: an even light of
/// the HUD colour which slowly breathes, faint stars, the grid of the galaxy
/// map and a darker lower edge. Nothing round: round glows would sit on every
/// page like stains. Drawn behind everything.
class HudBackdrop extends StatefulWidget {
  const HudBackdrop({super.key, required this.accent, required this.child});

  final Color accent;
  final Widget child;

  @override
  State<HudBackdrop> createState() => _HudBackdropState();
}

class _HudBackdropState extends State<HudBackdrop>
    with SingleTickerProviderStateMixin {
  late final _AmbientClock _clock = _AmbientClock(this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _clock.running = HudFx.animate(context);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      Positioned.fill(
        child: IgnorePointer(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // What does not move, painted once.
              RepaintBoundary(
                child: CustomPaint(painter: _StaticHolo(widget.accent)),
              ),
              RepaintBoundary(
                child: CustomPaint(
                  painter: _AmbientHolo(widget.accent, _clock),
                ),
              ),
            ],
          ),
        ),
      ),
      RepaintBoundary(child: widget.child),
    ],
  );
}

const Color _deep = Color(0xFF050404);
const Color _black = Color(0xFF070605);

class _StaticHolo extends CustomPainter {
  const _StaticHolo(this.accent);

  final Color accent;

  @override
  void paint(final Canvas canvas, final Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = _deep);
    // The grid of the galaxy map, even all over: nothing round on the screen.
    final grid = Paint()
      ..color = accent.withValues(alpha: 0.045)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 64) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = 0.0; y < size.height; y += 64) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    // Small crosses where the lines of the grid meet, as on the galaxy map.
    final cross = Paint()
      ..color = accent.withValues(alpha: 0.07)
      ..strokeWidth = 1.2;
    for (var x = 0.0; x < size.width; x += 128) {
      for (var y = 0.0; y < size.height; y += 128) {
        canvas
          ..drawLine(Offset(x - 4, y), Offset(x + 4, y), cross)
          ..drawLine(Offset(x, y - 4), Offset(x, y + 4), cross);
      }
    }
  }

  @override
  bool shouldRepaint(final _StaticHolo old) => old.accent != accent;
}

class _AmbientHolo extends CustomPainter {
  _AmbientHolo(this.accent, this.clock) : super(repaint: clock);

  final Color accent;
  final _AmbientClock clock;

  /// The stars: x and y from 0 to 1, size and phase of the twinkle.
  static final List<(double, double, double, double)> _stars = () {
    final random = math.Random(1984);
    return [
      for (var i = 0; i < 140; i++)
        (
          random.nextDouble(),
          random.nextDouble(),
          0.4 + random.nextDouble() * random.nextDouble() * 1.4,
          random.nextDouble() * math.pi * 2,
        ),
    ];
  }();

  @override
  void paint(final Canvas canvas, final Size size) {
    final t = clock.seconds;
    final rect = Offset.zero & size;
    final breathe = 0.5 + 0.5 * math.sin(t * 0.35);

    // The light of the HUD, even across the screen, breathing slowly. Even:
    // a brighter top would show as a band of colour below the app bar, and
    // round glows would sit on every page like stains.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(_black, accent, 0.05 + 0.015 * breathe)!,
            Color.lerp(_black, accent, 0.035 + 0.01 * breathe)!,
          ],
        ).createShader(rect),
    );

    // Stars, twinkling.
    final star = Paint();
    for (final (x, y, r, phase) in _stars) {
      final twinkle = 0.5 + 0.5 * math.sin(t * (0.6 + r) + phase);
      star.color = Color.lerp(
        Colors.white,
        accent,
        0.3,
      )!.withValues(alpha: 0.08 + 0.22 * twinkle * (r / 1.8));
      canvas.drawCircle(Offset(x * size.width, y * size.height), r, star);
    }

    // The canopy darkens towards the bottom, eased so that no edge shows.
    // Not at the sides: next to the navigation, or around a page narrower
    // than the window, darker sides read as black columns.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Color(0x47000000),
            Color(0x24000000),
            Color(0x0A000000),
            Color(0x00000000),
          ],
          stops: [0, 0.08, 0.18, 0.3],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(final _AmbientHolo old) =>
      old.accent != accent || old.clock != clock;
}

/// Brings [child] up as the game does with the panels of the cockpit, which
/// flicker into view when the pilot turns to them. Give it a new key to play it again, e.g. the id of the page.
class HoloReveal extends StatefulWidget {
  const HoloReveal({
    super.key,
    required this.child,
    this.duration = HudFx.revealTime,
  });

  final Widget child;
  final Duration duration;

  @override
  State<HoloReveal> createState() => _HoloRevealState();
}

class _HoloRevealState extends State<HoloReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  bool _started = false;

  // The child keeps its state when the reveal ends and the effects around it
  // go: without the key, everything below would be built anew - logos
  // loaded again, scroll positions lost.
  final GlobalKey _childKey = GlobalKey();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (HudFx.animate(context)) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: KeyedSubtree(key: _childKey, child: widget.child),
    builder: (final context, final child) {
      final t = _controller.value;
      if (t >= 1) return child!;
      return Opacity(opacity: HudFx.flicker(t).clamp(0, 1), child: child);
    },
  );
}

/// The transition of pages pushed over others, such as the preferences: like
/// any other panel, see [HoloReveal], the new page flickers into view while
/// the one below is gone at once. Going back, the page below does.
class HudPageTransitionsBuilder extends PageTransitionsBuilder {
  const HudPageTransitionsBuilder();

  /// No time at all while [HudFx.still]: the new page simply replaces the
  /// old one. Asked for when a page is pushed or popped.
  @override
  Duration get transitionDuration =>
      HudFx.still ? Duration.zero : HudFx.revealTime;

  @override
  Widget buildTransitions<T>(
    final PageRoute<T> route,
    final BuildContext context,
    final Animation<double> animation,
    final Animation<double> secondaryAnimation,
    final Widget child,
  ) {
    final flicker = HudFx.animate(context);
    return AnimatedBuilder(
      animation: Listenable.merge([animation, secondaryAnimation]),
      child: child,
      // The page leaving and the page covered are hidden at once, rather than
      // drawn over each other until the time of the transition is up.
      builder: (final context, final child) => Offstage(
        offstage:
            animation.status == AnimationStatus.reverse ||
            secondaryAnimation.status == AnimationStatus.forward ||
            secondaryAnimation.status == AnimationStatus.completed,
        child: Opacity(
          opacity: flicker
              ? HudFx.flicker(
                  math.min(animation.value, 1 - secondaryAnimation.value),
                ).clamp(0, 1)
              : 1,
          child: child,
        ),
      ),
    );
  }
}

/// The app bar of the cockpit: [child] with a band of the HUD colour fading
/// down behind it and a lit rule below.
class HudAppBar extends StatelessWidget implements PreferredSizeWidget {
  const HudAppBar({super.key, required this.child});

  final PreferredSizeWidget child;

  @override
  Size get preferredSize => child.preferredSize;

  @override
  Widget build(final BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                // Dark glass over the even light of the backdrop: the rule
                // below is the only edge between bar and page.
                colors: [
                  Colors.black.withValues(alpha: 0.55),
                  Colors.black.withValues(alpha: 0.35),
                ],
              ),
            ),
          ),
        ),
        Theme(
          data: Theme.of(context).copyWith(
            appBarTheme: Theme.of(context).appBarTheme.copyWith(
              backgroundColor: Colors.transparent,
              shape: const Border(),
            ),
          ),
          child: child,
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 12,
          child: IgnorePointer(child: CustomPaint(painter: _LitRule(accent))),
        ),
      ],
    );
  }
}

/// The lit rule below the app bar.
class _LitRule extends CustomPainter {
  const _LitRule(this.accent);

  final Color accent;

  @override
  void paint(final Canvas canvas, final Size size) {
    final y = size.height - 1;
    // As bright all along, a faint glow above and below it, fading in and
    // out over a few pixels at its ends. Plain fills with the ends taken
    // out: Impeller draws one gradient across the width, with its stops
    // close together at the ends, lit on far past its first stops.
    final fade = math.min(24.0, size.width / 2);
    canvas
      ..saveLayer(Offset.zero & size, Paint())
      ..drawRect(
        Rect.fromLTRB(0, y - 2, size.width, y + 3),
        Paint()..color = accent.withValues(alpha: 0.12),
      )
      ..drawRect(
        Rect.fromLTRB(0, y - 1, size.width, y + 2),
        Paint()..color = accent.withValues(alpha: 0.15),
      )
      ..drawRect(
        Rect.fromLTRB(0, y, size.width, y + 1),
        Paint()..color = accent.withValues(alpha: 0.7),
      );
    for (final (end, from) in [
      (Rect.fromLTRB(0, 0, fade, size.height), Alignment.centerLeft),
      (
        Rect.fromLTRB(size.width - fade, 0, size.width, size.height),
        Alignment.centerRight,
      ),
    ]) {
      canvas.drawRect(
        end,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..shader = LinearGradient(
            begin: from,
            end: -from,
            colors: const [Color(0xCC000000), Color(0x00000000)],
          ).createShader(end),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(final _LitRule old) => old.accent != accent;
}

/// A short upright rule between groups of controls, e.g. in the app bar: a
/// faint lit line, fading out at its ends.
class HudVerticalRule extends StatelessWidget {
  const HudVerticalRule({super.key, this.height = 24, this.gap = 8});

  final double height;

  /// The room on either side.
  final double gap;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: gap),
    child: IgnorePointer(
      child: CustomPaint(
        size: Size(3, height),
        painter: _UprightRule(Theme.of(context).colorScheme.primary),
      ),
    ),
  );
}

class _UprightRule extends CustomPainter {
  const _UprightRule(this.accent);

  final Color accent;

  @override
  void paint(final Canvas canvas, final Size size) {
    final x = size.width / 2;
    final rect = Offset.zero & size;
    final fade = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        accent.withValues(alpha: 0),
        accent.withValues(alpha: 0.55),
        accent.withValues(alpha: 0),
      ],
    ).createShader(rect);
    canvas
      ..drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..shader = fade
          ..strokeWidth = 3
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      )
      ..drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..shader = fade
          ..strokeWidth = 1,
      );
  }

  @override
  bool shouldRepaint(final _UprightRule old) => old.accent != accent;
}
