import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:edna/widgets/focus_visible.dart';
import 'package:material_ui/material_ui.dart';

/// The panel the navigation sits in: dark glass, lit faintly from above, with
/// a glowing edge towards the page - the left panel of the cockpit.
class HudNavigationPanel extends StatelessWidget {
  const HudNavigationPanel({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    return Drawer(
      backgroundColor: EdnaTheme.bgBlack.withValues(alpha: 0.88),
      shape: const RoundedRectangleBorder(),
      elevation: 0,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    accent.withValues(alpha: 0.07),
                    accent.withValues(alpha: 0.015),
                    accent.withValues(alpha: 0.04),
                  ],
                  stops: const [0, 0.6, 1],
                ),
              ),
            ),
          ),
          ListView(padding: EdgeInsets.zero, children: children),
          // The lit edge towards the page.
          Positioned(
            top: 0,
            bottom: 0,
            right: 0,
            width: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    accent,
                    accent.withValues(alpha: 0.35),
                    accent.withValues(alpha: 0.7),
                  ],
                ),
                boxShadow: HudFx.bloom(accent, strength: 0.6),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// An entry of the navigation as the panels of the cockpit draw them: in the
/// HUD colour, the chosen one filled with it, its lettering dark; the one
/// pointed at lit with a translucent fill.
class HudNavTile extends StatefulWidget {
  const HudNavTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
    this.alert = false,
    this.index = 0,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;

  /// Drawn in the colour of danger, e.g. the emergency services.
  final bool alert;

  /// Where the entry is in its list: the entries come up one after another.
  final int index;

  @override
  State<HudNavTile> createState() => _HudNavTileState();
}

class _HudNavTileState extends State<HudNavTile> {
  bool _hover = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    FocusVisible.watch();
    FocusVisible.shown.addListener(_focusShown);
  }

  @override
  void dispose() {
    FocusVisible.shown.removeListener(_focusShown);
    super.dispose();
  }

  void _focusShown() {
    if (_focused) setState(() {});
  }

  @override
  Widget build(final BuildContext context) {
    final accent = widget.alert ? EdnaTheme.danger : EdnaTheme.orange;
    final enabled = widget.onTap != null;
    final selected = widget.selected;
    final lit =
        enabled &&
        (_hover || (_focused && FocusVisible.shown.value)) &&
        !selected;
    final fg = selected
        ? Colors.black
        : enabled
        ? accent
        : Theme.of(context).disabledColor;
    final sub = selected
        ? Colors.black.withValues(alpha: 0.7)
        : enabled
        ? EdnaTheme.label
        : fg;
    const duration = Duration(milliseconds: 160);
    return HudStaggerIn(
      index: widget.index,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        child: Semantics(
          selected: selected,
          enabled: enabled,
          button: true,
          child: InkWell(
            onTap: widget.onTap,
            onHover: (final h) => setState(() => _hover = h),
            onFocusChange: (final f) => setState(() => _focused = f),
            hoverColor: Colors.transparent,
            highlightColor: accent.withValues(alpha: 0.2),
            focusColor: Colors.transparent,
            customBorder: const HudBorder(),
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOut,
              padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
              decoration: ShapeDecoration(
                shape: const HudBorder(),
                color: selected
                    ? accent
                    : accent.withValues(alpha: lit ? 0.22 : 0.06),
                shadows: selected
                    ? HudFx.bloom(accent, strength: 0.6)
                    : const [],
              ),
              child: Row(
                children: [
                  Icon(widget.icon, size: 22, color: fg),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedDefaultTextStyle(
                          duration: duration,
                          style: TextStyle(
                            fontFamily: EdnaTheme.fontFamily,
                            fontSize: EdnaTheme.fontLarge,
                            letterSpacing: 1,
                            color: fg,
                          ),
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (widget.subtitle case final subtitle?)
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: EdnaTheme.fontFamily,
                              fontSize: EdnaTheme.fontSmall,
                              letterSpacing: 0.3,
                              color: sub,
                            ),
                          ),
                      ],
                    ),
                  ),
                  // The chevron of the chosen entry, pointing at the page.
                  AnimatedOpacity(
                    duration: duration,
                    opacity: selected ? 1 : 0,
                    child: const Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: Colors.black,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Whether the [HudStaggerIn]s below play: they do in a drawer, which comes
/// and goes, but not in a navigation which is always there - it would play
/// again on every change of page.
class HudStaggerScope extends InheritedWidget {
  const HudStaggerScope({
    super.key,
    required this.enabled,
    required super.child,
  });

  final bool enabled;

  static bool enabledFor(final BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HudStaggerScope>()?.enabled ??
      true;

  @override
  bool updateShouldNotify(final HudStaggerScope old) => old.enabled != enabled;
}

/// Lets [child] come up after those before it: it slides in from the left
/// and flickers on, [index] steps late. Not below a [HudStaggerScope] which
/// is not enabled.
class HudStaggerIn extends StatefulWidget {
  const HudStaggerIn({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<HudStaggerIn> createState() => _HudStaggerInState();
}

class _HudStaggerInState extends State<HudStaggerIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 320 + 45 * widget.index),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (HudFx.animate(context) && HudStaggerScope.enabledFor(context)) {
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

  // The child keeps its state when the animation ends, see `HoloReveal`.
  final GlobalKey _childKey = GlobalKey();

  @override
  Widget build(final BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: KeyedSubtree(key: _childKey, child: widget.child),
    builder: (final context, final child) {
      final total = _controller.duration!.inMilliseconds;
      final delay = 45 * widget.index / total;
      final t = ((_controller.value - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (t >= 1) return child!;
      return Opacity(
        opacity: HudFx.flicker(t).clamp(0, 1),
        child: Transform.translate(
          offset: Offset(-16 * (1 - Curves.easeOutCubic.transform(t)), 0),
          child: child,
        ),
      );
    },
  );
}

/// A destination of the [HudTabBar].
class HudTab {
  const HudTab({required this.key, required this.icon, required this.label});

  final Key key;
  final IconData icon;
  final String label;
}

/// The tabs along the bottom of a page, as the panels of the cockpit have
/// them along their top: the chosen one filled with the HUD colour, the fill
/// sliding over when another is chosen.
class HudTabBar extends StatelessWidget {
  const HudTabBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
  });

  final List<HudTab> tabs;
  final int selected;
  final ValueChanged<int> onSelected;

  static const double height = 60;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    final animate = HudFx.animate(context);
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(Colors.black, accent, 0.10)!.withValues(alpha: 0.75),
              Colors.black.withValues(alpha: 0.85),
            ],
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: height,
            child: Stack(
              children: [
                // The lit rule on top, answering the one below the app bar.
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          accent.withValues(alpha: 0.15),
                          accent.withValues(alpha: 0.9),
                          accent.withValues(alpha: 0.15),
                        ],
                      ),
                      boxShadow: HudFx.bloom(accent, strength: 0.5),
                    ),
                  ),
                ),
                LayoutBuilder(
                  builder: (final context, final constraints) {
                    final width = constraints.maxWidth / tabs.length;
                    return Stack(
                      children: [
                        // Animate selection in tab units so the highlight
                        // stays aligned as the side panel slides in or out.
                        TweenAnimationBuilder<double>(
                          tween: Tween(end: selected.toDouble()),
                          duration: animate
                              ? const Duration(milliseconds: 280)
                              : Duration.zero,
                          curve: Curves.easeOutCubic,
                          builder: (context, index, child) => Positioned(
                            left: width * index,
                            width: width,
                            top: 0,
                            bottom: 0,
                            child: child!,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(4, 7, 4, 5),
                            child: DecoratedBox(
                              decoration: ShapeDecoration(
                                shape: const HudBorder(),
                                color: accent,
                                shadows: HudFx.bloom(accent, strength: 0.6),
                              ),
                            ),
                          ),
                        ),
                        // The thin rules between the tabs, as in the game.
                        for (var i = 1; i < tabs.length; i++)
                          Positioned(
                            left: width * i,
                            top: 14,
                            bottom: 12,
                            width: 1,
                            child: ColoredBox(
                              color: accent.withValues(alpha: 0.35),
                            ),
                          ),
                        Row(
                          children: [
                            for (var i = 0; i < tabs.length; i++)
                              Expanded(
                                child: _HudTabButton(
                                  key: tabs[i].key,
                                  tab: tabs[i],
                                  selected: i == selected,
                                  onTap: () => onSelected(i),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HudTabButton extends StatefulWidget {
  const _HudTabButton({
    super.key,
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final HudTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_HudTabButton> createState() => _HudTabButtonState();
}

class _HudTabButtonState extends State<_HudTabButton> {
  bool _hover = false;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    final selected = widget.selected;
    final color = selected
        ? Colors.black
        : _hover
        ? Color.lerp(accent, Colors.white, 0.3)!
        : accent;
    const duration = Duration(milliseconds: 180);
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: widget.onTap,
        onHover: (final h) => setState(() => _hover = h),
        hoverColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
          child: TweenAnimationBuilder<Color?>(
            duration: duration,
            tween: ColorTween(end: color),
            builder: (final context, final color, _) => Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(widget.tab.icon, size: 21, color: color),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.tab.label.toUpperCase(),
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: EdnaTheme.fontFamily,
                      fontSize: EdnaTheme.fontSmall,
                      letterSpacing: 0.8,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
