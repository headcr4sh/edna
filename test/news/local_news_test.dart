import 'dart:convert';
import 'dart:io';

import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/news/local_news.dart';
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/local_news_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

List<Map<String, dynamic>> events(final String name) => [
  for (final f
      in Directory(
          'test/player_journal/testdata/events/$name',
        ).listSync().whereType<File>().toList()
        ..sort((a, b) => a.path.compareTo(b.path)))
    for (final l in f.readAsLinesSync())
      if (l.trim().startsWith('{')) jsonDecode(l) as Map<String, dynamic>,
];

void main() {
  tearDown(() => TrLocale.language = null);

  group('LocalNewsTracker', () {
    test('a recorded jump gives the factions and their states', () {
      final t = LocalNewsTracker();
      final jumps = events('FSDJump');
      for (final j in jumps) {
        t.apply(j);
      }
      final b = t.state.current!;
      expect(b.system, 'Omega Sector VE-Q b5-15');
      expect(b.systemFaction, 'Omega Mining Corporation');
      expect(b.factions, hasLength(3));
      final mining = b.factions[1];
      expect(mining.influence, closeTo(0.762, 1e-9));
      expect(mining.active, ['Investment']);
      expect(mining.recovering, contains('PirateAttack'));
      expect(b.population, 15000);
      expect(b.security, 'Medium Security');
      expect(t.state.history.single.system, 'Wu Guinagi');
    });

    test('the base of an operation has the name the player sees', () {
      final t = LocalNewsTracker()
        ..apply({
          'timestamp': '2026-12-21T22:51:13Z',
          'event': 'Docked',
          'StarSystem': 'Benapus',
          'StationName': r'$Operations_Runner_Name:#index=1;',
          'StationName_Localised': 'Frontline Runner',
          'StationFaction': {
            'Name': r'$faction_FrontlineSolutions;',
            'Name_Localised': 'Frontline Solutions',
          },
        });
      expect(t.state.current!.station, 'Frontline Runner');
      expect(t.state.current!.stationFaction, 'Frontline Solutions');
    });

    test('docking adds the station, undocking removes it again', () {
      final t = LocalNewsTracker();
      for (final e in [...events('FSDJump'), events('Docked').last]) {
        t.apply(e);
      }
      final b = t.state.current!;
      expect(b.station, 'Omega Mining Operation');
      expect(b.stationFaction, 'Omega Mining Corporation');
      expect(b.stationFactionState, 'Investment');
      expect(b.stationServices, contains('TechBroker'));
      expect(b.stationEconomy, 'Extraction');
      expect(
        t.apply({'event': 'Undocked', 'timestamp': '2026-01-01T00:00:00Z'}),
        isTrue,
      );
      expect(t.state.current!.station, isNull);
      expect(
        t.apply({'event': 'Undocked', 'timestamp': '2026-01-01T00:00:00Z'}),
        isFalse,
      );
    });

    test('conflicts, Location after restart, history limit', () {
      final t = LocalNewsTracker();
      t.apply({
        'event': 'FSDJump',
        'timestamp': '2026-01-01T00:00:00Z',
        'StarSystem': 'A',
        'Conflicts': [
          {
            'WarType': 'war',
            'Status': 'active',
            'Faction1': {'Name': 'X', 'Stake': 'S1', 'WonDays': 2},
            'Faction2': {'Name': 'Y', 'Stake': '', 'WonDays': 1},
          },
        ],
      });
      expect(t.state.current!.conflicts.single.won1, 2);
      // The same system again after a game restart: no history entry.
      t.apply({
        'event': 'Location',
        'timestamp': '2026-01-01T01:00:00Z',
        'StarSystem': 'A',
      });
      expect(t.state.history, isEmpty);
      for (var i = 0; i < 40; i++) {
        t.apply({
          'event': 'FSDJump',
          'timestamp': '2026-01-02T00:00:00Z',
          'StarSystem': 'S$i',
        });
      }
      expect(t.state.history, hasLength(LocalNewsTracker.maxHistory));
      expect(t.state.history.first.system, 'S38');
      expect(t.apply({'event': 'Scan'}), isFalse);
    });
  });

  test('readable states', () {
    expect(readableState('CivilWar'), 'Civil War');
    expect(readableState('Boom'), 'Boom');
  });

  test('localNews section round trip; old servers send none', () {
    final t = LocalNewsTracker();
    for (final e in [...events('FSDJump'), events('Docked').last]) {
      t.apply(e);
    }
    final storage = SessionStorage();
    final message = GameStateMessage(
      loading: false,
      running: true,
      status: Status.fromServer(online: true, flags: 0, flags2: 0, guiFocus: 0),
      journal: const {},
      sections: {'localNews': t.state.toJson()},
    );
    StateSections.instance.applyAll(
      GameStateMessage.tryDecode(message.encode())!.sections,
    );
    expect(storage.localNews.current!.station, 'Omega Mining Operation');
    expect(storage.localNews.current!.factions, hasLength(3));
    expect(storage.localNews.history, hasLength(1));
    StateSections.instance.applyAll(null);
    expect(storage.localNews.isEmpty, isTrue);
  });

  testWidgets('the page shows station, system, factions and history', (
    tester,
  ) async {
    final t = LocalNewsTracker();
    for (final e in [...events('FSDJump'), events('Docked').last]) {
      t.apply(e);
    }
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LocalNewsView(state: t.state)),
      ),
    );
    expect(find.byKey(const ValueKey('local-station')), findsOneWidget);
    expect(find.text('OMEGA MINING OPERATION'), findsOneWidget);
    expect(find.byKey(const ValueKey('faction-Workers Union')), findsOneWidget);
    expect(find.text('76.2 %'), findsOneWidget);
    expect(find.text('Wu Guinagi'), findsOneWidget);
    TrLocale.language = 'de';
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LocalNewsView(state: t.state)),
      ),
    );
    expect(find.text('Kontrolliert von'), findsWidgets);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LocalNewsView(state: LocalNewsState())),
      ),
    );
    expect(
      find.textContaining('Noch keine lokalen Nachrichten'),
      findsOneWidget,
    );
  });
}
