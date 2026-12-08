import 'dart:convert';

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/commander_match.dart';
import 'package:edna/edsm/edsm_account.dart';
import 'package:edna/edsm/edsm_journal_upload.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> until(final bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

PlayerJournalEventRecord ev(
  final String event, [
  final Map<String, Object?> f = const {},
  final String at = '2030-01-01T10:00:00Z',
]) =>
    PlayerJournalEventRecord.fromJson({'timestamp': at, 'event': event, ...f});

void main() {
  late SessionStorage session;
  late EdnaAppSettings settings;
  late EdsmAccount account;
  late EdsmJournalUpload upload;

  /// What EDSM got in `api-journal-v1`: one list of events per request.
  final posted = <List<Map<String, dynamic>>>[];
  var keyOfAccount = 'right';
  var reachable = true;

  http.Client edsm() => MockClient((request) async {
    if (!reachable) return http.Response('', 503);
    final path = request.url.path;
    if (path == '/api-commander-v1/get-credits') {
      final ok = request.url.queryParameters['apiKey'] == keyOfAccount;
      return http.Response(ok ? '{"msgnum":100}' : '{"msgnum":203}', 200);
    }
    if (path == '/api-journal-v1/discard') {
      return http.Response('["Music","ReceiveText"]', 200);
    }
    if (path == '/api-journal-v1') {
      final body = Uri.splitQueryString(request.body);
      expect(body['commanderName'], 'Telemund Ac');
      expect(body['fromSoftware'], 'E.D.N.A.');
      if (body['apiKey'] != keyOfAccount) {
        return http.Response('{"msgnum":203}', 200);
      }
      posted.add([
        for (final e in jsonDecode(body['message']!) as List)
          e as Map<String, dynamic>,
      ]);
      return http.Response('{"msgnum":100,"msg":"OK"}', 200);
    }
    return http.Response('', 404);
  });

  setUp(() async {
    posted.clear();
    keyOfAccount = 'right';
    reachable = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    settings = await EdnaAppSettings().initialize();
    settings.edsmApiKey = 'right';
    session = SessionStorage()..clear();
    account = EdsmAccount(client: edsm)..start(session, settings);
    upload = EdsmJournalUpload(
      client: edsm,
      settings: settings,
      account: account,
      interval: const Duration(hours: 1),
    );
    session.commander =
        ev('Commander', {'Name': 'Telemund Ac', 'FID': 'F1'})
            as PlayerJournalCommanderEventRecord;
    session.notifyListeners();
    await until(() => account.state == CommanderMatch.match);
  });

  tearDown(() {
    upload.stop();
    account.stop();
  });

  void journal() {
    upload
      ..onEvent(ev('Fileheader', {'gameversion': '4.1.0.100', 'build': 'r1'}))
      ..onEvent(ev('Commander', {'Name': 'Telemund Ac', 'FID': 'F1'}))
      ..onEvent(ev('LoadGame', {'Commander': 'Telemund Ac', 'ShipID': 7}))
      ..onEvent(
        ev('Location', {
          'StarSystem': 'Sol',
          'SystemAddress': 10477373803,
          'StarPos': [0, 0, 0],
          'Docked': true,
          'StationName': 'Abraham Lincoln',
          'MarketID': 128016640,
        }),
      )
      ..onEvent(ev('Music', {'MusicTrack': 'Exploration'}))
      ..onEvent(ev('Undocked', {'StationName': 'Abraham Lincoln'}))
      ..onEvent(
        ev('FSDJump', {
          'StarSystem': 'Alpha Centauri',
          'SystemAddress': 1,
          'StarPos': [3.0, -0.1, 3.2],
        }),
      );
  }

  test('nothing is sent while switched off', () async {
    journal();
    expect(upload.queue, isEmpty);
    await upload.flush();
    expect(posted, isEmpty);
  });

  test(
    'the travel log: transient state added, discard list honoured',
    () async {
      settings.edsmSendData = true;
      await until(() => settings.edsmSendData);
      journal();
      expect(upload.queue.length, 7);
      await upload.flush();
      expect(posted.length, 1);
      final sent = posted.single;
      expect(sent.map((e) => e['event']), [
        'Fileheader',
        'Commander',
        'LoadGame',
        'Location',
        'Undocked',
        'FSDJump',
      ]);
      final location = sent[3];
      expect(location['_systemName'], 'Sol');
      expect(location['_systemAddress'], 10477373803);
      expect(location['_stationName'], 'Abraham Lincoln');
      expect(location['_marketId'], 128016640);
      expect(location['_shipId'], 7);
      // Undocked: no longer at the station.
      expect(sent[4]['_stationName'], isNull);
      expect(sent[4]['_systemName'], 'Sol');
      final jump = sent[5];
      expect(jump['_systemName'], 'Alpha Centauri');
      expect(jump['_systemCoordinates'], [3.0, -0.1, 3.2]);
      expect(jump.containsKey('_stationName'), isFalse);
      expect(upload.queue, isEmpty);
      expect(upload.status.sent, 6);
      expect(upload.status.result, EdsmUploadResult.ok);
    },
  );

  test(
    'batches of at most 50; events before the opt-in are not sent',
    () async {
      settings.edsmSendData = true;
      await until(() => settings.edsmSendData);
      upload
        ..onEvent(ev('Commander', {'Name': 'Telemund Ac'}))
        ..onEvent(ev('Scan', {'BodyName': 'old'}, '2020-01-01T00:00:00Z'));
      expect(upload.queue.length, 1);
      for (var i = 0; i < 120; i++) {
        upload.onEvent(ev('Scan', {'BodyName': 'B $i'}));
      }
      // A full batch goes at once; the next not before a pause, the rest
      // with the next round.
      await until(() => posted.length == 1);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(posted, hasLength(1));
      expect(upload.queue.length, 71);
      await upload.flush();
      expect(upload.queue.length, 21);
      await upload.flush();
      expect(posted.map((b) => b.length), [50, 50, 21]);
    },
  );

  test('a beta of the game is not sent', () async {
    settings.edsmSendData = true;
    await until(() => settings.edsmSendData);
    upload
      ..onEvent(ev('Fileheader', {'gameversion': '4.2.0.0 Beta'}))
      ..onEvent(ev('Scan', {'BodyName': 'B'}));
    expect(upload.queue, isEmpty);
  });

  test('kept when EDSM is away, dropped when the key is not theirs', () async {
    settings.edsmSendData = true;
    await until(() => settings.edsmSendData);
    upload
      ..onEvent(ev('Commander', {'Name': 'Telemund Ac'}))
      ..onEvent(ev('Scan', {'BodyName': 'B'}));
    reachable = false;
    await upload.flush();
    expect(upload.queue.length, 2);
    expect(upload.status.result, EdsmUploadResult.failed);
    // Kept over a restart.
    expect(settings.edsmJournalQueue.length, 2);

    reachable = true;
    keyOfAccount = 'other';
    await upload.flush();
    expect(posted, isEmpty);
    expect(upload.queue, isEmpty);
    expect(upload.status.result, EdsmUploadResult.notYours);
  });

  test('switching off drops what waits', () async {
    settings.edsmSendData = true;
    await until(() => settings.edsmSendData);
    upload.listenTo(PlayerJournalEventRecordSource.empty());
    upload.onEvent(ev('Scan', {'BodyName': 'B'}));
    expect(upload.queue.length, 1);
    settings.edsmSendData = false;
    await until(() => upload.queue.isEmpty);
    expect(upload.queue, isEmpty);
    expect(settings.edsmJournalQueue, isEmpty);
  });
}
