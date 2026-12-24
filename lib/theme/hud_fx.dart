import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart' show SchedulerBinding, Ticker;
import 'package:material_ui/material_ui.dart';

/// The light of the cockpit: bloom around lit lines, the slow breathing of the
/// holographic displays, the sweep of light which refreshes them and the
/// flicker with which a panel comes up.
abstract final class HudFx {
  /// Whether the HUD moves: the backdrop breathes, pages come up like the
  /// holograms of the cockpit. Off, everything is still - for slow devices,
  /// for players who find it distracting and for tests, which wait for the
  /// screen to settle.
  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);

  /// Keeps everything still whatever [enabled] says: tests wait for the
  /// screen to settle, which a breathing backdrop never does.
  static bool still = false;

  /// Whether, with [enabled], the scan lines over the backdrop and the light
  /// running along the rules and the moving planets of the logo are shown
  /// too: some players want the HUD lit, but not these.
  static final ValueNotifier<bool> ambient = ValueNotifier<bool>(true);

  /// Tells when [enabled] or [ambient] change.
  static final Listenable changes = Listenable.merge([enabled, ambient]);

  /// Whether to animate in [context]: [enabled] and the system does not ask
  /// for less motion.
  static bool animate(final BuildContext context) =>
      enabled.value && !still && !MediaQuery.disableAnimationsOf(context);

  /// Whether the scan lines are drawn: [enabled] and [ambient].
  static bool get scanLines => enabled.value && ambient.value;

  /// Whether light runs along the rules and the planets of the logo move in
  /// [context]: [animate] and [ambient].
  static bool animateAmbient(final BuildContext context) =>
      ambient.value && animate(context);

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

/// Ticks at most [fps] times a second while [HudFx.animateAmbient], so that the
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

  /// Whether the clock runs: stopped, what only passes by (the sweeping
  /// band) is not drawn, rather than frozen where it was.
  bool get moving => _ticker.isActive;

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
      notifyListeners();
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
/// map, scan lines, a band of light now and then sweeping down like the
/// refresh of a hologram and darker edges. Nothing round: round glows would
/// sit on every page like stains. Drawn behind everything.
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
  void initState() {
    super.initState();
    HudFx.changes.addListener(_update);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  void _update() {
    if (!mounted) return;
    _clock.running = HudFx.animateAmbient(context);
    // The scan lines and the sweeping band come and go with [HudFx.ambient].
    setState(() {});
  }

  @override
  void dispose() {
    HudFx.changes.removeListener(_update);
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
                child: CustomPaint(
                  painter: _StaticHolo(
                    widget.accent,
                    scanLines: HudFx.scanLines,
                  ),
                ),
              ),
              RepaintBoundary(
                child: CustomPaint(
                  painter: _AmbientHolo(
                    widget.accent,
                    _clock,
                    sweep: HudFx.ambient.value,
                  ),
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
  const _StaticHolo(this.accent, {required this.scanLines});

  final Color accent;
  final bool scanLines;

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
    if (!scanLines) return;
    // Scan lines.
    final scan = Paint()
      ..color = Colors.black.withValues(alpha: 0.18)
      ..strokeWidth = 1;
    for (var y = 0.0; y < size.height; y += 3) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), scan);
    }
  }

  @override
  bool shouldRepaint(final _StaticHolo old) =>
      old.accent != accent || old.scanLines != scanLines;
}

class _AmbientHolo extends CustomPainter {
  _AmbientHolo(this.accent, this.clock, {required this.sweep})
    : super(repaint: clock);

  final Color accent;
  final _AmbientClock clock;

  /// Whether the band of light sweeps down now and then.
  final bool sweep;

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

    // The band of light refreshing the hologram: every 9 s it runs down.
    const period = 9.0;
    final p = (t % period) / 3.2; // runs for 3.2 s, then rests
    if (sweep && clock.moving && p <= 1) {
      final y = -80 + (size.height + 160) * Curves.easeInOut.transform(p);
      final band = Rect.fromLTWH(0, y - 80, size.width, 160);
      canvas.drawRect(
        band,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accent.withValues(alpha: 0),
              accent.withValues(alpha: 0.03),
              accent.withValues(alpha: 0.05),
              accent.withValues(alpha: 0),
            ],
            // Soft at both ends: a hard edge would read as a line.
            stops: const [0, 0.55, 0.8, 1],
          ).createShader(band),
      );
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
      old.accent != accent || old.clock != clock || old.sweep != sweep;
}

/// Brings [child] up like a hologram of the cockpit: a bright line of light
/// runs down and leaves the panel behind it, flickering a few times before it
/// holds. Give it a new key to play it again, e.g. the id of the page.
class HoloReveal extends StatefulWidget {
  const HoloReveal({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 520),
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
  Widget build(final BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _controller,
      child: KeyedSubtree(key: _childKey, child: widget.child),
      builder: (final context, final child) {
        final t = _controller.value;
        if (t >= 1) return child!;
        final sweep = Curves.easeOutCubic.transform(t);
        return Stack(
          fit: StackFit.passthrough,
          children: [
            Opacity(
              opacity: HudFx.flicker(t).clamp(0, 1),
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (final bounds) => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: const [
                    Colors.white,
                    Colors.white,
                    Colors.transparent,
                  ],
                  stops: [0, sweep, math.min(1, sweep + 0.08)],
                ).createShader(bounds),
                child: child,
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _RevealLine(accent, sweep, 1 - t)),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RevealLine extends CustomPainter {
  const _RevealLine(this.accent, this.position, this.strength);

  final Color accent;
  final double position;
  final double strength;

  @override
  void paint(final Canvas canvas, final Size size) {
    final y = size.height * position;
    final glow = Rect.fromLTWH(0, y - 36, size.width, 40);
    canvas
      ..drawRect(
        glow,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accent.withValues(alpha: 0),
              accent.withValues(alpha: 0.18 * strength),
            ],
          ).createShader(glow),
      )
      ..drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = accent.withValues(alpha: 0.6 * strength)
          ..strokeWidth = 3
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      )
      ..drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = Color.lerp(
            accent,
            Colors.white,
            0.5,
          )!.withValues(alpha: strength)
          ..strokeWidth = 1,
      );
  }

  @override
  bool shouldRepaint(final _RevealLine old) =>
      old.position != position ||
      old.strength != strength ||
      old.accent != accent;
}

/// The transition of pages pushed over others, such as the preferences: the
/// way the panels of the cockpit deploy. The page below dims away while a lit
/// line draws out from the middle of the screen; the line opens up into the
/// new page, its edges glowing, and the content comes up behind them. Going
/// back plays it backwards, and the page below comes up again.
class HudPageTransitionsBuilder extends PageTransitionsBuilder {
  const HudPageTransitionsBuilder();

  /// No time at all while the effects are off: the new page simply replaces
  /// the old one. Asked for when a page is pushed or popped.
  @override
  Duration get transitionDuration => HudFx.enabled.value && !HudFx.still
      ? const Duration(milliseconds: 520)
      : Duration.zero;

  @override
  Widget buildTransitions<T>(
    final PageRoute<T> route,
    final BuildContext context,
    final Animation<double> animation,
    final Animation<double> secondaryAnimation,
    final Widget child,
  ) {
    if (!HudFx.animate(context)) {
      return _Cut(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      );
    }
    return _PanelDeploy(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }
}

/// No transition: the page leaving and the page covered are hidden at once,
/// rather than drawn over each other until the transition's time is up (it
/// still takes time when only the system asks for less motion).
class _Cut extends StatelessWidget {
  const _Cut({
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  @override
  Widget build(final BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([animation, secondaryAnimation]),
    child: child,
    builder: (final context, final child) => Offstage(
      offstage:
          animation.status == AnimationStatus.reverse ||
          secondaryAnimation.status == AnimationStatus.forward ||
          secondaryAnimation.status == AnimationStatus.completed,
      child: child,
    ),
  );
}

class _PanelDeploy extends StatelessWidget {
  const _PanelDeploy({
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  /// The line draws out ...
  static const _line = Interval(0, 0.35, curve: Curves.easeOutCubic);

  /// ... opens up into the page ...
  static const _open = Interval(0.3, 0.75, curve: Curves.easeInOutCubic);

  /// ... and the content comes up.
  static const _content = Interval(0.55, 1, curve: Curves.easeOut);

  /// A page covered by another dims away before the line appears.
  static const _covered = Interval(0, 0.3, curve: Curves.easeIn);

  @override
  Widget build(final BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: Listenable.merge([animation, secondaryAnimation]),
      child: child,
      builder: (final context, final child) {
        final t = animation.value;
        final covered = _covered.transform(secondaryAnimation.value);
        Widget page = child!;
        if (t < 1) {
          final line = _line.transform(t);
          final open = _open.transform(t);
          final content = _content.transform(t);
          page = Stack(
            fit: StackFit.passthrough,
            children: [
              ClipRect(
                clipper: _MiddleBand(open),
                child: Opacity(opacity: content, child: page),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _DeployLines(accent, line, open, 1 - content),
                  ),
                ),
              ),
            ],
          );
        }
        if (covered > 0) {
          page = Opacity(opacity: 1 - covered, child: page);
        }
        return page;
      },
    );
  }
}

/// The band around the middle of the screen, [fraction] of its height high.
class _MiddleBand extends CustomClipper<Rect> {
  const _MiddleBand(this.fraction);

  final double fraction;

  @override
  Rect getClip(final Size size) => Rect.fromCenter(
    center: size.center(Offset.zero),
    width: size.width,
    height: size.height * fraction,
  );

  @override
  bool shouldReclip(final _MiddleBand old) => old.fraction != fraction;
}

/// The lit edges of a deploying panel: one line drawing out from the middle,
/// then two moving apart to the top and the bottom, fading as the content
/// comes up.
class _DeployLines extends CustomPainter {
  const _DeployLines(this.accent, this.line, this.open, this.strength);

  final Color accent;
  final double line;
  final double open;
  final double strength;

  @override
  void paint(final Canvas canvas, final Size size) {
    if (strength <= 0 || line <= 0) return;
    final mid = size.height / 2;
    final half = size.width * line / 2;
    final cx = size.width / 2;
    final glow = Paint()
      ..color = accent.withValues(alpha: 0.7 * strength)
      ..strokeWidth = 4
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    final core = Paint()
      ..color = Color.lerp(
        accent,
        Colors.white,
        0.45,
      )!.withValues(alpha: strength)
      ..strokeWidth = 1.5;
    final gap = size.height * open / 2;
    for (final y in {mid - gap, mid + gap}) {
      final a = Offset(cx - half, y);
      final b = Offset(cx + half, y);
      canvas
        ..drawLine(a, b, glow)
        ..drawLine(a, b, core);
    }
    // While the panel opens, its inside is lit faintly.
    if (open > 0) {
      final band = Rect.fromLTRB(0, mid - gap, size.width, mid + gap);
      canvas.drawRect(
        band,
        Paint()..color = accent.withValues(alpha: 0.06 * strength),
      );
    }
  }

  @override
  bool shouldRepaint(final _DeployLines old) =>
      old.line != line ||
      old.open != open ||
      old.strength != strength ||
      old.accent != accent;
}

/// The app bar of the cockpit: [child] with a band of the HUD colour fading
/// down behind it and a lit rule below, along which a pulse of light runs now
/// and then.
class HudAppBar extends StatefulWidget implements PreferredSizeWidget {
  const HudAppBar({super.key, required this.child});

  final PreferredSizeWidget child;

  @override
  Size get preferredSize => child.preferredSize;

  @override
  State<HudAppBar> createState() => _HudAppBarState();
}

class _HudAppBarState extends State<HudAppBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );

  @override
  void initState() {
    super.initState();
    HudFx.changes.addListener(_update);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  void _update() {
    if (!mounted) return;
    if (HudFx.animateAmbient(context)) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      // Repaints the rule without the pulse, rather than freezing it.
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    HudFx.changes.removeListener(_update);
    _pulse.dispose();
    super.dispose();
  }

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
          child: widget.child,
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 12,
          child: IgnorePointer(
            // The pulse runs in from beyond the edges: clipped, so that it
            // does not light up what lies beside the bar, e.g. the
            // navigation panel of wide windows.
            child: ClipRect(
              child: RepaintBoundary(
                child: CustomPaint(painter: _LitRule(accent, _pulse)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The lit rule below the app bar, with a pulse of light running along it.
class _LitRule extends CustomPainter {
  _LitRule(this.accent, this.pulse) : super(repaint: pulse);

  final Color accent;
  final Animation<double> pulse;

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
    // The pulse runs along the rule in the first 1.6 s of the period.
    final p = pulse.value * 7 / 1.6;
    if (pulse.isAnimating && p <= 1) {
      final x = -120 + (size.width + 240) * Curves.easeInOutSine.transform(p);
      final spot = Rect.fromCenter(
        center: Offset(x, y),
        width: 240,
        height: size.height * 2,
      );
      canvas.drawRect(
        Rect.fromLTRB(spot.left, y - 1.5, spot.right, y + 1.5),
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0),
              Color.lerp(accent, Colors.white, 0.6)!,
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(spot)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
    }
  }

  @override
  bool shouldRepaint(final _LitRule old) => old.accent != accent;
}

/// A short upright rule between groups of controls, e.g. in the app bar: a
/// faint lit line, fading out at its ends, down which a glint of light runs
/// now and then - like the [_LitRule] below the bar, and only while
/// [HudFx.animateAmbient]. It runs down all of them at once.
class HudVerticalRule extends StatefulWidget {
  const HudVerticalRule({super.key, this.height = 24, this.gap = 8});

  final double height;

  /// The room on either side.
  final double gap;

  @override
  State<HudVerticalRule> createState() => _HudVerticalRuleState();
}

class _HudVerticalRuleState extends State<HudVerticalRule>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glint = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );

  @visibleForTesting
  double get debugGlint => _glint.value;

  @override
  void initState() {
    super.initState();
    HudFx.changes.addListener(_update);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  void _update() {
    if (!mounted) return;
    if (HudFx.animateAmbient(context)) {
      if (_glint.isAnimating) return;
      // By the clock of the frames, not from when this rule was first shown.
      final period = _glint.duration!.inMicroseconds;
      final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
      _glint
        ..value = now.inMicroseconds % period / period
        ..repeat();
    } else {
      _glint
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    HudFx.changes.removeListener(_update);
    _glint.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: widget.gap),
    child: IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(3, widget.height),
          painter: _UprightRule(Theme.of(context).colorScheme.primary, _glint),
        ),
      ),
    ),
  );
}

class _UprightRule extends CustomPainter {
  _UprightRule(this.accent, this.glint) : super(repaint: glint);

  final Color accent;
  final Animation<double> glint;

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
    // The glint runs down in the first 1.2 s of the period.
    final p = glint.value * 9 / 1.2;
    if (glint.isAnimating && p <= 1) {
      final y =
          -size.height / 2 +
          size.height * 2 * Curves.easeInOutSine.transform(p);
      final spot = Rect.fromCenter(
        center: Offset(x, y),
        width: size.width,
        height: size.height * 0.6,
      );
      canvas
        ..save()
        // It comes in from above and leaves below: only on the rule.
        ..clipRect(rect)
        ..drawRect(
          spot,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: 0),
                Color.lerp(accent, Colors.white, 0.5)!.withValues(alpha: 0.65),
                Colors.white.withValues(alpha: 0),
              ],
            ).createShader(spot)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(final _UprightRule old) => old.accent != accent;
}
