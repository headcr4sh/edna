import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/status.dart' show PlayerLocation;
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

/// The top level of the navigation: what the side navigation lists. Every
/// section has pages of its own, which the bottom navigation bar lists.
///
/// Nothing is ever left out: a page which cannot be shown now (the game is
/// not running, the server is out of reach) says so itself.
enum NavSection {
  cmdr,
  vehicle,
  activities,
  nav,
  comms,
  camera,
  news,
  emergency,
}

/// One page of a [NavSection], an entry of the bottom navigation bar.
class NavItem {
  const NavItem(this.page, this.icon, this.label);

  /// The id of the page, see `EdnaApp._pages`.
  final String page;
  final IconData icon;

  /// The short English label, translated with [tr].
  final String label;
}

/// The pages of the section, in the order of the bottom navigation bar.
///
/// The first page of [NavSection.vehicle] is the control page of where the
/// player is - ship, SRV or on foot: only one of them exists at a time, see
/// [vehiclePageFor].
const Map<NavSection, List<NavItem>> navItems = {
  NavSection.cmdr: [
    NavItem('pilot_information', Icons.person_outline, 'Pilot'),
    NavItem('missions', Icons.assignment_outlined, 'Missions'),
    NavItem('crime', Icons.gavel, 'Legal'),
    NavItem('fleet', Icons.directions_boat_outlined, 'Fleet'),
    NavItem('wing', Icons.groups, 'Wing'),
    NavItem('powerplay', Icons.bolt, 'Powerplay'),
  ],
  NavSection.vehicle: [
    NavItem('ship_controls', Icons.tune, 'Controls'),
    NavItem('ship_status', Icons.dashboard_outlined, 'Status'),
    NavItem('cargo', Icons.inventory_2_outlined, 'Cargo'),
    NavItem('materials', Icons.science_outlined, 'Materials'),
    NavItem('locker', Icons.luggage_outlined, 'Locker'),
  ],
  NavSection.activities: [
    NavItem('survey', Icons.travel_explore, 'Explore'),
    NavItem('mining', Icons.diamond_outlined, 'Mining'),
    NavItem('bounty_hunting', Icons.gps_fixed, 'Hunting'),
    NavItem('carrier', Icons.directions_boat_outlined, 'Carrier'),
    NavItem('earnings', Icons.payments_outlined, 'Earnings'),
    NavItem('colonisation', Icons.construction, 'Colonies'),
  ],
  NavSection.nav: [
    NavItem('galaxy_map', Icons.blur_circular, 'Galaxy'),
    NavItem('system_map', Icons.public, 'System'),
    NavItem('route', Icons.route, 'Route'),
    NavItem('bookmarks', Icons.bookmarks_outlined, 'Bookmarks'),
    NavItem('station', Icons.storefront_outlined, 'Station'),
  ],
  NavSection.comms: [
    NavItem('comms', Icons.forum_outlined, 'Messages'),
    NavItem('feed', Icons.notifications_none, 'Feed'),
  ],
  NavSection.camera: [
    NavItem('camera_suite', Icons.photo_camera, 'Suite'),
    NavItem('gallery', Icons.photo_library_outlined, 'Gallery'),
  ],
  NavSection.news: [
    NavItem('galnet_news', Icons.newspaper, 'Galnet'),
    NavItem('local_news', Icons.location_city, 'Local'),
  ],
  NavSection.emergency: [NavItem('emergency', Icons.sos, 'Emergency')],
};

/// The section [page] belongs to; `null` for pages outside of the navigation
/// (preferences, ...). The pages of an SRV and of being on foot belong to the
/// vehicle section.
NavSection? navSectionOf(final String page) {
  if (page == 'srv' || page == 'on_foot') return NavSection.vehicle;
  for (final entry in navItems.entries) {
    if (entry.value.any((final i) => i.page == page)) return entry.key;
  }
  return null;
}

/// The id the navigation uses for [page]: SRV and on foot are shown on the
/// page of the ship controls.
String navPageId(final String page) =>
    page == 'srv' || page == 'on_foot' ? 'ship_controls' : page;

/// The control page of where the player is.
String vehiclePageFor(final PlayerLocation location) => switch (location) {
  PlayerLocation.onFoot => 'on_foot',
  PlayerLocation.srv => 'srv',
  PlayerLocation.ship || PlayerLocation.unknown => 'ship_controls',
};

/// The title of the vehicle section: where the player is.
String vehicleSectionTitle(final PlayerLocation location) => switch (location) {
  PlayerLocation.onFoot => tr('On Foot'),
  PlayerLocation.srv => tr('SRV'),
  PlayerLocation.ship || PlayerLocation.unknown => tr('Ship'),
};

IconData vehicleSectionIcon(final PlayerLocation location) =>
    switch (location) {
      PlayerLocation.onFoot => Icons.directions_walk,
      PlayerLocation.srv => Icons.directions_car,
      PlayerLocation.ship || PlayerLocation.unknown => Icons.rocket_launch,
    };

/// The label of the controls entry of the bottom navigation bar.
String vehicleControlsLabel(final PlayerLocation location) =>
    switch (location) {
      PlayerLocation.onFoot => tr('Suit'),
      PlayerLocation.srv => tr('SRV'),
      PlayerLocation.ship || PlayerLocation.unknown => tr('Controls'),
    };

String sectionTitle(final NavSection s, final PlayerLocation location) =>
    switch (s) {
      NavSection.cmdr => tr('CMDR'),
      NavSection.vehicle => vehicleSectionTitle(location),
      NavSection.activities => tr('Activities'),
      NavSection.nav => tr('Nav'),
      NavSection.comms => tr('Comms'),
      NavSection.camera => tr('Camera Suite'),
      NavSection.news => tr('News'),
      NavSection.emergency => tr('Emergency'),
    };

String sectionSubtitle(final NavSection s, final PlayerLocation location) =>
    switch (s) {
      NavSection.cmdr => tr('Pilot, Missions, Legal, Fleet'),
      NavSection.vehicle => switch (location) {
        PlayerLocation.onFoot => tr('Suit & Surroundings'),
        PlayerLocation.srv => tr('Surface Vehicle'),
        _ => tr('Systems & Flight Controls'),
      },
      NavSection.activities => tr('Mining, Hunting & Carrier'),
      NavSection.nav => tr('Galaxy, System, Route & Bookmarks'),
      NavSection.comms => tr('Messages & Feed'),
      NavSection.camera => tr('Photo & Free Camera'),
      NavSection.news => tr('Galnet & Local News'),
      NavSection.emergency => tr('Fuel Rats & Hull Seals'),
    };

IconData sectionIcon(final NavSection s, final PlayerLocation location) =>
    switch (s) {
      NavSection.cmdr => Icons.person_outline,
      NavSection.vehicle => vehicleSectionIcon(location),
      NavSection.activities => Icons.work_outline,
      NavSection.nav => Icons.explore_outlined,
      NavSection.comms => Icons.forum_outlined,
      NavSection.camera => Icons.photo_camera,
      NavSection.news => Icons.newspaper,
      NavSection.emergency => Icons.sos,
    };

/// The side navigation: the sections, always all of them, the one of
/// [currentPage] marked. [trailing] adds entries after them; notices go in
/// the [header], see [EdnaDrawerHeader].
class EdnaSectionNavigation extends StatelessWidget {
  const EdnaSectionNavigation({
    super.key,
    required this.currentPage,
    required this.location,
    required this.onSection,
    required this.header,
    this.trailing = const [],
  });

  final String currentPage;
  final PlayerLocation location;

  /// Called with the section the player chose.
  final void Function(NavSection section) onSection;
  final Widget header;
  final List<Widget> trailing;

  @override
  Widget build(final BuildContext context) {
    final current = navSectionOf(currentPage);
    return NavigationDrawer(
      tilePadding: EdgeInsets.zero,
      children: [
        header,
        for (final section in NavSection.values)
          ListTile(
            key: ValueKey('nav-section-${section.name}'),
            selected: section == current,
            // Help in distress stands out, in the colour of danger.
            leading: Icon(
              sectionIcon(section, location),
              color: section == NavSection.emergency && section != current
                  ? EdnaTheme.danger
                  : null,
            ),
            title: Text(sectionTitle(section, location).toUpperCase()),
            subtitle: Text(sectionSubtitle(section, location)),
            onTap: () {
              onSection(section);
              Scaffold.maybeOf(context)?.closeDrawer();
            },
          ),
        ...trailing,
      ],
    );
  }
}

/// The bottom navigation bar of the section of [currentPage]: its pages, the
/// current one marked. Nothing for a page outside of the sections, or in a
/// section of a single page.
Widget? subNavigationBar({
  required final String currentPage,
  required final PlayerLocation location,
  required final void Function(String page) onPage,
}) {
  final section = navSectionOf(currentPage);
  if (section == null) return null;
  final items = navItems[section]!;
  // A bar needs two destinations; a section of one page has nothing to choose.
  if (items.length < 2) return null;
  final page = navPageId(currentPage);
  final selected = items.indexWhere((final i) => i.page == page);
  final bar = NavigationBar(
    key: const ValueKey('sub-navigation'),
    selectedIndex: selected < 0 ? 0 : selected,
    onDestinationSelected: (final i) => onPage(items[i].page),
    destinations: [
      for (final item in items)
        NavigationDestination(
          key: ValueKey('nav-${item.page}'),
          icon: Icon(
            item.page == 'ship_controls'
                ? switch (location) {
                    PlayerLocation.onFoot => Icons.directions_walk,
                    PlayerLocation.srv => Icons.directions_car,
                    _ => item.icon,
                  }
                : item.icon,
          ),
          label: item.page == 'ship_controls'
              ? vehicleControlsLabel(location)
              : tr(item.label),
        ),
    ],
  );
  // The rule on top answers the one below the app bar.
  return DecoratedBox(
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(
          color: EdnaTheme.orange.withValues(alpha: 0.6),
          width: 1,
        ),
      ),
    ),
    child: bar,
  );
}

/// Remembers the page the player last had in each section: choosing a section
/// goes back to it.
class SectionMemory {
  final Map<NavSection, String> _last = {};

  void remember(final String page) {
    final section = navSectionOf(page);
    if (section != null) _last[section] = navPageId(page);
  }

  /// The page to open for [section]: the last one there, else its first.
  String pageFor(final NavSection section) =>
      _last[section] ?? navItems[section]!.first.page;
}
