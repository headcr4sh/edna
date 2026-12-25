import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/hostile/hostile_alert.dart' show HostileAlert;
import 'package:edna/feed/feed_toasts.dart';
import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/theme/hud_fx.dart';
import 'package:edna/widgets/hud_navigation.dart' show HudStaggerScope;
import 'package:edna/window/fullscreen.dart' show FullscreenKey;
import 'package:edna/window/fullscreen_button.dart';
import 'package:material_ui/material_ui.dart';

/// The width from which the navigation is shown next to the page instead of
/// behind a menu button: tablets in landscape and desktop windows. Phones and
/// narrow windows keep the drawer.
const double permanentNavigationWidth = 900;

/// A page with its navigation: a drawer on narrow screens, a permanent side
/// panel on wide ones; neither without [navigation].
///
/// The [navigation] widget is used for both, so closing the drawer from inside
/// of it must tolerate there being none, see `Scaffold.maybeOf`.
class AdaptiveShell extends StatefulWidget {
  const AdaptiveShell({
    super.key,
    required this.title,
    this.actions = const [],
    required this.body,
    this.navigation,
    this.navigationWidth = 320,
    this.bottomNavigationBar,
    this.pageKey,
  });

  /// Identifies the page shown: when it changes, the new page comes up like
  /// a hologram, see [HoloReveal].
  final Object? pageKey;

  final Widget title;
  final List<Widget> actions;
  final Widget body;
  final Widget? navigation;
  final double navigationWidth;

  /// The navigation inside of a section, below the page.
  final Widget? bottomNavigationBar;

  @override
  State<AdaptiveShell> createState() => _AdaptiveShellState();
}

class _AdaptiveShellState extends State<AdaptiveShell> {
  bool _maximized = EdnaAppSettings().contentMaximized;

  void _toggleNavigation() {
    setState(() => _maximized = !_maximized);
    EdnaAppSettings().contentMaximized = _maximized;
  }

  @override
  Widget build(final BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // Linux lays out the first frame in a hidden view of 1×1 px, before the
    // window has its size: nothing fits there, so nothing is drawn.
    if (size.width < kMinInteractiveDimension ||
        size.height < kMinInteractiveDimension) {
      return const SizedBox.shrink();
    }
    final navigation = widget.navigation;
    final bottom = widget.bottomNavigationBar;
    final canMaximize = navigation != null || bottom != null;
    final wide = size.width >= permanentNavigationWidth;
    final appBar = HudAppBar(
      child: AppBar(
        titleSpacing: 8,
        title: widget.title,
        actions: [
          ...widget.actions,
          if (widget.actions.isNotEmpty &&
              (canMaximize || FullscreenKey.toggleSupported))
            const HudVerticalRule(),
          if (canMaximize)
            IconButton(
              key: const ValueKey('maximize-content-button'),
              icon: Icon(
                _maximized ? Icons.close_fullscreen : Icons.open_in_full,
              ),
              tooltip: _maximized
                  ? tr('Restore navigation')
                  : tr('Maximize content'),
              onPressed: _toggleNavigation,
            ),
          const FullscreenButton(),
        ],
      ),
    );
    final side = wide && navigation != null
        ? SizedBox(
            width: widget.navigationWidth,
            // A permanent panel sits flush against the page.
            child: Theme(
              data: Theme.of(context).copyWith(
                drawerTheme: const DrawerThemeData(
                  shape: RoundedRectangleBorder(),
                  elevation: 0,
                ),
                navigationDrawerTheme: const NavigationDrawerThemeData(
                  elevation: 0,
                ),
              ),
              child: HudStaggerScope(enabled: false, child: navigation),
            ),
          )
        : null;

    // Reveal both bars on the same timeline. The panels keep their natural
    // thickness while the page takes up the space they vacate.
    final shell = TweenAnimationBuilder<double>(
      tween: Tween(end: _maximized ? 0.0 : 1.0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 280),
      curve: Curves.easeInOutCubic,
      child: HostileAlert(
        child: HoloReveal(key: ValueKey(widget.pageKey), child: widget.body),
      ),
      builder: (context, visible, body) => Row(
        children: [
          if (side != null && visible > 0)
            ClipRect(
              child: Align(
                alignment: Alignment.centerRight,
                widthFactor: visible,
                child: side,
              ),
            ),
          // Keep the page and its state mounted throughout the transition.
          Expanded(
            key: const ValueKey('page'),
            child: Scaffold(
              appBar: appBar,
              body: body,
              drawer: wide || _maximized ? null : navigation,
              bottomNavigationBar: bottom != null && visible > 0
                  ? ClipRect(
                      child: Align(
                        alignment: Alignment.topCenter,
                        heightFactor: visible,
                        child: bottom,
                      ),
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
    return FeedToasts(child: shell);
  }
}
