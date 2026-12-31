import 'dart:convert';
import 'dart:math' as math;

import 'package:edna/app_settings.dart';
import 'package:edna/carrier/carrier_tracker.dart';
import 'package:edna/colonisation/colonisation_commands.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/commander/commander.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/exploration/survey_system_signal.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/galaxy_map/view/navigation.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/pilot_activity.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/system_map_page.dart';
import 'package:edna/system_map/body_glyph.dart';
import 'package:edna/system_map/body_markers.dart';
import 'package:edna/system_map/installations_panel.dart';
import 'package:edna/system_map/orrery_scene.dart';
import 'package:edna/system_map/station_glyph.dart';
import 'package:edna/system_map/system_bodies_panel.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_orbits.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/icarus_icons.dart';
import 'package:edna/widgets/detail_facts.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../mock_preferences.dart';

SystemStation _station(int id, String name, Map<String, dynamic> fields) =>
    SystemStation.fromJson({'name': name, 'market_id': id, ...fields});

const _star = SystemBody(
  name: 'Test A',
  kind: BodyKind.star,
  id: 0,
  solarRadii: 1,
);

final _stations = [
  _station(1, 'Tower', {'station_type': 'Installation'}),
  _station(2, 'Zenith', {'station_type': 'Outpost', 'station_body_id': 0}),
  _station(3, 'Enterprise', {
    'station_type': 'Orbis',
    'station_state': 'Construction',
    'parent_body_id': 0,
    'parent_source': 'ConstructionSite',
    'market_id': 123456789,
    'station_body_id': 42,
  }),
  _station(4, 'Base', {
    'station_type': 'Outpost',
    'parent_body_id': 6,
    'parent_name': 'Test A 5',
  }),
];

Widget _panel({
  int? address,
  List<SystemStation>? stations,
  List<ConstructionDepot> sites = const [],
  bool manageColony = false,
  bool colonising = false,
  List<SurveySystemSignal> carriers = const [],
  CarrierState? ownCarrier,
  bool star = true,
  List<SystemBody>? bodies,
}) => MaterialApp(
  theme: EdnaTheme.darkTheme,
  home: Scaffold(
    body: SystemBodiesPanel(
      carriers: carriers,
      ownCarrier: ownCarrier,
      sites: sites,
      manageColony: manageColony,
      colonising: colonising,
      map: SystemMap(
        name: 'Test',
        address: address,
        bodies: bodies ?? (star ? const [_star] : const []),
        stations: stations ?? _stations,
      ),
    ),
  ),
);

void main() {
  testWidgets('copy the system, selected body or context menu target', (
    tester,
  ) async {
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(_panel());
    await tester.pumpAndSettle();
    final copy = find.byTooltip('Copy name');
    await tester.tap(copy);
    expect(copied, 'Test');
    final star = find.byKey(const ValueKey('orbit-body-star-0'));
    await tester.tap(star);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(copy);
    expect(copied, 'Test A');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    for (final (target, name) in [
      (star, 'Test A'),
      (find.text('Enterprise'), 'Enterprise'),
      (find.byKey(const ValueKey('orbit-station-123456789')), 'Enterprise'),
    ]) {
      copied = null;
      await tester.tap(
        target,
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy name'));
      await tester.pumpAndSettle();
      expect(copied, name);
    }
  });

  testWidgets('construction displays future contributions and links', (
    tester,
  ) async {
    await tester.pumpWidget(
      _panel(
        manageColony: true,
        colonising: true,
        stations: [
          _station(11, 'Tower', {'station_type': 'Dodec', 'parent_body_id': 0}),
          _station(12, 'Far Port', {
            'station_type': 'Dodec',
            'parent_body_id': 2,
          }),
        ],
        sites: [
          ConstructionDepot(
            marketId: 55,
            updated: DateTime.utc(2026),
            station: 'Orbital Construction Site: Delta',
            plan: const FacilityData(
              type: 'Installation',
              subtype: 'Space Bar',
              parentId: 0,
            ),
          ),
        ],
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Delta').first);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(seconds: 1));
    for (final title in [
      'Future Strong Links',
      'Future Weak Links',
      'Future colony contribution',
    ]) {
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && w.data?.toLowerCase() == title.toLowerCase(),
        ),
        findsOneWidget,
      );
    }
    expect(find.text('Tower (Tourism)'), findsOneWidget);
    expect(find.text('Far Port (Tourism)'), findsOneWidget);
  });

  testWidgets('planned outpost uses plain economy headings', (tester) async {
    await tester.pumpWidget(
      _panel(
        manageColony: true,
        colonising: true,
        stations: [],
        sites: [
          ConstructionDepot(
            marketId: 55,
            updated: DateTime.utc(2026),
            station: 'Orbital Construction Site: Delta',
            plan: const FacilityData(
              type: 'Outpost',
              subtype: 'Industrial',
              parentId: 0,
            ),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delta').first);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('ECONOMY'), findsOneWidget);
    expect(find.text('ECONOMY WEIGHTS'), findsOneWidget);
    expect(find.text('FUTURE COLONY CONTRIBUTION'), findsOneWidget);
  });

  testWidgets('economy weights follow displayed percentages in both modes', (
    tester,
  ) async {
    for (final simulate in [false, true]) {
      await tester.pumpWidget(
        _panel(
          manageColony: true,
          colonising: true,
          bodies: const [
            _star,
            SystemBody(
              id: 1,
              name: 'Test 1',
              kind: BodyKind.planet,
              subType: 'Earthlike body',
              parents: [BodyParent('Star', 0)],
            ),
          ],
          stations: [
            _station(7, 'Aurelian Grand', {
              'station_type': 'Dodec',
              'parent_body_id': 1,
              'economies': [
                {'Name': 'Agriculture', 'Proportion': 1.8},
                {'Name': 'High Tech', 'Proportion': 1.4},
                {'Name': 'Tourism', 'Proportion': 1.4},
                {'Name': 'Military', 'Proportion': 1.0},
              ],
            }),
            SystemStation.fromJson({
              'market_id': 8,
              'name': "Kaylee's Rest",
              'station_type': 'Installation',
              'subtype': 'Space Bar',
              'parent_body_id': 1,
            }, projected: simulate),
          ],
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Aurelian Grand').first);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(seconds: 1));
      final rows = tester
          .widgetList<DetailRow>(find.byType(DetailRow))
          .where((row) => row.value.endsWith('%'));
      expect(rows.map((row) => row.value), ['260%', '180%', '140%', '100%']);
      expect(rows.first.comparison, simulate ? isNull : '140%');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a commercial outpost shows estimated weights before docking', (
    tester,
  ) async {
    await tester.pumpWidget(
      _panel(
        manageColony: true,
        colonising: true,
        bodies: const [
          _star,
          SystemBody(
            id: 2,
            name: 'Test 2',
            kind: BodyKind.planet,
            subType: 'High metal content body',
            parents: [BodyParent('Star', 0)],
          ),
        ],
        stations: [
          _station(7, 'Hartsfield Hub', {
            'station_type': 'Outpost',
            'subtype': 'Commercial',
            'parent_body_id': 2,
          }),
          _station(8, 'Farm', {
            'station_type': 'Installation',
            'subtype': 'Space Farm',
            'parent_body_id': 2,
          }),
        ],
      ),
    );
    // Trade links animate continuously.
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Hartsfield Hub').first);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Extraction'), findsNWidgets(2));
    expect(find.text('Agriculture'), findsNWidgets(2));
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);
    expect(find.text('Unknown factors'), findsNothing);
  });

  testWidgets('live target moves between a site and station at the same body', (
    tester,
  ) async {
    const planet = SystemBody(
      id: 1,
      name: 'Test 1',
      kind: BodyKind.planet,
      radiusKm: 6000,
    );
    const siteName = 'Orbital Construction Site: Veron Relay';
    final sites = [
      ConstructionDepot(
        marketId: 55,
        updated: DateTime.utc(2026),
        station: siteName,
        plan: const FacilityData(parentId: 1),
      ),
    ];
    final map = SystemMap(
      name: 'Test',
      address: 123,
      bodies: const [planet],
      stations: [
        _station(7, 'Beacon', {
          'station_type': 'Installation',
          'parent_body_id': 1,
        }),
      ],
    );
    const carrier = CarrierState(
      id: 88,
      callsign: 'XZJ-4XZ',
      orbit: (address: '123', body: 1),
    );
    Future<void> target(String name, int? id, {int system = 123}) async {
      final status = Status.fromServer(
        online: true,
        flags: 0,
        flags2: 0,
        guiFocus: 0,
        extra: {
          'Destination': {'System': system, 'Body': 1, 'Name': name},
        },
      );
      final markers = BodyMarkers.forMap(
        map,
        status,
        sites: sites,
        carrier: carrier,
      );
      expect(markers.facilityId, id);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SystemBodiesPanel(
              map: map,
              status: status,
              sites: sites,
              ownCarrier: carrier,
              carriers: const [
                SurveySystemSignal(
                  id: 'XZJ-4XZ',
                  kind: SystemSignalKind.fleetCarrier,
                  name: 'ASUNA XZJ-4XZ',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final pin = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is BodyMarkerPainter,
      );
      if (id == null) {
        expect(find.byIcon(Icons.gps_fixed), findsNothing);
        expect(pin, system == 123 ? findsOneWidget : findsNothing);
        return;
      }
      final marker = find.byWidgetPredicate(
        (w) => w is FacilityMarker && w.marketId == id,
      );
      final center = tester.getCenter(marker) - tester.getTopLeft(pin);
      final painter =
          tester.widget<CustomPaint>(pin).painter! as BodyMarkerPainter;
      expect(
        painter.shouldRepaint(
          BodyMarkerPainter(markers, {}, facilityCenter: center),
        ),
        isFalse,
      );
      expect(
        find.descendant(
          of: find.byType(InstallationsPanel),
          matching: find.byIcon(Icons.gps_fixed),
        ),
        findsOneWidget,
      );
    }

    await target(siteName, 55);
    await target('BEACON', 7);
    await target('ASUNA XZJ-4XZ', 88);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('orbit-carrier-88')),
        matching: find.byIcon(IcarusIcons.fleetCarrier),
      ),
      findsOneWidget,
    );
    await target('XZJ-4XZ', 88);
    await target('ASUNA ABC-123', null);
    await target('ASUNA XZJ-4XZ', null, system: 456);
    await target('Test 1', null);
    await target(siteName, null, system: 456);
  });

  testWidgets('Colonisation lists only unrecorded live facilities', (
    tester,
  ) async {
    mockPreferences();
    final settings = await EdnaAppSettings().initialize();
    final old = settings.pilotActivity;
    addTearDown(() => settings.pilotActivity = old);
    settings.pilotActivity = PilotActivity.colonisation;
    final session = SessionStorage();
    final previous = session.colonisation;
    addTearDown(() => session.colonisationPart.show(previous));
    session.colonisationPart.show(
      ColonisationState(
        depots: [
          ConstructionDepot(
            marketId: 55,
            updated: DateTime.utc(2026),
            system: 'Test',
            station: 'Orbital Construction Site: Relay One',
          ),
        ],
      ),
    );
    const survey = SystemSurvey(
      system: 'Test',
      systemSignals: [
        SurveySystemSignal(
          id: 'Orbital Construction Site: Relay One',
          kind: SystemSignalKind.installation,
        ),
        SurveySystemSignal(id: 'Tower', kind: SystemSignalKind.installation),
        SurveySystemSignal(id: 'Beacon', kind: SystemSignalKind.installation),
        SurveySystemSignal(id: 'Port', kind: SystemSignalKind.station),
        SurveySystemSignal(
          id: 'Planetary Construction Site: Delta',
          kind: SystemSignalKind.installation,
        ),
        SurveySystemSignal(id: 'Orion', kind: SystemSignalKind.megaship),
        SurveySystemSignal(id: 'Tour', kind: SystemSignalKind.touristBeacon),
        SurveySystemSignal(id: 'ABC-123', kind: SystemSignalKind.fleetCarrier),
      ],
    );
    Future<void> show({bool recorded = false, bool live = true}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: EdnaTheme.darkTheme,
          home: Scaffold(
            body: SystemMapView(
              map: SystemMap(
                name: 'Test',
                bodies: const [_star],
                stations: [
                  _stations.first,
                  if (recorded) ...[
                    _station(7, 'Beacon', {'station_type': 'Installation'}),
                    _station(8, 'Port', {'station_type': 'Orbis'}),
                    _station(9, 'Delta', {'station_type': 'Installation'}),
                  ],
                ],
              ),
              survey: survey,
              catalogueOnly: !live,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show();
    final panel = find.byKey(const ValueKey('survey-system-signals'));
    expect(find.text('INSTALLATIONS TO VISIT'), findsOneWidget);
    for (final signal in survey.systemSignals) {
      expect(
        find.descendant(
          of: panel,
          matching: find.byKey(ValueKey((signal.kind, signal.id))),
        ),
        [
              'Beacon',
              'Port',
              'Planetary Construction Site: Delta',
            ].contains(signal.id)
            ? findsOneWidget
            : findsNothing,
      );
    }
    await show(recorded: true);
    expect(panel, findsNothing);
    await show(live: false);
    expect(panel, findsNothing);
  });

  testWidgets('claim control and owner fields follow activity and system', (
    tester,
  ) async {
    // Keep the claim button accessible while station details are open.
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    mockPreferences();
    final settings = await EdnaAppSettings().initialize();
    final session = SessionStorage();
    final oldCommander = session.cmdr;
    final oldState = session.colonisation;
    final oldStore = session.colonisationPart.store;
    final oldActivity = settings.pilotActivity;
    addTearDown(() {
      session.cmdr = oldCommander;
      session.colonisationPart.store = oldStore;
      session.colonisationPart.show(oldState);
      settings.pilotActivity = oldActivity;
    });
    const address = 9007199254740993;
    final site = ConstructionDepot(
      marketId: 55,
      updated: DateTime.utc(2026),
      systemAddress: address,
      station: 'Orbital Construction Site: Relay One',
      plan: const FacilityData(
        type: 'Installation',
        subtype: 'Relay',
        layout: 'Enodia',
      ),
      resources: const [
        ConstructionResource(
          symbol: 'water',
          name: 'Water',
          required: 90,
          provided: 45,
        ),
      ],
    );
    ColonisationState snapshot(bool owned) => ColonisationState(
      ownedSystems: {'123', if (owned) '$address'},
      depots: [site],
    );
    session.cmdr = const Commander(fid: 'F1');
    session.colonisationPart.show(snapshot(false));
    final edits = <bool>[];
    session.colonisationPart.store = (fid, {edit, claim}) async {
      expect(fid, 'F1');
      if (edit != null) {
        final tracker = ColonisationTracker()
          ..restore(session.colonisation.toJson());
        expect(edit(tracker), isTrue);
        return tracker.state;
      }
      expect(claim!.address, address);
      edits.add(claim.claimed);
      return snapshot(claim.claimed);
    };
    final map = SystemMap(
      name: 'Test',
      address: address,
      bodies: const [_star],
      stations: [
        _station(1, 'Alpha', {
          'station_type': 'Outpost',
          'primary_port': 1,
          'parent_body_id': 0,
          'subtype': 'Commercial',
          'layout': 'Plutus',
          'economies': [
            {'Name': 'Tourism', 'Proportion': 1.4},
          ],
        }),
        _station(2, 'Beta', {'station_type': 'Outpost', 'parent_body_id': 0}),
      ],
    );
    settings.pilotActivity = PilotActivity.cruising;
    await tester.pumpWidget(
      MaterialApp(
        theme: EdnaTheme.darkTheme,
        home: Scaffold(
          body: ListenableBuilder(
            listenable: session,
            builder: (_, _) => SystemMapView(map: map),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final flag = find.byKey(const ValueKey('system-claim'));
    expect(flag, findsNothing);
    expect(find.byTooltip('Shopping list'), findsNothing);
    settings.pilotActivity = PilotActivity.colonisation;
    await tester.pumpAndSettle();
    expect(find.byTooltip('Claim system'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber), findsNothing);
    Future<void> tap(Finder item) async {
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    await tap(find.byTooltip('Shopping list'));
    expect(find.text('Shopping list'), findsOneWidget);
    await tap(find.byTooltip('Shopping list'));
    expect(find.text('Shopping list'), findsNothing);
    await tap(find.text('Relay One'));
    await tap(find.byTooltip('Pause'));
    expect(session.colonisation.depots.single.paused, isTrue);
    await tap(find.byTooltip('Resume'));
    expect(session.colonisation.depots.single.paused, isFalse);
    expect(find.text('Water'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Enodia'), findsNothing);
    await tap(find.text('Alpha').first);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('Primary port'), findsNothing);
    expect(find.text('Plutus'), findsNothing);
    expect(find.text('Tier'), findsNothing);
    expect(find.text('ECONOMY WEIGHTS'), findsNothing);
    expect(find.text('COLONY CONTRIBUTION'), findsNothing);
    await tap(find.text('Edit'));
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Parent body'),
      ),
      findsOneWidget,
    );
    expect(find.text('Subtype'), findsOneWidget);
    expect(find.text('Layout'), findsOneWidget);
    expect(find.text('Primary port'), findsNothing);
    expect(find.text('Link receiver'), findsNothing);
    await tap(find.text('Cancel'));
    await tap(flag);
    expect(edits, [true]);
    expect(find.byTooltip('Unclaim system'), findsOneWidget);
    // Alpha is primary. Only Beta's subtype and the site's parent are missing.
    expect(
      find.descendant(
        of: find.byType(InstallationsPanel),
        matching: find.byIcon(Icons.warning_amber),
      ),
      findsNWidgets(2),
    );
    expect(
      find.textContaining('Several ports have equal priority'),
      findsNothing,
    );
    expect(find.text('Primary port'), findsOneWidget);
    expect(find.text('Plutus'), findsOneWidget);
    expect(find.text('Tier'), findsOneWidget);
    expect(find.text('ECONOMY WEIGHTS'), findsOneWidget);
    expect(find.text('COLONY CONTRIBUTION'), findsOneWidget);
    settings.pilotActivity = PilotActivity.cruising;
    await tester.pumpAndSettle();
    expect(flag, findsNothing);
    expect(find.byIcon(Icons.warning_amber), findsNothing);
    expect(find.text('Primary port'), findsNothing);
    expect(find.text('Plutus'), findsNothing);
    expect(find.text('Tier'), findsNothing);
    expect(find.text('ECONOMY WEIGHTS'), findsNothing);
    expect(find.text('COLONY CONTRIBUTION'), findsNothing);
    for (final activity in [
      PilotActivity.cruising,
      PilotActivity.exploration,
    ]) {
      settings.pilotActivity = activity;
      await tester.pump();
      await tester.tap(find.text('Edit'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Subtype'), findsOneWidget);
      expect(find.text('Layout'), findsOneWidget);
      expect(find.text('Primary port'), findsNothing);
      expect(find.text('Link receiver'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }
    settings.pilotActivity = PilotActivity.colonisation;
    await tester.pumpAndSettle();
    await tap(flag);
    expect(edits, [true, false]);
    expect(find.text('Primary port'), findsNothing);
    expect(find.text('Relay One'), findsOneWidget);
  });

  testWidgets(
    'only a tie for the highest local port tier offers a link receiver',
    (tester) async {
      final remote = RemoteData.instance;
      final previous = remote.remote;
      addTearDown(() => remote.remote = previous);
      final edits = <Map<String, Object?>>[];
      remote.remote = (kind, params) async {
        expect(kind, DataKind.editStation);
        edits.add(params);
        return true;
      };
      await tester.pumpWidget(
        _panel(
          manageColony: true,
          bodies: const [
            _star,
            SystemBody(id: 1, name: 'Test A 1', kind: BodyKind.planet),
          ],
          stations: [
            _station(1, 'Alpha', {
              'station_type': 'Outpost',
              'parent_body_id': 0,
            }),
            _station(2, 'Beta', {
              'station_type': 'Outpost',
              'parent_body_id': 0,
            }),
            _stations[2], // An Orbis outranks both outposts at the star.
            _station(3, 'Gamma', {
              'station_type': 'Outpost',
              'parent_body_id': 1,
            }),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alpha').first);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Link receiver'), findsNothing);
      await tester.tap(find.byType(DropdownButtonFormField<String>).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test A 1').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Link receiver'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Primary port'));
      await tester.pumpAndSettle();
      expect(find.text('Link receiver'), findsNothing);
      await tester.tap(find.text('Primary port'));
      await tester.pumpAndSettle();
      expect(find.text('Link receiver'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(edits.single['marketId'], 1);
      expect(edits.single['facility'], containsPair('parentId', 1));
      expect(edits.single['facility'], containsPair('linkReceiver', true));
    },
  );

  group('dragging facilities from the catalogue', () {
    const planet = SystemBody(
      id: 1,
      name: 'Test A 1',
      kind: BodyKind.planet,
      parents: [BodyParent('Star', 0)],
    );
    const moon = SystemBody(
      id: 2,
      name: 'Test A 1 a',
      kind: BodyKind.planet,
      landable: true,
      parents: [BodyParent('Planet', 1), BodyParent('Star', 0)],
    );
    const bodies = [_star, planet, moon];
    final edits = <Map<String, Object?>>[];
    final previews = find.byWidgetPredicate(
      (w) => w is FacilityMarker && w.preview != null,
    );
    Finder body(int id) =>
        find.byKey(ValueKey('orbit-body-${id == 0 ? 'star' : 'planet'}-$id'));
    Future<TestGesture> start(WidgetTester tester, String name) async {
      final mouse = await tester.startGesture(
        tester.getCenter(find.text(name).first),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveBy(const Offset(-40, 0));
      await tester.pumpAndSettle();
      return mouse;
    }

    setUp(() {
      edits.clear();
      final data = RemoteData.instance;
      final previous = data.remote;
      addTearDown(() => data.remote = previous);
      data.remote = (kind, params) async {
        expect(kind, DataKind.editStation);
        edits.add(params);
        return true;
      };
    });

    testWidgets('drag and edit use the game BodyID of an EDSM-only planet', (
      tester,
    ) async {
      final mars = SystemBody.fromEdsm({
        'name': 'Mars',
        'type': 'Planet',
        'id': 12345,
        'bodyId': 5,
        'parents': [
          {'Star': 0},
        ],
      })!;
      Future<void> show({int? parent}) async {
        await tester.pumpWidget(
          _panel(
            bodies: [_star, mars],
            stations: [
              _station(1, 'Mars High', {
                'station_type': 'Orbis',
                'parent_body_id': parent,
              }),
            ],
          ),
        );
        await tester.pumpAndSettle();
      }

      await show();
      final drag = await start(tester, 'Mars High');
      await drag.moveTo(tester.getCenter(body(5)));
      await tester.pumpAndSettle();
      await drag.up();
      await tester.pumpAndSettle();
      expect(edits.single['facility'], {'parentId': 5});
      await show(parent: 5);
      await tester.tap(find.text('Mars High').first);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('orbit-body-details')),
          matching: find.text('Mars'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      final field = tester.widget<DropdownButtonFormField<String>>(
        find.byType(DropdownButtonFormField<String>).last,
      );
      expect(field.initialValue, '5');
    });

    testWidgets('previews both positions and writes only the dropped parent', (
      tester,
    ) async {
      await tester.pumpWidget(_panel(bodies: bodies, stations: [_stations[2]]));
      await tester.pumpAndSettle();
      final mouse = await start(tester, 'Enterprise');
      final target = tester.getCenter(body(1));
      await mouse.moveTo(target);
      await tester.pumpAndSettle();
      expect(tester.getRect(body(1)).contains(target), isTrue);
      expect(
        tester.widgetList<FacilityMarker>(previews).map((w) => w.preview),
        unorderedEquals([EdnaTheme.danger, EdnaTheme.ok]),
      );
      expect(find.byKey(const ValueKey('orbit-body-hover')), findsNothing);
      expect(edits, isEmpty);
      await mouse.moveTo(const Offset(15, 15));
      await tester.pumpAndSettle();
      expect(previews, findsNothing);
      await mouse.moveTo(tester.getCenter(body(2)));
      await tester.pumpAndSettle();
      await mouse.moveBy(const Offset(1, 0));
      await tester.pumpAndSettle();
      expect(previews, findsNWidgets(2));
      expect(edits, isEmpty);
      await mouse.up();
      await tester.pumpAndSettle();
      expect(previews, findsNothing);
      expect(edits, [
        {
          'marketId': 123456789,
          'facility': {'parentId': 2},
        },
      ]);
      await tester.pumpWidget(
        _panel(
          bodies: bodies,
          stations: [
            _station(123456789, 'Enterprise', {
              'station_type': 'Orbis',
              'parent_body_id': 2,
            }),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final placed = find.byKey(const ValueKey('orbit-station-123456789'));
      final moonGlyph = find.descendant(
        of: body(2),
        matching: find.byType(BodyGlyph),
      );
      expect(
        tester.getCenter(placed).dx,
        greaterThan(tester.getCenter(moonGlyph).dx),
      );
      expect(
        tester.getCenter(placed).dy,
        closeTo(tester.getCenter(moonGlyph).dy, 1),
      );
      expect(previews, findsNothing);
    });

    testWidgets(
      'a starport previews before outposts even when last in the catalogue',
      (tester) async {
        final others = [
          for (var i = 1; i < 7; i++)
            _station(i, 'Port $i', {
              'station_type': 'Outpost',
              'parent_body_id': 1,
            }),
        ];
        await tester.pumpWidget(
          _panel(bodies: bodies, stations: [...others, _stations[2]]),
        );
        await tester.pumpAndSettle();
        final mouse = await start(tester, 'Enterprise');
        final point = tester.getCenter(body(1));
        await mouse.moveTo(point);
        await tester.pumpAndSettle();
        final green = find.byWidgetPredicate(
          (w) => w is FacilityMarker && w.preview == EdnaTheme.ok,
        );
        final first = find.byKey(const ValueKey('orbit-station-1'));
        expect(
          tester.getCenter(green).dy,
          inExclusiveRange(point.dy, tester.getCenter(first).dy),
        );
        expect(
          tester.getRect(body(2)).bottom,
          lessThanOrEqualTo(tester.getSize(find.byType(SystemOrbits)).height),
        );
        await mouse.moveTo(tester.getCenter(body(2)));
        await tester.pumpAndSettle();
        await mouse.moveBy(const Offset(1, 0));
        await tester.pumpAndSettle();
        expect(
          tester.getCenter(green).dx,
          greaterThan(tester.getCenter(body(2)).dx),
        );
        await mouse.moveTo(const Offset(15, 15));
        await mouse.up();
        await tester.pumpAndSettle();
        expect(edits, isEmpty);
        expect(previews, findsNothing);
      },
    );

    testWidgets('first placement on star zero, cancellation and no-op drops', (
      tester,
    ) async {
      await tester.pumpWidget(
        _panel(bodies: bodies, stations: [_stations[0], _stations[2]]),
      );
      await tester.pumpAndSettle();
      final same = await start(tester, 'Enterprise');
      await same.moveTo(tester.getCenter(body(0)));
      await tester.pumpAndSettle();
      expect(previews, findsNothing);
      await same.up();
      await tester.pumpAndSettle();
      final outside = await start(tester, 'Tower');
      await outside.moveTo(tester.getCenter(body(1)));
      await tester.pumpAndSettle();
      expect(previews, findsOneWidget);
      await outside.cancel();
      await tester.pumpAndSettle();
      expect(previews, findsNothing);
      expect(edits, isEmpty);
      final mouse = await start(tester, 'Tower');
      await mouse.moveTo(tester.getCenter(body(0)));
      await tester.pumpAndSettle();
      expect(tester.widget<FacilityMarker>(previews).preview, EdnaTheme.ok);
      await mouse.up();
      await tester.pumpAndSettle();
      expect(edits, [
        {
          'marketId': 1,
          'facility': {'parentId': 0},
        },
      ]);
    });

    testWidgets(
      'settlements only preview on confirmed landable worlds without hover',
      (tester) async {
        await tester.pumpWidget(
          _panel(
            bodies: const [
              ...bodies,
              SystemBody(
                id: 3,
                name: 'Test A 2',
                kind: BodyKind.planet,
                landable: false,
                parents: [BodyParent('Star', 0)],
              ),
              SystemBody(
                id: 4,
                name: 'Test A 3',
                kind: BodyKind.planet,
                parents: [BodyParent('Star', 0)],
              ),
            ],
            stations: [
              _station(7, 'Port', {
                'station_type': 'OnFootSettlement',
                'parent_body_id': 1,
              }),
              _station(8, 'Village', {
                'station_type': 'CraterPort',
                'parent_body_id': 2,
              }),
            ],
          ),
        );
        await tester.pumpAndSettle();
        final mouse = await start(tester, 'Port');
        await mouse.moveTo(tester.getCenter(find.text('Village')));
        await tester.pumpAndSettle();
        void noHover() {
          expect(find.byKey(const ValueKey('orbit-body-hover')), findsNothing);
          final icons = tester.widgetList<StationGlyph>(
            find.descendant(
              of: find.byType(InstallationsPanel),
              matching: find.byType(StationGlyph),
            ),
          );
          expect(icons.every((g) => g.tint == null), isTrue);
        }

        noHover();
        for (final id in [0, 3, 4]) {
          await mouse.moveTo(tester.getCenter(body(id)));
          await tester.pumpAndSettle();
          expect(previews, findsNothing);
          noHover();
        }
        await mouse.moveTo(tester.getCenter(body(2)));
        await tester.pumpAndSettle();
        noHover();
        for (final (id, color) in [(1, EdnaTheme.danger), (2, EdnaTheme.ok)]) {
          final marker = find.byWidgetPredicate(
            (w) => w is FacilityMarker && w.preview == color,
          );
          expect(
            tester.getRect(body(id)).contains(tester.getCenter(marker)),
            isTrue,
          );
        }
        await mouse.up();
        await tester.pumpAndSettle();
        expect(edits.single['facility'], {'parentId': 2});
      },
    );

    testWidgets('surface site preview fits the moon disc and stays centred', (
      tester,
    ) async {
      final site = ConstructionDepot(
        marketId: 55,
        updated: DateTime.utc(2026),
        station: 'Planetary Construction Site: Shao Hub',
      );
      await tester.pumpWidget(
        _panel(bodies: bodies, stations: [], sites: [site]),
      );
      await tester.pumpAndSettle();
      final glyph = find.descendant(
        of: body(2),
        matching: find.byType(BodyGlyph),
      );
      final mouse = await start(tester, 'Shao Hub');
      await mouse.moveTo(tester.getCenter(glyph));
      await tester.pumpAndSettle();
      final diameter =
          (tester.getTopRight(glyph) - tester.getTopLeft(glyph)).distance *
          2 *
          BodyGlyph.discRadius(BodyKind.planet, 1);
      expect(
        (tester.getCenter(previews) - tester.getCenter(glyph)).distance,
        lessThan(.01),
      );
      expect(
        (tester.getTopRight(previews) - tester.getTopLeft(previews)).distance,
        lessThan(diameter),
      );
      await mouse.cancel();
      await tester.pumpAndSettle();
    });

    testWidgets('construction sites retain their plan on drop', (tester) async {
      final site = ConstructionDepot(
        marketId: 55,
        updated: DateTime.utc(2026),
        station: 'Orbital Construction Site: Delta',
        plan: const FacilityData(
          type: 'Installation',
          subtype: 'Relay',
          layout: 'Enodia',
        ),
      );
      final commands = ColonisationCommands.instance;
      final previous = commands.remote;
      addTearDown(() => commands.remote = previous);
      final requests = <ColonisationRequestMessage>[];
      commands.remote = (r) async => requests.add(r);
      await tester.pumpWidget(
        _panel(bodies: bodies, stations: [], sites: [site]),
      );
      await tester.pumpAndSettle();
      final mouse = await start(tester, 'Delta');
      await mouse.moveTo(tester.getCenter(body(1)));
      await tester.pumpAndSettle();
      expect(requests, isEmpty);
      await mouse.up();
      await tester.pumpAndSettle();
      expect(edits, isEmpty);
      expect(requests.single.op, ColonisationOp.edit);
      expect(requests.single.params, {
        'marketId': 55,
        'parentId': 1,
        'type': 'Installation',
        'subtype': 'Relay',
        'layout': 'Enodia',
      });
    });
  });

  testWidgets('choosing a receiver clears warnings for its entire tie only', (
    tester,
  ) async {
    Future<void> showPorts({
      int primary = 4,
      int? receiver,
      bool colonising = true,
    }) async {
      await tester.pumpWidget(
        _panel(
          manageColony: colonising,
          stations: [
            for (final (id, type) in [
              (1, 'Orbis'),
              (2, 'Dodec'),
              (3, 'Ocellus'),
              (4, 'Outpost'),
              (5, 'CraterPort'),
              (6, 'CraterPort'),
            ])
              _station(id, 'Port $id', {
                'station_type': type,
                'parent_body_id': 0,
                if (id == primary) 'primary_port': 1,
                if (type == 'Outpost') 'subtype': 'Commercial',
                if (id == receiver) 'link_receiver': 1,
              }),
          ],
        ),
      );
      await tester.pumpAndSettle();
    }

    final warning = find.byTooltip(
      'Several ports have equal priority. Choose Edit on the first one built '
      'and select Link receiver.',
    );
    await showPorts();
    expect(warning, findsNWidgets(5));
    expect(find.byIcon(Icons.warning_amber), findsNWidgets(5));
    await showPorts(colonising: false);
    expect(warning, findsNothing);
    expect(find.byIcon(Icons.warning_amber), findsNothing);
    await showPorts(receiver: 2);
    expect(warning, findsNWidgets(2));
    for (final id in [5, 6]) {
      expect(
        find.descendant(of: find.byKey(ValueKey(id)), matching: warning),
        findsOneWidget,
      );
    }
    await showPorts();
    expect(warning, findsNWidgets(5));
    // The primary port resolves the three orbital starports only.
    await showPorts(primary: 1);
    expect(warning, findsNWidgets(2));
    await tester.tap(find.text('Port 2').first);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Link receiver'), findsNothing);
    await tester.tap(find.text('Primary port'));
    await tester.pumpAndSettle();
    expect(find.text('Link receiver'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Port 1').first);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Link receiver'), findsNothing);
    await tester.tap(find.text('Primary port').last);
    await tester.pumpAndSettle();
    expect(find.text('Link receiver'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await showPorts(primary: 4);
    expect(warning, findsNWidgets(5));
  });

  testWidgets('one triangle lists every warning also shown on touch', (
    tester,
  ) async {
    const parent = 'Parent body unknown. Edit or drag on body.';
    const subtype = 'Subtype unknown. Choose Edit to set it.';
    const type = 'Station type unknown.';
    const primary =
        'No primary port selected. Mark the first port built as Primary port.';
    const receiver =
        'Several ports have equal priority. Choose Edit on the first one built '
        'and select Link receiver.';
    const completed =
        'Construction complete. Leave the construction site and visit the new facility, or delete this entry.';
    await tester.pumpWidget(
      _panel(
        manageColony: true,
        stations: [
          _stations.first,
          _station(2, 'Alpha', {
            'station_type': 'Outpost',
            'parent_body_id': 0,
          }),
          _station(3, 'Beta', {'station_type': 'Outpost', 'parent_body_id': 0}),
          _station(4, 'Gamma', {
            'station_type': 'SurfaceStation',
            'parent_body_id': 0,
          }),
        ],
        sites: [
          ConstructionDepot(
            marketId: 55,
            updated: DateTime.utc(2026),
            station: 'Orbital Construction Site: Delta',
            complete: true,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final list = find.byType(InstallationsPanel);
    final card = find.byKey(const ValueKey('orbit-body-details'));
    for (final (name, warnings) in [
      ('Tower', [parent, subtype]),
      ('Alpha', [subtype, primary, receiver]),
      ('Gamma', [type]),
      ('Delta', [completed, parent, type]),
    ]) {
      final label = find.descendant(of: list, matching: find.text(name));
      final row = find.ancestor(of: label, matching: find.byType(Row)).first;
      expect(
        find.descendant(of: row, matching: find.byIcon(Icons.warning_amber)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: row,
          matching: find.byTooltip(warnings.join('\n\n')),
        ),
        findsOneWidget,
      );
      await tester.tap(label);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      for (final message in warnings) {
        expect(
          find.descendant(of: card, matching: find.text(message)),
          findsOneWidget,
        );
      }
    }
  });

  testWidgets('only calculation inputs matter, layouts are optional', (
    tester,
  ) async {
    await tester.pumpWidget(
      _panel(
        manageColony: true,
        stations: [
          _station(1, 'Alpha', {
            'station_type': 'Dodec',
            'parent_body_id': 0,
            'primary_port': 1,
          }),
          _station(2, 'Beta', {
            'station_type': 'SurfaceStation',
            'planned_type': 'Installation',
            'subtype': 'Relay',
            'parent_body_id': 0,
          }),
        ],
        sites: [
          ConstructionDepot(
            marketId: 55,
            updated: DateTime.utc(2026),
            station: 'Planetary Construction Site: Delta',
            plan: const FacilityData(type: 'CraterPort', parentId: 1),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.warning_amber), findsNothing);
  });

  testWidgets('missing parents and completed sites show warning tips', (
    tester,
  ) async {
    final active = ConstructionDepot(
      marketId: 55,
      updated: DateTime.utc(2026),
      station: 'Orbital Construction Site: Delta',
    );
    final complete = ConstructionDepot(
      marketId: 56,
      updated: DateTime.utc(2026),
      station: 'Orbital Construction Site: Vista',
      complete: true,
    );
    await tester.pumpWidget(
      _panel(stations: [_stations[0], _stations[2]], sites: [active, complete]),
    );
    await tester.pumpAndSettle();
    final warnings = find.byIcon(Icons.warning_amber);
    expect(warnings, findsNWidgets(2));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    for (final (label, hint) in [
      ('Tower', 'Parent body unknown. Edit or drag on body.'),
      ('Vista', 'visit the new facility'),
    ]) {
      final name = tester.getRect(find.text(label));
      final icon = label == 'Tower' ? warnings.first : warnings.last;
      final target = tester.getCenter(icon);
      expect(target.dx, greaterThan(name.right));
      expect(target.dy, name.center.dy);
      await mouse.moveTo(target);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.textContaining(hint), findsOneWidget);
    }
    await mouse.removePointer();
    await tester.pumpWidget(
      _panel(
        stations: [
          _station(1, 'Tower', {
            'station_type': 'Installation',
            'parent_body_id': 0,
          }),
          _stations[2],
        ],
        sites: [active],
      ),
    );
    await tester.pumpAndSettle();
    expect(warnings, findsNothing);
  });

  testWidgets('orbital slots start with the link receiver, then follow size', (
    tester,
  ) async {
    const planet = SystemBody(
      id: 1,
      name: 'Test A 1',
      kind: BodyKind.planet,
      parents: [BodyParent('Star', 0)],
    );
    final site = ConstructionDepot(
      marketId: 6,
      updated: DateTime.utc(2026),
      station: 'Orbital Construction Site: Delta',
      plan: const FacilityData(type: 'Coriolis', parentId: 1),
    );
    Future<void> check(int receiver, List<int> order, {int? primary}) async {
      await tester.pumpWidget(
        _panel(
          manageColony: true,
          bodies: const [_star, planet],
          stations: [
            for (final (id, name, type) in [
              (1, 'Alpha', 'Installation'),
              (2, 'Bravo', 'Outpost'),
              (3, 'Charlie', 'AsteroidBase'),
              (4, 'Echo', 'Orbis'),
              (5, 'Zulu', 'Dodec'),
            ])
              _station(id, name, {
                'station_type': type,
                'parent_body_id': 1,
                if (id == primary) 'primary_port': 1,
                if (id == receiver) 'link_receiver': 1,
              }),
          ],
          sites: [site],
        ),
      );
      await tester.pumpAndSettle();
      var previous = tester
          .getCenter(find.byKey(const ValueKey('orbit-body-planet-1')))
          .dy;
      for (final id in order) {
        final key = id == 6 ? 'orbit-site-6' : 'orbit-station-$id';
        final y = tester.getCenter(find.byKey(ValueKey(key))).dy;
        expect(y, greaterThan(previous), reason: key);
        previous = y;
      }
    }

    await check(5, [5, 4, 3, 6, 2, 1]);
    await check(4, [4, 5, 3, 6, 2, 1]);
    await check(4, [5, 4, 3, 6, 2, 1], primary: 5);
    await check(4, [4, 5, 3, 6, 2, 1], primary: 2);
  });

  testWidgets(
    'facilities occupy the first inner slots and open their details',
    (tester) async {
      const planet = SystemBody(
        id: 1,
        name: 'Test A 1',
        kind: BodyKind.planet,
        parents: [BodyParent('Star', 0)],
      );
      const moon = SystemBody(
        id: 2,
        name: 'Test A 1 a',
        kind: BodyKind.planet,
        parents: [BodyParent('Planet', 1), BodyParent('Star', 0)],
      );
      final site = ConstructionDepot(
        marketId: 55,
        updated: DateTime.utc(2026),
        station: 'Orbital Construction Site: Relay One',
        dockDetails: const {
          'DistFromStarLS': 28.7,
          'LandingPads': {'Small': 0, 'Medium': 1, 'Large': 2},
          'StationServices': ['dock', 'rearm'],
        },
        plan: const FacilityData(
          type: 'Installation',
          subtype: 'Relay',
          layout: 'Enodia',
          parentId: 1,
        ),
      );
      await tester.pumpWidget(
        _panel(
          manageColony: true,
          bodies: const [_star, planet, moon],
          sites: [site],
          stations: [_stations[2]],
        ),
      );
      await tester.pumpAndSettle();
      Finder item(String id) => find.byKey(ValueKey('orbit-$id'));
      Offset center(String id) => tester.getCenter(item(id));
      expect(
        center('station-123456789').dx,
        inExclusiveRange(center('body-star-0').dx, center('body-planet-1').dx),
      );
      expect(
        center('site-55').dy,
        inExclusiveRange(
          center('body-planet-1').dy,
          center('body-planet-2').dy,
        ),
      );
      await tester.tap(item('site-55'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.text('29 ls'), findsOneWidget);
      expect(find.text('Large'), findsOneWidget);
      expect(find.text('Small'), findsNothing);
      expect(find.text('Dock · Rearm'), findsOneWidget);
      expect(find.text('Latitude'), findsNothing);
      expect(find.text('Longitude'), findsNothing);
      expect(find.text('Enodia'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      await tester.ensureVisible(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Station type'), findsOneWidget);
      expect(find.text('Primary port'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enterprise'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Station type'), findsNothing);
      final fields = tester
          .widgetList<DropdownButtonFormField<String>>(
            find.byType(DropdownButtonFormField<String>),
          )
          .toList();
      expect(fields[0].initialValue, 'Starport');
      expect(fields[0].onChanged, isNotNull);
      expect(fields[1].initialValue, 'Orbis');
      expect(fields[1].onChanged, isNotNull);
      expect(fields[2].onChanged, isNotNull);
      expect(find.text('Primary port'), findsOneWidget);
      expect(find.text('Link receiver'), findsNothing);
      final parent = tester
          .widgetList<DropdownButtonFormField<String>>(
            find.byType(DropdownButtonFormField<String>),
          )
          .last;
      expect(parent.initialValue, '0');
      expect(parent.onChanged, isNotNull);
      await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dodec').last);
      await tester.pumpAndSettle();
      expect(find.text('Apollo'), findsNothing);
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Installation').last);
      await tester.pumpAndSettle();
      expect(find.text('Primary port'), findsNothing);
      expect(find.text('Layout'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'surface facilities and their planet highlight each other without selecting each other',
    (tester) async {
      const planet = SystemBody(
        id: 1,
        name: 'Test A 1',
        kind: BodyKind.planet,
        parents: [BodyParent('Star', 0)],
        semiMajorAxisAu: 1,
        orbitalPeriodDays: 200,
        meanAnomaly: 20,
      );
      await tester.pumpWidget(
        _panel(
          bodies: const [_star, planet],
          stations: [
            _station(7, 'Port', {
              'station_type': 'CraterPort',
              'parent_body_id': 1,
            }),
            _station(8, 'Village', {
              'station_type': 'OnFootSettlement',
              'parent_body_id': 1,
            }),
            _station(9, 'Base', {
              'station_type': 'Outpost',
              'parent_body_id': 1,
            }),
            _station(10, 'Elsewhere', {
              'station_type': 'CraterPort',
              'parent_body_id': 2,
            }),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      final body = find.byKey(const ValueKey('orbit-body-planet-1'));
      final brackets = find.descendant(
        of: body,
        matching: find.byKey(const ValueKey('orbit-body-hover')),
      );
      Color bracketColor() =>
          (tester.widget<CustomPaint>(brackets).painter! as BodyBrackets).color;
      final list = find.byType(InstallationsPanel);
      Finder row(int market) =>
          find.descendant(of: list, matching: find.byKey(ValueKey(market)));
      Iterable<int> lit() => tester
          .widgetList<StationGlyph>(
            find.descendant(of: list, matching: find.byType(StationGlyph)),
          )
          .where((glyph) => glyph.tint == Colors.white)
          .map((glyph) => glyph.station!.marketId);
      Future<void> pointAt(Finder? target) async {
        await mouse.moveTo(
          target == null ? Offset.zero : tester.getCenter(target),
        );
        await tester.pumpAndSettle();
      }

      await pointAt(row(7));
      expect(bracketColor(), StationGlyph.normal);
      expect(lit(), [7]);
      await tester.tap(row(7));
      await pointAt(null);
      expect(bracketColor(), Colors.white);
      expect(lit(), [7]);
      await pointAt(row(8));
      expect(bracketColor(), Colors.white);
      await tester.tap(row(7));
      await pointAt(null);
      expect(brackets, findsNothing);
      await pointAt(body);
      expect(lit(), unorderedEquals([7, 8]));
      await tester.tap(body);
      await tester.pump(const Duration(milliseconds: 350));
      await pointAt(null);
      expect(bracketColor(), EdnaTheme.orange);
      expect(lit(), unorderedEquals([7, 8]));
      await tester.tap(row(8));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.blur_circular));
      await tester.pumpAndSettle();
      final canvas = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is OrreryScene,
      );
      final scene = tester.widget<CustomPaint>(canvas).painter! as OrreryScene;
      expect(scene.surfaceHighlights, {1: Colors.white});
      expect(scene.selected, isNull);
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'surface sites and ports share the landing arc, leaving the orbital lane clear',
    (tester) async {
      const planet = SystemBody(
        id: 1,
        name: 'Test A 1',
        kind: BodyKind.planet,
        parents: [BodyParent('Star', 0)],
      );
      final site = ConstructionDepot(
        marketId: 7,
        updated: DateTime.utc(2026),
        station: 'Planetary Construction Site: Port',
        plan: const FacilityData(parentId: 1),
      );
      final ports = [
        for (final (id, type) in [
          'CraterPort',
          'OnFootSettlement',
          'Hub',
        ].indexed)
          _station(id + 10, type, {'station_type': type, 'parent_body_id': 1}),
      ];
      final orbital = _station(9, 'Relay', {
        'station_type': 'Installation',
        'parent_body_id': 1,
      });
      for (final source in ['site', 'station', 'neither']) {
        await tester.pumpWidget(
          _panel(
            bodies: const [_star, planet],
            stations: [orbital, if (source == 'station') ...ports],
            sites: [if (source == 'site') site],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(FacilityMarker), findsOneWidget);
        expect(find.byKey(const ValueKey('orbit-station-9')), findsOneWidget);
        final glyph = tester.widget<BodyGlyph>(
          find.descendant(
            of: find.byKey(const ValueKey('orbit-body-planet-1')),
            matching: find.byType(BodyGlyph),
          ),
        );
        expect(glyph.hasSurfaceFacilities, source != 'neither');
        expect(glyph.landable, source != 'neither');
        if (source == 'site') expect(find.text('Port'), findsOneWidget);
        if (source == 'station') {
          expect(find.text('CraterPort'), findsOneWidget);
        }
      }
    },
  );

  testWidgets(
    'a single layout is filled in and locked, even with one editable parent',
    (tester) async {
      final site = ConstructionDepot(
        marketId: 7,
        updated: DateTime.utc(2026),
        station: 'Orbital Construction Site: Farm',
        plan: const FacilityData(type: 'Installation', subtype: 'Space Farm'),
      );
      await tester.pumpWidget(
        _panel(stations: [], sites: [site], manageColony: true),
      );
      await tester.tap(find.text('Farm'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      final dropdowns = tester
          .widgetList<DropdownButtonFormField<String>>(
            find.byType(DropdownButtonFormField<String>),
          )
          .toList();
      expect(dropdowns, hasLength(4));
      expect(dropdowns[1].onChanged, isNotNull);
      expect(dropdowns[2].initialValue, 'Demeter');
      expect(dropdowns[2].onChanged, isNull);
      expect(dropdowns[3].onChanged, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a construction site opens its needs and closes when removed', (
    tester,
  ) async {
    final site = ConstructionDepot(
      marketId: 55,
      updated: DateTime.utc(2026),
      station: 'Planetary Construction Site: Test Port',
      resources: const [
        ConstructionResource(
          symbol: 'water',
          name: 'Water',
          required: 90,
          provided: 45,
        ),
      ],
    );
    await tester.pumpWidget(_panel(stations: [], sites: [site]));
    await tester.tap(find.text('Test Port'));
    await tester.pumpAndSettle();
    expect(find.text('Water'), findsOneWidget);
    expect(find.text('45'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Remove Test Port?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_panel(stations: []));
    await tester.pumpAndSettle();
    expect(find.text('Water'), findsNothing);
    expect(find.text('Test Port'), findsNothing);
  });

  test('station metadata travels with the map without adding discoveries', () {
    final map = SystemMap(
      name: 'Test',
      bodies: const [_star],
      stations: _stations,
    );
    final copy = SystemMap.tryFromJson(jsonDecode(jsonEncode(map.toJson())))!;
    expect(copy.knownBodies, 1);
    expect(copy.bodies, hasLength(1));
    expect(copy.stations, hasLength(4));
    expect(copy.stations[2].parentId, 0);
  });

  test('a legacy map cannot publish a name-only installation', () {
    final map = SystemMap.tryFromJson({
      'name': 'Test',
      'stations': [
        {'id': 1, 'name': 'Ghost', 'signal_type': 'Installation'},
        {'id': 2, 'name': 'Invalid', 'market_id': 0},
        {'id': 3, 'name': 'Port', 'market_id': 123},
      ],
    })!;
    expect(map.stations.single.name, 'Port');
  });

  test('group by facility type, leaving missing data unclassified', () {
    StationGroup group(String? type) =>
        _station(1, 'Example', {'station_type': type}).group;
    expect(group('AsteroidBase'), StationGroup.starports);
    expect(group('SurfaceStation'), StationGroup.other);
    expect(group('Dodec'), StationGroup.starports);
    expect(group('Outpost'), StationGroup.outposts);
    expect(group('Installation'), StationGroup.orbital);
    expect(group('CraterPort'), StationGroup.ports);
    expect(group('CraterOutpost'), StationGroup.ports);
    expect(group('OnFootSettlement'), StationGroup.settlements);
    expect(group(null), StationGroup.other);
  });

  testWidgets(
    'navigation symbols use the station type and settlement pad size',
    (tester) async {
      final stations = [
        _station(1, 'Dodec', {'station_type': 'Dodec'}),
        _station(2, 'Orbis', {'station_type': 'Orbis'}),
        _station(3, 'Outpost', {'station_type': 'Outpost'}),
        _station(4, 'Large', {
          'station_type': 'OnFootSettlement',
          'pads_large': 1,
        }),
        _station(5, 'Small', {
          'station_type': 'OnFootSettlement',
          'pads_large': 0,
        }),
        _station(6, 'Port', {'station_type': 'CraterPort'}),
        _station(7, 'Surface outpost', {'station_type': 'CraterOutpost'}),
        _station(8, 'Relay', {'station_type': 'Installation'}),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Row(
            children: [
              for (final station in stations) StationGlyph(station, size: 20),
            ],
          ),
        ),
      );
      final icons = tester.widgetList<Icon>(find.byType(Icon));
      expect(icons.map((icon) => icon.icon), [
        IcarusIcons.dodecStarport,
        IcarusIcons.orbisStarport,
        IcarusIcons.outpost,
        IcarusIcons.planetaryPort,
        IcarusIcons.settlement,
        IcarusIcons.planetaryPortLarge,
        IcarusIcons.planetaryPort,
      ]);
      expect(icons.every((icon) => icon.color == StationGlyph.normal), isTrue);
      expect(
        find.descendant(
          of: find.byType(StationGlyph).last,
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('the system map only lists carriers from the current visit', (
    tester,
  ) async {
    Future<void> show(int address, {bool catalogue = false}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SystemMapView(
              map: SystemMap(
                name: 'Test',
                address: address,
                bodies: const [_star],
              ),
              survey: const SystemSurvey(
                system: 'Test',
                address: 42,
                systemSignals: [
                  SurveySystemSignal(
                    id: 'ABC-123',
                    kind: SystemSignalKind.fleetCarrier,
                  ),
                ],
              ),
              catalogueOnly: catalogue,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(42);
    expect(find.text('ABC-123'), findsOneWidget);
    await show(43);
    expect(find.byType(InstallationsPanel), findsNothing);
    await show(42, catalogue: true);
    expect(find.byType(InstallationsPanel), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('station edits prefill the name and require explicit deletion', (
    tester,
  ) async {
    final data = RemoteData.instance;
    final previous = data.remote;
    addTearDown(() => data.remote = previous);
    final edits = <Map<String, Object?>>[];
    data.remote = (kind, params) async {
      expect(kind, DataKind.editStation);
      edits.add(params);
      return true;
    };
    await tester.pumpWidget(_panel());
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).hitTestable());
      await tester.pumpAndSettle();
    }

    await tap('Base');
    await tap('Rename');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Base',
    );
    expect(tester.widget<TextField>(find.byType(TextField)).maxLength, isNull);
    final longName = 'New base ' * 20;
    await tester.enterText(find.byType(TextField), ' $longName');
    await tester.pumpAndSettle();
    await tap('Save');
    expect(find.byType(AlertDialog), findsNothing);
    await tap('Delete');
    await tap('Cancel');
    expect(edits, [
      {'marketId': 4, 'name': longName.trim()},
    ]);
    await tap('Delete');
    await tap('Delete');
    expect(edits.last, {'marketId': 4, 'delete': true});
    await tester.pumpWidget(const SizedBox());
  });

  test('hide stale construction signals only for matching stations', () {
    for (final prefix in ['Planetary', 'Orbital']) {
      final tracker = SurveySignalTracker();
      tracker.discover({
        'SignalName': '$prefix Construction Site: Ian Bell Institute',
        'SignalType': 'Installation',
      });
      final signal = tracker.destinations.single;
      expect(signal.listedInPanel({'ian bell institute'}), isTrue);
      expect(signal.listedInPanel({'ian bell'}), isFalse);
      expect(tracker.count, 1);
    }
  });

  test('squadron tags require a pipe in the displayed name', () {
    for (final (label, expected) in [
      ('EDEN', 'Eden'),
      ('CODEX OF EDEN', 'Codex Of Eden'),
    ]) {
      final signal = SurveySystemSignal(
        id: 'CODEX OF EDEN | SKSA',
        kind: SystemSignalKind.squadronCarrier,
        name: label,
      );
      expect(signal.carrierLabel, (name: expected, callsign: null));
    }
  });

  testWidgets(
    'carrier callsigns follow title-cased names in smaller grey text',
    (tester) async {
      final tracker = SurveySignalTracker();
      for (final (kind, label) in [
        ('FleetCarrier', 'THE BLODDY MARRY XZJ-4XZ'),
        ('SquadronCarrier', 'CODEX OF EDEN SERAPHIM | SKSA'),
      ]) {
        tracker.discover({'SignalType': kind, 'SignalName': label});
      }
      await tester.pumpWidget(_panel(carriers: tracker.destinations.toList()));
      await tester.pumpAndSettle();
      for (final (name, id) in [
        ('The Bloddy Marry', 'XZJ-4XZ'),
        ('Codex Of Eden Seraphim', 'SKSA'),
      ]) {
        final title = tester.widget<Text>(find.text('$name $id'));
        final line = title.textSpan! as TextSpan;
        final suffix = line.children!.last as TextSpan;
        expect(line.text, name);
        expect(suffix.text, id);
        expect(suffix.style!.color, EdnaTheme.textMediumEmphasis);
        expect(suffix.style!.fontSize, title.style!.fontSize! * .7);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('carrier details and focus follow the known orbit only', (
    tester,
  ) async {
    await tester.pumpWidget(
      _panel(
        address: 123,
        bodies: const [
          SystemBody(
            id: 1,
            name: 'Test 1',
            kind: BodyKind.planet,
            radiusKm: 6000,
          ),
        ],
        stations: [],
        ownCarrier: const CarrierState(
          id: 88,
          callsign: 'XZJ-4XZ',
          name: 'Asuna',
          orbit: (address: '123', body: 1),
        ),
        carriers: const [
          SurveySystemSignal(
            id: 'XZJ-4XZ',
            kind: SystemSignalKind.fleetCarrier,
            name: 'ASUNA XZJ-4XZ',
          ),
          SurveySystemSignal(
            id: 'EDEN | SKSA',
            kind: SystemSignalKind.squadronCarrier,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final marker = find.byKey(const ValueKey('orbit-carrier-88'));
    final row = find.text('Asuna XZJ-4XZ');
    final details = find.byKey(const ValueKey('orbit-body-details'));
    expect(row, findsOneWidget);
    await tester.tap(marker);
    await tester.pump(const Duration(milliseconds: 80));
    expect(details, findsNothing);
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    for (final value in ['Asuna', 'Fleet Carrier', 'ID', 'XZJ-4XZ']) {
      expect(
        find.descendant(of: details, matching: find.text(value)),
        findsOneWidget,
      );
    }
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eden SKSA'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('Focus in Orrery'), findsNothing);
    expect(find.text('Edit'), findsNothing);
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    for (final value in ['Eden', 'Squadron Carrier', 'Squadron', 'SKSA']) {
      expect(
        find.descendant(of: details, matching: find.text(value)),
        findsOneWidget,
      );
    }
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    await tester.tap(marker, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('Focus in Orrery'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(details, findsNothing);
    expect(find.byType(GalaxyNavigation), findsOneWidget);
    expect(find.byKey(const ValueKey(('orrery', 88))), findsOneWidget);
  });

  testWidgets('carrier categories follow stations in one scrolling list', (
    tester,
  ) async {
    Future<void> show(int ports, int carriers) async {
      await tester.pumpWidget(
        _panel(
          stations: [
            for (var i = 1; i <= ports; i++)
              _station(i, 'Port $i', {'station_type': 'Orbis'}),
          ],
          carriers: [
            for (var i = 1; i <= carriers; i++)
              SurveySystemSignal(
                id: 'Carrier $i',
                kind: i == 1
                    ? SystemSignalKind.squadronCarrier
                    : SystemSignalKind.fleetCarrier,
              ),
          ],
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(0, 2);
    expect(find.byIcon(IcarusIcons.fleetCarrierLg), findsOneWidget);
    expect(find.byIcon(IcarusIcons.fleetCarrier), findsOneWidget);
    await show(1, 2);
    void checkColumns() {
      final port = find.descendant(
        of: find.byType(InstallationsPanel),
        matching: find.text('Port 1'),
      );
      final x = tester.getTopLeft(port).dx;
      final center = tester.getCenter(find.byType(StationGlyph)).dx;
      for (final (label, icon) in [
        ('Carrier 1', IcarusIcons.fleetCarrierLg),
        ('Carrier 2', IcarusIcons.fleetCarrier),
      ]) {
        expect(tester.getTopLeft(find.text(label)).dx, x);
        expect(tester.getCenter(find.byIcon(icon)).dx, center);
      }
    }

    checkColumns();
    await tester.tap(find.text('Port 1'));
    await tester.pumpAndSettle();
    checkColumns();
    await show(30, 30);
    expect(find.text('INSTALLATIONS'), findsNothing);
    expect(find.text('CARRIERS'), findsNothing);
    final squadron = tester.getTopLeft(find.text('SQUADRON CARRIERS')).dy;
    expect(squadron, greaterThan(tester.getTopLeft(find.text('Port 9')).dy));
    expect(
      squadron,
      lessThan(tester.getTopLeft(find.text('FLEET CARRIERS')).dy),
    );
    final scrolls = find.descendant(
      of: find.byType(InstallationsPanel),
      matching: find.byType(Scrollable),
    );
    final positions = tester
        .stateList<ScrollableState>(scrolls)
        .map((s) => s.position)
        .toList();
    expect(positions.length, 1);
    expect(positions.every((p) => p.maxScrollExtent > 0), isTrue);
    await tester.drag(scrolls.last, const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(positions.last.pixels, greaterThan(0));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('facility brackets leave one clear stroke inside the hit area', (
    tester,
  ) async {
    await tester.pumpWidget(_panel(stations: [_stations[2]]));
    await tester.pumpAndSettle();
    final marker = find.byType(FacilityMarker);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(marker));
    addTearDown(mouse.removePointer);
    await tester.pumpAndSettle();
    final frame = find.descendant(
      of: marker,
      matching: find.byWidgetPredicate(
        (w) => w is CustomPaint && w.foregroundPainter is BodyBrackets,
      ),
    );
    final span = tester.getSize(frame).width;
    expect(
      span,
      closeTo(
        FacilityMarker.iconSize + 4 * BodyBrackets.strokeWidth(span),
        .01,
      ),
    );
    expect(
      tester.getCenter(frame),
      offsetMoreOrLessEquals(tester.getCenter(marker)),
    );
    expect(tester.getSize(marker).width, FacilityMarker.extent);
    final box = tester.renderObject<RenderBox>(marker);
    final fit = tester.renderObject(
      find.ancestor(of: marker, matching: find.byType(FittedBox)).first,
    );
    expect(box.getTransformTo(fit).entry(1, 1), .5);
    expect(box.getTransformTo(fit).entry(0, 0), .5);
  });

  testWidgets(
    'facilities travel beyond the connector fade as the Orrery opens',
    (tester) async {
      final site = ConstructionDepot(
        marketId: 55,
        updated: DateTime.utc(2026),
        plan: const FacilityData(type: 'Outpost', parentId: 0),
      );
      final outpost = _station(9, 'Base', {
        'station_type': 'Outpost',
        'parent_body_id': 0,
      });
      await tester.pumpWidget(_panel(stations: [outpost], sites: [site]));
      await tester.pumpAndSettle();
      final markers = find.byType(FacilityMarker);
      expect(markers, findsNWidgets(2));
      final frame = paints
        ..rect(
          rect: const Rect.fromLTRB(5.5, 5.5, 22.5, 22.5),
          strokeWidth: 1,
          color: FacilityMarker.lineColor,
          style: PaintingStyle.stroke,
        );
      expect(find.byKey(const ValueKey('orbit-station-9')), frame);
      expect(find.byKey(const ValueKey('orbit-site-55')), isNot(frame));
      await tester.tap(find.byIcon(Icons.blur_circular));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(markers, findsNWidgets(2));
      for (final marker in tester.elementList(markers)) {
        final fade = marker.findAncestorWidgetOfExactType<Opacity>()!;
        expect(fade.opacity, greaterThan(.99));
      }
      await tester.pump(const Duration(milliseconds: 50));
      expect(markers, findsNWidgets(2));
      expect(find.text('Base'), findsOneWidget);
      await tester.pumpAndSettle();
    },
  );

  testWidgets('list entries without a position only open details', (
    tester,
  ) async {
    await tester.pumpWidget(
      _panel(
        stations: [
          _station(7, 'Relay', {'station_type': 'Installation'}),
          _station(8, 'Village', {
            'station_type': 'OnFootSettlement',
            'parent_body_id': 1,
            'latitude': 45,
          }),
        ],
        bodies: const [
          SystemBody(
            id: 1,
            name: 'Test 1',
            kind: BodyKind.planet,
            radiusKm: 6000,
            landable: true,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    for (final name in ['Relay', 'Village']) {
      final row = find.descendant(
        of: find.byType(InstallationsPanel),
        matching: find.text(name),
      );
      await tester.tap(row);
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.byKey(const ValueKey('orbit-body-details')), findsOneWidget);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.blur_circular), findsOneWidget);
      expect(find.byType(GalaxyNavigation), findsNothing);
    }
  });

  testWidgets('body menus focus in both views, delete is in details', (
    tester,
  ) async {
    const planet = SystemBody(
      id: 1,
      name: 'Test 1',
      kind: BodyKind.planet,
      radiusKm: 6000,
      edsmOnly: true,
      edsmOnlyId: 99,
    );
    await tester.pumpWidget(
      _panel(address: 123, bodies: const [_star, planet], stations: []),
    );
    await tester.pumpAndSettle();
    Future<void> click(String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await tester.longPress(find.byKey(const ValueKey('orbit-body-star-0')));
    await tester.pumpAndSettle();
    expect(find.text('Add Bookmark'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('orbit-body-planet-1')),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Delete'), findsNothing);
    expect(find.text('Edit'), findsNothing);
    await click('Focus in Orrery');
    final canvas = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is OrreryScene,
    );
    final scene = tester.widget<CustomPaint>(canvas).painter! as OrreryScene;
    final center = tester.getTopLeft(canvas) + scene.view.center;
    await tester.longPressAt(center);
    await tester.pumpAndSettle();
    expect(find.text('Focus in Orrery'), findsOneWidget);
    expect(find.text('Add Bookmark'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.tapAt(
      center,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Focus in Orrery'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('orbit-body-details')), findsNothing);
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Delete'));
    await click('Delete');
    expect(find.text('Delete body'), findsOneWidget);
    await click('Cancel');
  });

  testWidgets('facility menus share actions across the list and map', (
    tester,
  ) async {
    await tester.pumpWidget(
      _panel(
        address: 123,
        sites: [
          ConstructionDepot(
            marketId: 55,
            updated: DateTime.utc(2026),
            station: 'Orbital Construction Site: Delta',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    Future<void> rightClick(Finder target) async {
      await tester.tap(
        target,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('orbit-body-details')), findsNothing);
      expect(find.text('Add Bookmark'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    }

    await rightClick(find.text('Tower'));
    expect(find.text('Focus in Orrery'), findsNothing);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete station'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Delta'));
    await tester.pumpAndSettle();
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Rename'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await rightClick(find.text('Enterprise'));
    expect(find.text('Focus in Orrery'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await rightClick(find.byKey(const ValueKey('orbit-station-123456789')));
    expect(find.text('Rename'), findsOneWidget);
    await tester.tap(find.text('Focus in Orrery'));
    await tester.pumpAndSettle();
    await rightClick(find.byKey(const ValueKey(('orrery', 123456789))));
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    expect(find.text('Rename station'), findsOneWidget);
    expect(find.byKey(const ValueKey('orbit-body-details')), findsNothing);
  });

  for (final source in ['diagram', 'list', 'settlement']) {
    testWidgets(
      'double click from $source faces the facility without opening details',
      (tester) async {
        const planet = SystemBody(
          id: 1,
          name: 'Test 1',
          kind: BodyKind.planet,
          radiusKm: 6000,
          landable: true,
          rotationPeriodDays: 2,
          axialTilt: 24,
        );
        final surface = source == 'settlement';
        await tester.pumpWidget(
          _panel(
            bodies: const [planet],
            stations: [
              _station(7, 'Base', {
                'station_type': surface ? 'OnFootSettlement' : 'Installation',
                'parent_body_id': 1,
                if (surface) ...{'latitude': -53, 'longitude': 137},
              }),
              _station(8, 'Alpha', {
                'station_type': 'Orbis',
                'parent_body_id': 1,
              }),
            ],
          ),
        );
        await tester.pumpAndSettle();
        final target = source == 'diagram'
            ? find.byKey(const ValueKey('orbit-station-7'))
            : find.text('Base');
        final details = find.byKey(const ValueKey('orbit-body-details'));
        await tester.tap(target);
        await tester.pump(const Duration(milliseconds: 80));
        expect(
          tester
              .widget<InstallationsPanel>(find.byType(InstallationsPanel))
              .selected
              ?.marketId,
          7,
        );
        expect(details, findsNothing);
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(details, findsNothing);
        expect(
          tester
              .widget<InstallationsPanel>(find.byType(InstallationsPanel))
              .selected,
          isNull,
        );
        final scene =
            tester
                    .widget<CustomPaint>(
                      find.byWidgetPredicate(
                        (w) => w is CustomPaint && w.painter is OrreryScene,
                      ),
                    )
                    .painter!
                as OrreryScene;
        final marker = scene.facilityMarkers.singleWhere(
          (s) => s.marker.marketId == 7,
        );
        expect((marker.rect.center - scene.view.center).distance, lessThan(1));
        final planetCenter = scene.view.project((x: 0, y: 0, z: 0))!;
        if (surface) {
          expect((marker.rect.center - planetCenter).distance, lessThan(1));
        } else {
          expect((marker.rect.center - planetCenter).distance, greaterThan(10));
          final normal = scene.positions.keys.single.equator.normal;
          final view = scene.view;
          final eye = view.frustum.eye;
          final focus = view.focus;
          final pitch = math.asin(
            ((eye.x - focus.x) * normal.x +
                        (eye.y - focus.y) * normal.y +
                        (eye.z - focus.z) * normal.z)
                    .abs() /
                view.distance,
          );
          expect(pitch, closeTo(math.pi / 12, 1e-6));
        }
      },
    );
  }

  testWidgets('Orrery resolves one clickable orbit for orbital facilities', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final planet = SystemBody(
      id: 1,
      name: 'Test A 1',
      kind: BodyKind.planet,
      radiusKm: 6200,
      parents: const [BodyParent('Star', 0)],
      semiMajorAxisAu: 1,
      orbitalInclination: 0,
      argumentOfPeriapsis: 0,
      ascendingNode: 0,
      eccentricity: 0,
      meanAnomaly: 0,
      anomalyEpoch: DateTime.utc(2026),
      orbitalPeriodDays: 365,
    );
    await tester.pumpWidget(
      _panel(
        bodies: [_star, planet],
        stations: [
          _stations.first, // Unknown parent.
          for (final (id, type) in [
            (2, 'Orbis'),
            (3, 'Installation'),
            (4, 'CraterPort'),
          ])
            _station(id, 'Port $id', {
              'station_type': type,
              'parent_body_id': 1,
            }),
        ],
        sites: [
          ConstructionDepot(
            marketId: 5,
            updated: DateTime.utc(2026),
            plan: const FacilityData(type: 'Outpost', parentId: 1),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    Future<void> doubleClick(Offset p) async {
      await tester.tapAt(p);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(p);
      await tester.pumpAndSettle();
    }

    await doubleClick(
      tester.getCenter(find.byKey(const ValueKey('orbit-body-planet-1'))),
    );
    final markers = find.byType(FacilityMarker);
    await tester.tap(find.byTooltip('View from above'));
    await tester.pumpAndSettle();
    final canvas = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is OrreryScene,
    );
    OrreryScene scene() =>
        tester.widget<CustomPaint>(canvas).painter! as OrreryScene;
    final center = tester.getTopLeft(canvas) + scene().view.center;
    final radius = scene().view.size.shortestSide / 4;
    final glyph = find.descendant(
      of: find.byKey(const ValueKey('orbit-station-2')),
      matching: find.byType(StationGlyph),
    );
    double glyphWidth() =>
        (tester.getTopRight(glyph) - tester.getTopLeft(glyph)).distance;
    expect(glyphWidth(), closeTo(radius * .7 * .33, .01));
    await doubleClick(center);
    expect(markers, findsNothing);
    await doubleClick(center);
    expect(
      tester.widgetList<FacilityMarker>(markers).map((w) => w.marketId),
      unorderedEquals([2, 3, 5]),
    );
    final offsets = [
      for (var i = 0; i < 3; i++) tester.getCenter(markers.at(i)) - center,
    ];
    for (final p in offsets) {
      expect(p.distance, closeTo(offsets.first.distance, .01));
      expect(
        p.distance,
        greaterThan(scene().view.size.shortestSide / 4 + FacilityMarker.extent),
      );
    }
    expect(offsets.reduce((a, b) => a + b).distance, lessThan(.01));

    final camera = tester
        .widget<GalaxyNavigation>(find.byType(GalaxyNavigation))
        .camera;
    final closeUpWidth = glyphWidth();
    camera.zoom(1.5, scene().view.size);
    await tester.pumpAndSettle();
    expect(glyphWidth(), lessThan(closeUpWidth));
    camera.zoom(1 / 1.5, scene().view.size);
    await tester.pumpAndSettle();
    expect(glyphWidth(), closeTo(closeUpWidth, .01));

    // Follow the moving orbit so the same marker straddles the limb
    // at the test tilt regardless of the wall clock.
    final phase = OrreryScene.facilityPhase(planet, scene().facilityTime);
    camera.rotate(phase, -math.pi / 2);
    await tester.pumpAndSettle();
    expect(markers, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      expect(tester.getCenter(markers.at(i)).dy, closeTo(center.dy, .01));
    }
    // At this tilt the upper left of the far marker has emerged, but
    // the centre is still behind the planet.
    camera.rotate(0, .62);
    await tester.pumpAndSettle();
    final slot = scene().facilityMarkers.singleWhere((m) => m.clip != null);
    final visible = slot.rect.topLeft + slot.rect.size.center(Offset.zero) * .5;
    expect(scene().overFacility(visible), isTrue);
    expect(scene().pick(visible), isNull);
    expect(scene().overFacility(slot.rect.center), isFalse);
    expect(scene().pick(slot.rect.center)?.node.body.id, 1);
    camera.lookDown(animate: false);
    await tester.pumpAndSettle();
    final starport = find.byKey(const ValueKey('orbit-station-2'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(starport));
    addTearDown(mouse.removePointer);
    await tester.pumpAndSettle();
    InstallationsPanel list() =>
        tester.widget<InstallationsPanel>(find.byType(InstallationsPanel));
    expect(list().hovered, 2);
    await tester.tap(starport);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(list().selected?.marketId, 2);
    expect(scene().selected, isNull);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    camera.zoom(10, scene().view.size);
    await tester.pumpAndSettle();
    expect(markers, findsNothing);
    expect(list().hovered, isNull);
  });

  testWidgets(
    'surface ports and settlements follow the visible rotating disc',
    (tester) async {
      const planet = SystemBody(
        id: 1,
        name: 'Test 1',
        kind: BodyKind.planet,
        radiusKm: 6000,
        rotationPeriodDays: 1,
        landable: true,
      );
      SystemStation ground(int id, int lat, int? lon) =>
          _station(id, 'Base $id', {
            'station_type': id == 1 ? 'CraterPort' : 'OnFootSettlement',
            'parent_body_id': 1,
            'latitude': lat,
            'longitude': lon,
            'pads_large': id == 2 ? 1 : 0,
          });
      await tester.pumpWidget(
        _panel(
          bodies: const [planet],
          stations: [
            ground(1, 0, 0),
            ground(2, 20, -25),
            ground(3, -20, 25),
            ground(4, 0, 180),
            ground(5, 0, null),
            ground(6, 0, 80), // Beyond the tangent at four radii.
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FacilityMarker), findsNothing);
      await tester.tap(find.byIcon(Icons.blur_circular));
      await tester.pumpAndSettle();
      final canvas = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is OrreryScene,
      );
      OrreryScene scene() =>
          tester.widget<CustomPaint>(canvas).painter! as OrreryScene;
      final camera = tester
          .widget<GalaxyNavigation>(find.byType(GalaxyNavigation))
          .camera;
      camera.rotate(-camera.pose.azimuth, -camera.elevation);
      camera.zoom(24000 / camera.distance, scene().view.size);
      await tester.pumpAndSettle();
      final clock = scene().surfaceClock!;
      // A one-day spin brings the prime meridian to the camera at this time.
      final facingPrimeMeridian = DateTime.utc(2026, 1, 1, 18, 23, 38);
      clock.value = facingPrimeMeridian;
      await tester.pump();
      Finder marker(int id) => find.byKey(ValueKey('surface-station-$id'));
      StationGlyph glyph(int id) => tester.widget<StationGlyph>(
        find.descendant(of: marker(id), matching: find.byType(StationGlyph)),
      );
      final center = tester.getTopLeft(canvas) + scene().view.center;
      expect(find.byType(FacilityMarker), findsNWidgets(3));
      expect((tester.getCenter(marker(1)) - center).distance, lessThan(.01));
      expect(tester.getCenter(marker(2)).dx, lessThan(center.dx));
      expect(tester.getCenter(marker(2)).dy, lessThan(center.dy));
      expect(tester.getCenter(marker(3)).dx, greaterThan(center.dx));
      expect(tester.getCenter(marker(3)).dy, greaterThan(center.dy));
      expect(glyph(1).size, greaterThan(glyph(2).size));
      expect(glyph(1).tint, EdnaTheme.orange);
      for (final (id, icon) in [
        (2, IcarusIcons.planetaryPort),
        (3, IcarusIcons.settlement),
      ]) {
        expect(
          find.descendant(of: marker(id), matching: find.byIcon(icon)),
          findsOneWidget,
        );
        expect(glyph(id).tint, const Color(0xff74e4e6));
      }
      clock.value = facingPrimeMeridian.add(const Duration(hours: 12));
      await tester.pump();
      expect(find.byType(FacilityMarker), findsOneWidget);
      expect((tester.getCenter(marker(4)) - center).distance, lessThan(.01));
      await tester.tap(marker(4));
      await tester.pump();
      final list = tester.widget<InstallationsPanel>(
        find.byType(InstallationsPanel),
      );
      expect(list.selected?.marketId, 4);
      expect(scene().selected, isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a full height list occupies its own column in both map modes', (
    tester,
  ) async {
    await tester.pumpWidget(_panel());
    await tester.pumpAndSettle();
    final list = find.byType(InstallationsPanel);
    final rect = tester.getRect(list);
    expect(rect.right, 800);
    expect(rect.height, 600);
    expect(tester.getRect(find.byType(SystemOrbits)).right, rect.left);
    for (final size in ['S', 'M', 'L']) {
      expect(find.text(size), findsNothing);
    }
    for (final (first, second) in [
      ('Enterprise', 'Base'),
      ('Base', 'Zenith'),
      ('Zenith', 'Tower'),
    ]) {
      expect(
        tester.getCenter(find.text(first)).dy,
        lessThan(tester.getCenter(find.text(second)).dy),
      );
    }
    await tester.tap(find.byIcon(Icons.blur_circular));
    await tester.pumpAndSettle();
    final canvas = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is OrreryScene,
    );
    final scene = tester.widget<CustomPaint>(canvas).painter! as OrreryScene;
    expect(scene.positions.keys.map((node) => node.body), [_star]);
    expect(tester.getRect(list), rect);
    await tester.tap(find.text('Base'));
    await tester.pumpAndSettle();
    expect(find.text('A 5'), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const ValueKey('orbit-body-details'))).right,
      rect.left,
    );
    await tester.pumpWidget(_panel(stations: const []));
    await tester.pumpAndSettle();
    expect(list, findsNothing);
    expect(find.text('A 5'), findsNothing);
    expect(tester.getRect(find.byType(SystemOrbits)).right, 800);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the list fits its contents and keeps settlements together', (
    tester,
  ) async {
    final list = find.byType(InstallationsPanel);
    await tester.pumpWidget(_panel(stations: [_stations[1]]));
    await tester.pumpAndSettle();
    final compact = tester.getSize(list).width;
    await tester.pumpWidget(
      _panel(
        stations: [
          _station(1, 'Alpha', {
            'station_type': 'OnFootSettlement',
            'pads_small': 1,
          }),
          _station(2, 'Beta', {
            'station_type': 'OnFootSettlement',
            'pads_large': 1,
          }),
          _station(3, 'Gamma', {
            'station_type': 'OnFootSettlement',
            'pads_medium': 1,
          }),
          _station(
            4,
            'Long installation name that must wrap across several lines',
            {'station_type': 'Outpost'},
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final wide = tester.getSize(list).width;
    expect(wide, greaterThan(compact));
    expect(wide, lessThanOrEqualTo(800 * .38));
    expect(find.text('SETTLEMENTS'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Beta')).dy,
      lessThan(tester.getCenter(find.text('Gamma')).dy),
    );
    expect(
      tester.getCenter(find.text('Gamma')).dy,
      lessThan(tester.getCenter(find.text('Alpha')).dy),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'show only present pads, station services and the next strongest economy',
    (tester) async {
      await tester.pumpWidget(
        _panel(
          stations: [
            _station(1, 'Ian Bell Institute', {
              'station_type': 'CraterPort',
              'distance_ls': 324.78,
              'pads_small': 0,
              'pads_medium': 2,
              'pads_large': 0,
              'services': ['refuel'],
              'economy': r'$economy_Industrial;',
              'economy_label': 'Industrial',
              'economies': [
                {'Name': 'Agriculture', 'Proportion': 0.4},
                {
                  'Name': r'$economy_Industrial;',
                  'Name_Localised': 'Industrial',
                  'Proportion': 3.5,
                },
                {
                  'Name': r'$economy_Extraction;',
                  'Name_Localised': 'Extraction',
                  'Proportion': 1.2,
                },
              ],
            }),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ian Bell Institute'));
      await tester.pumpAndSettle();
      expect(find.text('Small'), findsNothing);
      expect(find.text('Medium'), findsOneWidget);
      final rows = tester.widgetList<DetailRow>(find.byType(DetailRow));
      expect(rows.any((r) => r.label == 'Large'), isFalse);
      expect(rows.singleWhere((r) => r.label == 'Subtype').value, 'Large');
      expect(find.text('STATION SERVICES'), findsOneWidget);
      expect(find.text('Secondary economy'), findsOneWidget);
      expect(find.text('Extraction'), findsOneWidget);
      expect(find.text('Industrial'), findsOneWidget);
      expect(find.text('350%'), findsNothing);
      expect(find.text('325 ls'), findsOneWidget);
      expect(find.text('120%'), findsNothing);
      expect(find.text('40%'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'do not pick an arbitrary secondary economy for a tie or missing weights',
    () {
      String? secondary(List<num> weights) => _station(1, 'Port', {
        'economy': 'Primary',
        'economies': [
          for (final (i, weight) in weights.indexed)
            {'Name': 'Other $i', 'Proportion': weight},
        ],
      }).secondaryEconomy;
      expect(secondary([]), isNull);
      expect(secondary([0]), isNull);
      expect(secondary([0.05]), 'Other 0');
      expect(secondary([0.05, 0.05]), isNull);
      expect(secondary([0.05, 0.05, 0.2]), 'Other 2');
    },
  );

  testWidgets(
    'details update the body name without disclosing raw IDs, inference or stale state',
    (tester) async {
      final details = find.byKey(const ValueKey('orbit-body-details'));
      await tester.pumpWidget(_panel(star: false));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enterprise'));
      await tester.pumpAndSettle();
      expect(details, findsOneWidget);
      expect(find.text('Orbis'), findsOneWidget);
      expect(find.text('Parent body'), findsNothing);
      await tester.pumpWidget(_panel());
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: details, matching: find.text('A')),
        findsOneWidget,
      );
      for (final text in [
        'Station state',
        'ADMINISTRATION',
        'Construction',
        'Placement',
        'Market ID',
        '123456789',
        'Station body ID',
        '42',
        'Search Inara',
        'Schematic position',
      ]) {
        expect(find.textContaining(text), findsNothing);
      }
      await tester.tap(find.text('Zenith'));
      await tester.pumpAndSettle();
      expect(find.text('Outpost'), findsOneWidget);
      expect(find.text('Parent body'), findsNothing);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(details, findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
