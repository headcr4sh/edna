import 'package:edna/l10n/tr.dart';
import 'package:edna/nav_structure.dart';
import 'package:edna/player_journal/status.dart' show PlayerLocation;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(
  final String page,
  final PlayerLocation location,
  void Function(String) onPage,
) => MaterialApp(
  home: Scaffold(
    body: const SizedBox(),
    bottomNavigationBar: subNavigationBar(
      currentPage: page,
      location: location,
      onPage: onPage,
    ),
  ),
);

void main() {
  tearDown(() => TrLocale.language = null);

  test('every page belongs to exactly one section', () {
    final seen = <String>{};
    for (final items in navItems.values) {
      for (final item in items) {
        expect(seen.add(item.page), isTrue, reason: item.page);
      }
    }
    expect(navSectionOf('srv'), NavSection.vehicle);
    expect(navSectionOf('on_foot'), NavSection.vehicle);
    expect(navSectionOf('route'), NavSection.nav);
    expect(navSectionOf('preferences'), isNull);
    expect(navPageId('srv'), 'ship_controls');
  });

  test('the vehicle section is named after where the player is', () {
    expect(vehicleSectionTitle(PlayerLocation.ship), 'Ship');
    expect(vehicleSectionTitle(PlayerLocation.srv), 'SRV');
    expect(vehicleSectionTitle(PlayerLocation.onFoot), 'On Foot');
    expect(vehiclePageFor(PlayerLocation.onFoot), 'on_foot');
    expect(vehiclePageFor(PlayerLocation.unknown), 'ship_controls');
  });

  test('a section remembers its last page', () {
    final memory = SectionMemory();
    expect(memory.pageFor(NavSection.nav), 'galaxy_map');
    memory.remember('route');
    memory.remember('srv');
    expect(memory.pageFor(NavSection.nav), 'route');
    expect(memory.pageFor(NavSection.vehicle), 'ship_controls');
  });

  testWidgets('the bottom bar lists the section and follows the location', (
    tester,
  ) async {
    String? tapped;
    await tester.pumpWidget(
      host('missions', PlayerLocation.ship, (p) => tapped = p),
    );
    expect(find.text('Pilot'), findsOneWidget);
    expect(find.text('Wing'), findsOneWidget);
    expect(find.text('Route'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('nav-crime')));
    expect(tapped, 'crime');

    await tester.pumpWidget(host('ship_controls', PlayerLocation.ship, (_) {}));
    expect(find.text('Controls'), findsOneWidget);
    await tester.pumpWidget(host('on_foot', PlayerLocation.onFoot, (_) {}));
    expect(find.text('Suit'), findsOneWidget);
    expect(find.text('Controls'), findsNothing);
    await tester.pumpWidget(host('srv', PlayerLocation.srv, (_) {}));
    expect(find.text('SRV'), findsOneWidget);
  });

  testWidgets('a section of one page has no bottom bar (and does not crash)', (
    tester,
  ) async {
    for (final page in ['galnet_news', 'camera_suite']) {
      await tester.pumpWidget(host(page, PlayerLocation.ship, (_) {}));
      expect(find.byKey(const ValueKey('sub-navigation')), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('the side navigation always lists every section', (tester) async {
    NavSection? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EdnaSectionNavigation(
            currentPage: 'route',
            location: PlayerLocation.onFoot,
            header: const SizedBox(),
            onSection: (s) => chosen = s,
          ),
        ),
      ),
    );
    for (final t in [
      'CMDR',
      'ON FOOT',
      'ACTIVITIES',
      'NAV',
      'COMMS',
      'CAMERA',
      'NEWS',
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    await tester.tap(find.byKey(const ValueKey('nav-section-comms')));
    expect(chosen, NavSection.comms);
    TrLocale.language = 'de';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EdnaSectionNavigation(
            currentPage: 'route',
            location: PlayerLocation.ship,
            header: const SizedBox(),
            onSection: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('SCHIFF'), findsOneWidget);
    expect(find.text('KAMERA'), findsOneWidget);
  });
}
