import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/cargo/cargo_service.dart';
import 'package:edna/edsm/edsm_api.dart' show EdsmApi;
import 'package:edna/galaxy_map/galaxy_service.dart';
import 'package:edna/galaxy_map/star_catalogue.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/network/response_cache.dart' show ResponseCache;
import 'package:edna/pilot_activity.dart' show PilotActivity;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/system_map/system_map_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart';

import '../mock_preferences.dart';

class _Source extends PlayerJournalEventRecordSource {
  final controller = StreamController<PlayerJournalEventRecord>.broadcast();

  @override
  Stream<PlayerJournalEventRecord> stream() => controller.stream;
}

PlayerJournalEventRecord _event(final Map<String, dynamic> json) =>
    PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-12-08T12:00:00Z',
      ...json,
    });

PlayerJournalEventRecord _jump(final String system, final double x) => _event({
  'event': 'FSDJump',
  'StarSystem': system,
  'SystemAddress': system.hashCode,
  'StarPos': [x, 0.0, 0.0],
});

/// Waits until [done], for at most five seconds of real time: the caches are
/// SQLite, which does real I/O.
Future<void> _until(final bool Function() done) async {
  for (var i = 0; i < 500 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  // The journal of the session is replayed whenever E.D.N.A. starts: the
  // systems passed on the way are history, and asking EDSM about each of
  // them would put load on it for nothing. Only where the player is now is
  // looked up, once the replay is over.
  test('the replay of the journal asks EDSM about the current system '
      'only', () async {
    mockPreferences();
    final settings = await EdnaAppSettings().initialize();
    settings.pilotActivity = PilotActivity.trading;
    final dir = Directory.systemTemp.createTempSync('edna_replay');
    final cache = ResponseCache(
      file: () => File('${dir.path}/edsm.db'),
      maxAge: const Duration(days: 1),
    );
    final asked = <String>{};
    final api = EdsmApi(
      cache: cache,
      client: MockClient((final request) async {
        final q = request.url.queryParameters;
        asked.add('${request.url.path} ${q['systemName']}');
        if (request.url.path == '/api-v1/sphere-systems') {
          if (q['systemName'] == 'Elsewhere') {
            return http.Response(
              '[{"name":"Stale name","id64":42,"distance":1,'
              '"coords":{"x":200,"y":1,"z":5},"primaryStar":{"type":"Black Hole"}},'
              '{"name":"New system","id64":44,"distance":2,'
              '"coords":{"x":202,"y":2,"z":3},"primaryStar":{"type":"Neutron Star"}}]',
              200,
            );
          }
          return http.Response(
            '[{"name":"Nearby","id64":42,"distance":1,'
            '"coords":{"x":100,"y":0,"z":0},"primaryStar":{"type":"G (White-Yellow) Star"}}]',
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
    final visited = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
    File('${dir.path}/Journal.2026-12-07T100000.01.log').writeAsStringSync(
      '{"timestamp":"2026-12-07T10:00:00Z","event":"FSSSignalDiscovered",'
      '"SystemAddress":555,"SignalType":"FleetCarrier","SignalName":"BOTANY BAY RZH-38L"}\n',
    );
    await visited.importJournals(dir);
    final session = SessionStorage()..clear();
    final source = _Source();
    final systemMap = SystemMapService(api: api)..start(session);
    final galaxy = GalaxyService(
      api: api,
      visited: visited,
      catalogue: StarCatalogue(systems: visited),
      journalDirectory: () => dir,
    )..start(session);
    final cargo = CargoService(api: api)..start(session);
    addTearDown(() async {
      systemMap.stop();
      galaxy.stop();
      cargo.stop();
      session.clear();
      await visited.close();
      await cache.close();
      dir.deleteSync(recursive: true);
    });

    session.listenTo(source);
    source.controller
      ..add(_event({'event': 'Commander', 'FID': 'F1', 'Name': 'Jameson'}))
      // Something to sell: the cargo service asks for prices.
      ..add(
        _event({
          'event': 'Cargo',
          'Vessel': 'Ship',
          'Count': 4,
          'Inventory': [
            {'Name': 'gold', 'Count': 4, 'Stolen': 0},
          ],
        }),
      );
    for (var i = 0; i < 20; i++) {
      source.controller.add(_jump('Passed $i', i.toDouble()));
    }
    source.controller.add(_jump('Here', 99)..endsReplay = true);

    await _until(() => asked.length >= 3);
    // Room for any request too many.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(session.isLoading, isFalse);
    expect(asked, {
      '/api-system-v1/bodies Here',
      '/api-v1/sphere-systems Here',
      '/api-system-v1/stations Here',
    });

    // A callsign-only discovery during the visit needs no external request.
    asked.clear();
    expect(session.survey.systemSignals, isEmpty);
    source.controller.add(
      _event({
        'event': 'FSSSignalDiscovered',
        'SystemAddress': 'Here'.hashCode,
        'SignalType': 'FleetCarrier',
        'SignalName': 'RZH-38L',
      }),
    );
    // This journal is none of files: nobody has it imported.
    visited.imports.value++;
    await _until(
      () =>
          session.survey.systemSignals.firstOrNull?.carrierLabel.name ==
          'Botany Bay',
    );
    expect(session.survey.systemSignals.single.carrierLabel.name, 'Botany Bay');
    expect(asked, isEmpty);

    // From now on each jump is news, and asked about once.
    asked.clear();
    source.controller.add(_jump('There', 100));
    await _until(() => asked.length >= 3);
    expect(asked, {
      '/api-system-v1/bodies There',
      '/api-v1/sphere-systems There',
      '/api-system-v1/stations There',
    });
    await _until(() => session.galaxyMap?.nearby.firstOrNull?.address == 42);
    final db = sqlite3.open('${dir.path}/galaxy.db', mode: OpenMode.readOnly);
    try {
      expect(
        db
            .select('SELECT name, star_class FROM system WHERE address = 42')
            .single,
        {'name': 'Nearby', 'star_class': 'G (White-Yellow) Star'},
      );

      // The game can replace NavRoute.json without another jump.
      final route = File('${dir.path}/NavRoute.json')
        ..writeAsStringSync('{"Route":[');
      File('${dir.path}/route.tmp')
        ..writeAsStringSync(
          '{"Route":[{"StarSystem":"Renamed","SystemAddress":42,'
          '"StarPos":[101,0,0],"StarClass":"K"},{"StarSystem":"Plotted",'
          '"SystemAddress":43,"StarPos":[102,0,0],"StarClass":"M"}]}',
        )
        ..renameSync(route.path);
      await _until(
        () =>
            db.select('SELECT name FROM system WHERE address = 43').isNotEmpty,
      );
      expect(
        db.select('SELECT name, x, star_class FROM system ORDER BY address'),
        [
          {'name': 'Renamed', 'x': 101.0, 'star_class': 'K'},
          {'name': 'Plotted', 'x': 102.0, 'star_class': 'M'},
        ],
      );

      final known = db.select('SELECT * FROM system WHERE address = 42').single;
      source.controller.add(_jump('Elsewhere', 201));
      await _until(
        () => db
            .select('SELECT address FROM system WHERE address = 44')
            .isNotEmpty,
      );
      expect(
        db.select('SELECT * FROM system WHERE address = 42').single,
        known,
      );
      expect(
        db
            .select(
              'SELECT name, x, y, z, cell, star_class FROM system WHERE address = 44',
            )
            .single,
        {
          'name': 'New system',
          'x': 202.0,
          'y': 2.0,
          'z': 3.0,
          'cell': 705008779,
          'star_class': 'Neutron Star',
        },
      );
      expect(await visited.all(), isEmpty);

      asked.clear();
      final target = {
        'event': 'FSDTarget',
        'Name': 'Selected',
        'SystemAddress': 45,
        'StarClass': 'F',
      };
      File(
        '${dir.path}/Journal.2026-12-08T120000.01.log',
      ).writeAsStringSync('${jsonEncode(target)}\n');
      source.controller.add(_event(target));
      await visited.importJournals(dir);
      await _until(
        () => db
            .select('SELECT address FROM system WHERE address = 45')
            .isNotEmpty,
      );
      expect(
        db
            .select(
              'SELECT name, x, y, z, cell, star_class FROM system WHERE address = 45',
            )
            .single,
        {
          'name': 'Selected',
          'x': null,
          'y': null,
          'z': null,
          'cell': null,
          'star_class': 'F',
        },
      );
      expect(asked, isEmpty);
    } finally {
      db.close();
    }
  });
}
