import 'dart:convert' show jsonDecode;
import 'dart:io' show File;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/mining/mining_tracker.dart';
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/network/state_sections.dart' show StateSections;
import 'package:edna/pilot_activity.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/status/system_map_page.dart' show SystemMapView;
import 'package:edna/system_map/system_body.dart' show SystemMap;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../mock_preferences.dart';

void main() {
  setUpAll(PlayerJournal.new);

  setUp(() async {
    mockPreferences();
    await EdnaAppSettings().initialize();
    SessionStorage();
  });

  tearDown(() => StateSections.instance.applyAll(null));

  Future<void> show(
    final WidgetTester tester,
    final PilotActivity activity, {
    final String system = 'Sol',
  }) async {
    EdnaAppSettings().pilotActivity = activity;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SystemMapView(
            key: ValueKey(system),
            map: SystemMap(name: system),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('mining shows its lists over the map, other activities none', (
    tester,
  ) async {
    await show(tester, PilotActivity.mining);
    expect(find.textContaining('Launch a prospector limpet'), findsOneWidget);
    expect(find.byKey(const ValueKey('mining-res')), findsOneWidget);
    expect(find.byKey(const ValueKey('mining-refined')), findsNothing);

    final tracker = MiningTracker()
      ..apply({
        'timestamp': '2030-01-01T10:00:00Z',
        'event': 'ProspectedAsteroid',
        'Materials': [
          {'Name': 'Platinum', 'Proportion': 33.3},
        ],
        'Content': r'$AsteroidMaterialContent_High;',
        'Remaining': 100.0,
      })
      ..apply({
        'timestamp': '2030-01-01T10:20:00Z',
        'event': 'MiningRefined',
        'Type': 'Platinum',
      });
    StateSections.instance.applyAll({'mining': tracker.session.toJson()});
    await show(tester, PilotActivity.mining, system: 'Leesti');
    expect(find.textContaining('Launch a prospector limpet'), findsNothing);
    expect(find.text('33.3 %'), findsOneWidget);
    expect(find.byKey(const ValueKey('mining-refined')), findsOneWidget);

    // A tap highlights the material on this device.
    await tester.tap(find.byIcon(Icons.star_border));
    await tester.pump();
    expect(EdnaAppSettings().miningHighlights, {'Platinum'});
    expect(find.byIcon(Icons.star), findsOneWidget);

    await show(tester, PilotActivity.cruising, system: 'Leesti');
    expect(find.byKey(const ValueKey('mining-prospect')), findsNothing);
    expect(find.byKey(const ValueKey('mining-filters')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('hunting lists what I.N.T.R.A. recommends, asked once', (
    tester,
  ) async {
    final remote = RemoteData.instance;
    final previous = remote.remote;
    addTearDown(() => remote.remote = previous);
    final answer = jsonDecode(
      File('test/intra/intra_answer.json').readAsStringSync(),
    );
    var asked = 0;
    remote.remote = (final kind, _) async {
      expect(kind, DataKind.intraSearch);
      asked++;
      return answer;
    };
    // The cache of the answers is a file: it needs real time.
    Future<void> settle() async {
      final list = find.text('1.  Shop: 16 Cygni');
      for (var i = 0; i < 10 || (i < 200 && list.evaluate().isEmpty); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await show(tester, PilotActivity.hunting);
    await settle();
    expect(find.text('1.  Shop: 16 Cygni'), findsOneWidget);
    expect(find.text('Arena: Uluri'), findsOneWidget);
    expect(find.byKey(const ValueKey('intra-filters')), findsOneWidget);

    await show(tester, PilotActivity.hunting, system: 'Uluri');
    await settle();
    expect(find.text('1.  Shop: 16 Cygni'), findsOneWidget);
    expect(asked, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
