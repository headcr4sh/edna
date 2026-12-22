import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/theme/icarus_icons.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/status.dart' show PlayerLocation;
import 'package:edna/widgets/hud_navigation.dart';
import 'package:material_ui/material_ui.dart';

/// The top level of the navigation: what the side navigation lists. Every
/// section has pages of its own, which the bottom navigation bar lists.
///
/// Camera and ship controls are only offered on clients, see
/// [isClientControl]. Pages that are temporarily
/// unavailable (the game is not running, the server is out of reach) say so.
enum NavSection {
  cmdr,
  vehicle,
  carrier,
  activities,
  colonies,
  nav,
  comms,
  camera,
  news,
  codex,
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
    NavItem('fleet', IcarusIcons.ship, 'Fleet'),
    NavItem('wing', Icons.groups, 'Wing'),
    NavItem('powerplay', IcarusIcons.power, 'Powerplay'),
  ],
  NavSection.vehicle: [
    NavItem('ship_controls', Icons.tune, 'Controls'),
    NavItem('ship_status', Icons.dashboard_outlined, 'Status'),
    NavItem('cargo', IcarusIcons.cargo, 'Cargo'),
    NavItem('materials', IcarusIcons.materials, 'Materials'),
    NavItem('locker', IcarusIcons.inventory, 'Locker'),
  ],
  NavSection.activities: [
    NavItem('survey', IcarusIcons.scan, 'Exploration'),
    NavItem('mining', Icons.diamond_outlined, 'Mining'),
    NavItem('bounty_hunting', Icons.gps_fixed, 'Hunting'),
  ],
  NavSection.colonies: [
    NavItem('colonisation', IcarusIcons.settlement, 'Colonies'),
  ],
  NavSection.carrier: [
    NavItem('carrier', IcarusIcons.fleetCarrier, 'Overview'),
    NavItem('carrier_cargo', IcarusIcons.cargo, 'Cargo'),
    NavItem('carrier_market', Icons.storefront_outlined, 'Market'),
    NavItem('carrier_bartender', Icons.local_bar_outlined, 'Bartender'),
    NavItem('carrier_finance', IcarusIcons.credits, 'Finance'),
    NavItem('carrier_history', Icons.history, 'History'),
  ],
  NavSection.nav: [
    NavItem('galaxy_map', Icons.blur_circular, 'Galaxy'),
    NavItem('system_map', IcarusIcons.systemOrbits, 'System'),
    NavItem('route', IcarusIcons.route, 'Route'),
    NavItem('bookmarks', Icons.bookmarks_outlined, 'Bookmarks'),
    NavItem('station', IcarusIcons.coriolisStarport, 'Station'),
  ],
  NavSection.comms: [
    NavItem('comms', Icons.forum_outlined, 'Messages'),
    NavItem('feed', Icons.notifications_none, 'Feed'),
  ],
  NavSection.camera: [
    NavItem('gallery', Icons.photo_library_outlined, 'Gallery'),
    NavItem('camera_suite', Icons.photo_camera, 'Suite'),
  ],
  NavSection.news: [
    NavItem('galnet_news', Icons.newspaper, 'Galnet'),
    NavItem('frontier_news', Icons.campaign_outlined, 'Frontier'),
  ],
  NavSection.codex: [NavItem('codex', Icons.menu_book_outlined, 'Codex')],
  NavSection.emergency: [NavItem('emergency', Icons.sos, 'Emergency')],
};

/// The section [page] belongs to; `null` for pages outside of the navigation
/// (preferences, ...). The pages of an SRV and of being on foot belong to the
/// vehicle section.
NavSection? navSectionOf(final String page) {
  if (page == 'srv' || page == 'on_foot') return NavSection.vehicle;
  final id = navPageId(page);
  for (final entry in navItems.entries) {
    if (entry.value.any((final i) => i.page == id)) return entry.key;
  }
  return null;
}

/// The id the navigation uses for [page]: SRV and on foot are shown on the
/// page of the ship controls.
String navPageId(final String page) => switch (page) {
  'srv' || 'on_foot' => 'ship_controls',
  'carrier_services' => 'carrier',
  'carrier_jumps' => 'carrier_history',
  // The earnings of the session are part of the pilot dossier.
  'earnings' => 'pilot_information',
  _ => page,
};

/// Whether [item] controls the game, which only clients do: the camera suite
/// and, in a ship, the ship controls. The pages of an SRV and of being on foot
/// only show the state.
bool isClientControl(final NavItem item, final PlayerLocation location) =>
    item.page == 'camera_suite' ||
    (item.page == 'ship_controls' &&
        vehiclePageFor(location) == 'ship_controls');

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
      NavSection.carrier => tr('Carrier'),
      NavSection.activities => tr('Activities'),
      NavSection.colonies => tr('Colonies'),
      NavSection.nav => tr('Nav'),
      NavSection.comms => tr('Comms'),
      NavSection.camera => tr('Camera Suite'),
      NavSection.news => tr('News'),
      NavSection.codex => tr('Codex'),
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
      NavSection.carrier => tr('Cargo, Market & History'),
      NavSection.activities => tr('Exploration, Mining & Hunting'),
      NavSection.colonies => tr('Construction Sites & Supplies'),
      NavSection.nav => tr('Galaxy, System, Route & Bookmarks'),
      NavSection.comms => tr('Messages & Feed'),
      NavSection.camera => tr('Photo & Free Camera'),
      NavSection.news => tr('Galnet & Frontier News'),
      NavSection.codex => tr('Ships, Engineers & the Wiki'),
      NavSection.emergency => tr('Fuel Rats & Hull Seals'),
    };

IconData sectionIcon(final NavSection s, final PlayerLocation location) =>
    switch (s) {
      NavSection.cmdr => Icons.person_outline,
      NavSection.vehicle => vehicleSectionIcon(location),
      NavSection.carrier => IcarusIcons.fleetCarrier,
      NavSection.activities => Icons.work_outline,
      NavSection.colonies => IcarusIcons.settlement,
      NavSection.nav => Icons.explore_outlined,
      NavSection.comms => Icons.forum_outlined,
      NavSection.camera => Icons.photo_camera,
      NavSection.news => Icons.newspaper,
      NavSection.codex => Icons.menu_book_outlined,
      NavSection.emergency => Icons.sos,
    };

/// The side navigation: the sections, always all of them, the one of
/// [currentPage] marked. Notices go in the [header], see [EdnaDrawerHeader].
class EdnaSectionNavigation extends StatelessWidget {
  const EdnaSectionNavigation({
    super.key,
    required this.currentPage,
    required this.location,
    required this.onSection,
    required this.header,
    this.showClientControls = true,
    this.hasCarrier = false,
  });

  final String currentPage;
  final PlayerLocation location;

  /// Called with the section the player chose.
  final void Function(NavSection section) onSection;
  final Widget header;

  /// Whether this instance offers the controls of the game, see
  /// [isClientControl].
  final bool showClientControls;
  final bool hasCarrier;

  @override
  Widget build(final BuildContext context) {
    final current = navSectionOf(currentPage);
    return HudNavigationPanel(
      children: [
        header,
        for (final (i, section) in NavSection.values.indexed)
          HudNavTile(
            key: ValueKey('nav-section-${section.name}'),
            index: i,
            selected:
                section == current &&
                (hasCarrier || section != NavSection.carrier),
            // Help in distress stands out, in the colour of danger.
            alert: section == NavSection.emergency,
            icon: sectionIcon(section, location),
            title: sectionTitle(section, location).toUpperCase(),
            subtitle: showClientControls
                ? sectionSubtitle(section, location)
                : switch (section) {
                    NavSection.camera => tr('Gallery'),
                    NavSection.vehicle
                        when vehiclePageFor(location) == 'ship_controls' =>
                      tr('Status, Cargo & Materials'),
                    _ => sectionSubtitle(section, location),
                  },
            onTap: !hasCarrier && section == NavSection.carrier
                ? null
                : () {
                    onSection(section);
                    Scaffold.maybeOf(context)?.closeDrawer();
                  },
          ),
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
  final bool showClientControls = true,
}) {
  final section = navSectionOf(currentPage);
  if (section == null) return null;
  final items = [
    for (final item in navItems[section]!)
      if (showClientControls || !isClientControl(item, location)) item,
  ];
  // A bar needs two destinations; a section of one page has nothing to choose.
  if (items.length < 2) return null;
  final page = navPageId(currentPage);
  final selected = items.indexWhere((final i) => i.page == page);
  return HudTabBar(
    key: const ValueKey('sub-navigation'),
    selected: selected < 0 ? 0 : selected,
    onSelected: (final i) => onPage(items[i].page),
    tabs: [
      for (final item in items)
        HudTab(
          key: ValueKey('nav-${item.page}'),
          icon: item.page == 'ship_controls'
              ? switch (location) {
                  PlayerLocation.onFoot => Icons.directions_walk,
                  PlayerLocation.srv => Icons.directions_car,
                  _ => item.icon,
                }
              : item.icon,
          label: item.page == 'ship_controls'
              ? vehicleControlsLabel(location)
              : tr(item.label),
        ),
    ],
  );
}

/// Remembers the page the player last had in each section: choosing a section
/// goes back to it.
class SectionMemory {
  final Map<NavSection, String> _last = {};

  /// Resume a navigation page, never a temporary notice or a removed page.
  String restore() {
    final id = navPageId(EdnaAppSettings().lastPage ?? 'ship_controls');
    final section = navSectionOf(id);
    if (section == null) return 'ship_controls';
    _last[section] = id;
    return id;
  }

  void remember(final String page) {
    final section = navSectionOf(page);
    if (section == null) return;
    final id = navPageId(page);
    _last[section] = id;
    EdnaAppSettings().lastPage = id;
  }

  /// The page to open for [section]: the last one there, else its first.
  String pageFor(final NavSection section) =>
      _last[section] ?? navItems[section]!.first.page;
}
