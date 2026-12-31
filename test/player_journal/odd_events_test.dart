import 'dart:convert';
import 'dart:io';

import 'package:edna/app_settings.dart';
import 'package:edna/edsm/edsm_account.dart';
import 'package:edna/edsm/edsm_journal_upload.dart';
import 'package:edna/frontier/capi.dart';
import 'package:edna/frontier/capi_service.dart';
import 'package:edna/inara/inara.dart' show InaraJournal;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session/game_watch.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import '../mock_preferences.dart';

/// Fields of the journal with a value of each odd kind.
const _fields = [
  'Name',
  'StarSystem',
  'SystemAddress',
  'StarPos',
  'MarketID',
  'StationName',
  'Faction',
  'Reward',
  'Rewards',
  'Factions',
  'Amount',
  'Count',
  'Type',
  'Inventory',
  'Ships',
  'Members',
  'Ranks',
  'Progress',
  'Missions',
  'Active',
  'Complete',
  'Failed',
  'MissionID',
  'Expiry',
  'Commodity',
  'Cargo',
  'Message',
  'From',
  'Channel',
  'Body',
  'BodyID',
  'Bodies',
  'Signals',
  'Materials',
  'Items',
  'Combat',
  'Trade',
  'Explore',
  'Empire',
  'Federation',
  'CrimeType',
  'Fine',
  'Bounty',
  'Victim',
  'TotalReward',
  'Ship',
  'ShipID',
  'Credits',
  'Loan',
  'FID',
  'Docked',
  'Taxi',
  'Multicrew',
  'CurrentGoals',
  'Statistics',
  'Bank_Account',
  'Modules',
  'Parents',
  'Rings',
  'Composition',
  'Passengers',
  'Engineers',
  'Powers',
  'SystemFaction',
  'Conflicts',
  'Route',
];

const _odd = <Object?>[
  null,
  7,
  -1.5,
  'text',
  true,
  <Object?>[],
  <String, Object?>{},
  <Object?>[
    1,
    'a',
    null,
    <String, Object?>{'Name': 3},
  ],
  <String, Object?>{'Name': <Object?>[]},
];

/// Every catalogued event with every odd value in all [_fields].
Iterable<PlayerJournalEventRecord> _oddRecords() sync* {
  for (final odd in _odd) {
    for (final d in journalEventCatalogue) {
      yield PlayerJournalEventRecord.fromJson({
        'timestamp': DateTime.now().toUtc().toIso8601String(),
        'event': d.name,
        for (final f in _fields) f: odd,
      });
    }
  }
}

void main() {
  test(
    'Inara, the EDSM upload and CAPI take odd events in their stride',
    () async {
      mockPreferences(<String, Object>{});
      final settings = await EdnaAppSettings().initialize();
      settings.edsmApiKey = 'key';
      settings.edsmSendData = true;
      http.Client client() => MockClient((_) async => http.Response('{}', 200));
      final session = SessionStorage()..clear();
      final account = EdsmAccount(client: client)..start(session, settings);
      final upload = EdsmJournalUpload(
        client: client,
        settings: settings,
        account: account,
        interval: const Duration(hours: 1),
      );
      final capi = CapiService(
        session: session,
        api: CompanionApi(client: client, token: () async => null),
      );
      final inara = InaraJournal();
      final failures = <String>[];
      for (final record in _oddRecords()) {
        for (final (name, take) in [
          ('Inara', () => inara.eventsOf(record)),
          ('EDSM', () => upload.onEvent(record)),
          ('CAPI', () => capi.onEvent(record)),
        ]) {
          try {
            take();
          } on Object catch (e) {
            failures.add('$name ${record.event}: $e');
          }
        }
      }
      capi.stop();
      upload.stop();
      account.stop();
      session.clear();
      expect(failures.toSet(), isEmpty);
    },
  );

  test('known events with fields of any odd shape break nothing', () async {
    final reports = <String>[];
    final original = PlayerJournalEventRecord.reportProblem;
    PlayerJournalEventRecord.reportProblem = reports.add;
    PlayerJournalEventRecord.resetReports();
    GameWatch.processCheck = () async => true;
    GameWatch.statusStale = () => false;
    final dir = Directory.systemTemp.createTempSync('edna-odd-');
    final session = SessionStorage();
    try {
      final log = File(p.join(dir.path, 'Journal.2030-01-01T000000.01.log'));
      final lines = StringBuffer();
      var i = 0;
      for (final odd in _odd) {
        for (final d in journalEventCatalogue) {
          if (d.name == 'Shutdown' || d.name == 'Continued') continue;
          lines.writeln(
            jsonEncode({
              'timestamp':
                  '2030-01-01T00:00:${(i++ % 60).toString().padLeft(2, '0')}Z',
              'event': d.name,
              for (final f in _fields) f: odd,
            }),
          );
        }
      }
      // An unknown event, garbage, a line without an event: all dropped.
      lines
        ..writeln('{"timestamp":"2030-01-01T00:01:00Z","event":"NewInV9"}')
        ..writeln('{"timestamp":"2030-01-01T00:01:00Z","event":"NewInV9"}')
        ..writeln('{"timestamp":"2030-01-01T00:01:00Z","eve')
        ..writeln('not json at all')
        ..writeln('[1,2,3]')
        ..writeln('{"timestamp":"2030-01-01T00:01:00Z"}')
        ..writeln(
          '{"timestamp":"2030-01-01T00:02:00Z","event":"Commander",'
          '"FID":"F1","Name":"Jameson"}',
        );
      log.writeAsStringSync(lines.toString());

      final source = LocalPlayerJournalEventRecordSource(
        dir,
        pollInterval: const Duration(milliseconds: 20),
        readCompanionFiles: false,
      );
      final seen = <String>[];
      final watch = source.stream().listen((r) => seen.add(r.event));
      session.listenTo(source);
      for (var t = 0; t < 400 && session.commander?.name != 'Jameson'; t++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      // The session went on to the end of the log.
      expect(session.commander?.name, 'Jameson');
      // Unknown events never reach anyone.
      expect(seen, isNot(contains('NewInV9')));
      expect(seen, isNot(contains('Unknown')));
      // Each problem told once, not once a line.
      expect(reports.where((r) => r.contains('NewInV9')), hasLength(1));
      expect(reports.where((r) => r.contains('malformed')), hasLength(1));
      final broken = reports.where((r) => r.contains('into the session'));
      expect(broken, isEmpty, reason: broken.join('\n\n'));
      // Done reading before the directory goes.
      await watch.cancel();
      source.close();
    } finally {
      PlayerJournalEventRecord.reportProblem = original;
      PlayerJournalEventRecord.resetReports();
      session.clear();
      dir.deleteSync(recursive: true);
    }
  });
}
