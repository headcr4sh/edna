import 'package:edna/feed/feed_toasts.dart';
import 'package:material_ui/material_ui.dart';

/// The width from which the navigation is shown next to the page instead of
/// behind a menu button: tablets in landscape and desktop windows. Phones and
/// narrow windows keep the drawer.
const double permanentNavigationWidth = 900;

/// A page with its navigation: a [drawer] on narrow screens, a permanent side
/// panel on wide ones.
///
/// The [navigation] widget is used for both, so closing the drawer from inside
/// of it must tolerate there being none, see `Scaffold.maybeOf`.
class AdaptiveShell extends StatelessWidget {
  const AdaptiveShell({
    super.key,
    required this.appBar,
    required this.body,
    required this.navigation,
    this.navigationWidth = 320,
    this.bottomNavigationBar,
  });

  final PreferredSizeWidget appBar;
  final Widget body;
  final Widget navigation;
  final double navigationWidth;

  /// The navigation inside of a section, below the page.
  final Widget? bottomNavigationBar;

  @override
  Widget build(final BuildContext context) {
    // The news of the feed shows over every page, see `FeedToasts`.
    final size = MediaQuery.sizeOf(context);
    // Linux lays out the first frame in a hidden view of 1×1 px, before the
    // window has its size: nothing fits there, so nothing is drawn.
    if (size.width < kMinInteractiveDimension ||
        size.height < kMinInteractiveDimension) {
      return const SizedBox.shrink();
    }
    final body = FeedToasts(child: this.body);
    final wide = size.width >= permanentNavigationWidth;
    if (!wide) {
      return Scaffold(
        appBar: appBar,
        body: body,
        drawer: navigation,
        bottomNavigationBar: bottomNavigationBar,
      );
    }
    return Row(
      children: [
        SizedBox(
          width: navigationWidth,
          // A drawer slides over the page and has rounded edges for it; a
          // panel which is always there is flat and sits flush.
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
            child: navigation,
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: Scaffold(
            appBar: appBar,
            body: body,
            bottomNavigationBar: bottomNavigationBar,
          ),
        ),
      ],
    );
  }
}
