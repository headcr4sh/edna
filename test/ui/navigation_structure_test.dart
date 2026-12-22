import 'package:edna/l10n/tr.dart';
import 'package:edna/nav_structure.dart';
import 'package:edna/player_journal/status.dart' show PlayerLocation;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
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
    expect(navSectionOf('colonisation'), NavSection.colonies);
    expect(navSectionOf('preferences'), isNull);
    expect(navPageId('srv'), 'ship_controls');
    // Earnings moved into the pilot dossier.
    expect(navPageId('earnings'), 'pilot_information');
    expect(navSectionOf('earnings'), NavSection.cmdr);
    // So did the vouchers and fines.
    expect(navPageId('crime'), 'pilot_information');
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

  testWidgets('camera opens Gallery first and offers Suite only on clients', (
    tester,
  ) async {
    final memory = SectionMemory();
    expect(memory.pageFor(NavSection.camera), 'gallery');
    await tester.pumpWidget(
      host('gallery', PlayerLocation.ship, memory.remember),
    );
    final gallery = find.byKey(const ValueKey('nav-gallery'));
    final suite = find.byKey(const ValueKey('nav-camera_suite'));
    expect(tester.getCenter(gallery).dx, lessThan(tester.getCenter(suite).dx));
    await tester.tap(suite);
    expect(memory.pageFor(NavSection.camera), 'camera_suite');

    for (final page in ['gallery', 'camera_suite']) {
      expect(
        subNavigationBar(
          currentPage: page,
          showClientControls: false,
          location: PlayerLocation.ship,
          onPage: memory.remember,
        ),
        isNull,
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EdnaSectionNavigation(
            currentPage: 'gallery',
            showClientControls: false,
            location: PlayerLocation.ship,
            header: const SizedBox(),
            onSection: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('Gallery'), findsOneWidget);
    expect(find.text('Photo & Free Camera'), findsNothing);
  });

  testWidgets('Carrier keeps its menu position while disabled', (tester) async {
    NavSection? chosen;
    Widget host(bool known) => MaterialApp(
      home: Scaffold(
        body: EdnaSectionNavigation(
          currentPage: 'gallery',
          location: PlayerLocation.ship,
          header: const SizedBox(),
          hasCarrier: known,
          onSection: (section) => chosen = section,
        ),
      ),
    );
    final carrier = find.byKey(const ValueKey('nav-section-carrier'));
    await tester.pumpWidget(host(false));
    await tester.pumpAndSettle();
    final position = tester.getCenter(carrier);
    await tester.tap(carrier);
    expect(chosen, isNull);
    await tester.pumpWidget(host(true));
    await tester.pumpAndSettle();
    expect(tester.getCenter(carrier), position);
    await tester.tap(carrier);
    expect(chosen, NavSection.carrier);
  });

  testWidgets('a server has no ship controls, but SRV and suit pages', (
    tester,
  ) async {
    Widget server(final String page, final PlayerLocation location) =>
        MaterialApp(
          home: Scaffold(
            body: const SizedBox(),
            bottomNavigationBar: subNavigationBar(
              currentPage: page,
              showClientControls: false,
              location: location,
              onPage: (_) {},
            ),
          ),
        );
    await tester.pumpWidget(server('ship_status', PlayerLocation.ship));
    expect(find.byKey(const ValueKey('nav-ship_controls')), findsNothing);
    expect(find.text('STATUS'), findsOneWidget);
    await tester.pumpWidget(server('srv', PlayerLocation.srv));
    expect(find.byKey(const ValueKey('nav-ship_controls')), findsOneWidget);
    expect(find.text('SRV'), findsOneWidget);
  });

  testWidgets('the bottom bar lists the section and follows the location', (
    tester,
  ) async {
    String? tapped;
    await tester.pumpWidget(
      host('missions', PlayerLocation.ship, (p) => tapped = p),
    );
    expect(find.text('PILOT'), findsOneWidget);
    expect(find.text('WING'), findsOneWidget);
    expect(find.text('ROUTE'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('nav-fleet')));
    expect(tapped, 'fleet');

    await tester.pumpWidget(host('ship_controls', PlayerLocation.ship, (_) {}));
    expect(find.text('CONTROLS'), findsOneWidget);
    await tester.pumpWidget(host('on_foot', PlayerLocation.onFoot, (_) {}));
    expect(find.text('SUIT'), findsOneWidget);
    expect(find.text('CONTROLS'), findsNothing);
    await tester.pumpWidget(host('srv', PlayerLocation.srv, (_) {}));
    expect(find.text('SRV'), findsOneWidget);
  });

  testWidgets('every section builds its bottom bar without a crash', (
    tester,
  ) async {
    for (final entry in navItems.entries) {
      for (final item in entry.value) {
        await tester.pumpWidget(host(item.page, PlayerLocation.ship, (_) {}));
        expect(tester.takeException(), isNull, reason: item.page);
        // A bar needs two pages; a section of one has none.
        expect(
          find.byKey(const ValueKey('sub-navigation')),
          entry.value.length < 2 ? findsNothing : findsOneWidget,
        );
      }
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
      'COLONIES',
      'NAV',
      'COMMS',
      'CAMERA SUITE',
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
    expect(find.text('KAMERA-SUITE'), findsOneWidget);
  });

  testWidgets('pointing at an entry moves nothing', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              SizedBox(
                width: 320,
                child: EdnaSectionNavigation(
                  currentPage: 'missions',
                  location: PlayerLocation.ship,
                  header: const SizedBox(),
                  onSection: (_) {},
                ),
              ),
              const Expanded(child: SizedBox()),
            ],
          ),
          bottomNavigationBar: subNavigationBar(
            currentPage: 'missions',
            location: PlayerLocation.ship,
            onPage: (_) {},
          ),
        ),
      ),
    );
    List<Rect> layout() => [
      for (final e in [
        ...find.byType(Text).evaluate(),
        ...find.byType(Icon).evaluate(),
      ])
        if (e.renderObject case final RenderBox box)
          box.localToGlobal(Offset.zero) & box.size,
    ];
    final still = layout();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(1100, 400));
    addTearDown(mouse.removePointer);
    final targets = [
      for (final s in NavSection.values) ValueKey('nav-section-${s.name}'),
      for (final i in navItems[NavSection.cmdr]!) ValueKey('nav-${i.page}'),
    ];
    for (final key in targets) {
      await mouse.moveTo(tester.getCenter(find.byKey(key)));
      await tester.pumpAndSettle();
      expect(layout(), still, reason: '$key');
    }
  });
}
