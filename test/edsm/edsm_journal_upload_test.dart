import 'dart:convert';

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/commander_match.dart';
import 'package:edna/edsm/edsm_client.dart' show edsmLimiter;
import 'package:edna/edsm/edsm_account.dart';
import 'package:edna/edsm/edsm_journal_upload.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import '../mock_preferences.dart';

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

  /// `fromGameVersion` of every batch in [posted].
  final versions = <String?>[];
  var keyOfAccount = 'right';
  var reachable = true;
  var discardAsked = 0;

  /// What EDSM answers to a batch, `null` for "all fine".
  http.Response Function(List<Map<String, dynamic>> events)? journalAnswer;

  http.Client edsm() => MockClient((request) async {
    if (!reachable) return http.Response('', 503);
    final path = request.url.path;
    if (path == '/api-commander-v1/get-credits') {
      final ok = request.url.queryParameters['apiKey'] == keyOfAccount;
      return http.Response(ok ? '{"msgnum":100}' : '{"msgnum":203}', 200);
    }
    if (path == '/api-journal-v1/discard') {
      discardAsked++;
      return http.Response('["Music","ReceiveText"]', 200);
    }
    if (path == '/api-journal-v1') {
      final body = Uri.splitQueryString(request.body);
      expect(body['commanderName'], 'Telemund Ac');
      expect(body['fromSoftware'], 'E.D.N.A.');
      if (body['apiKey'] != keyOfAccount) {
        return http.Response('{"msgnum":203}', 200);
      }
      final events = [
        for (final e in jsonDecode(body['message']!) as List)
          e as Map<String, dynamic>,
      ];
      posted.add(events);
      versions.add(body['fromGameVersion']);
      final answer =
          journalAnswer?.call(events) ??
          http.Response('{"msgnum":100,"msg":"OK"}', 200);
      // Whatever the answer changed - the settings - takes effect first.
      while (!settings.edsmSendData && upload.queue.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      return answer;
    }
    return http.Response('', 404);
  });

  setUp(() async {
    posted.clear();
    versions.clear();
    keyOfAccount = 'right';
    reachable = true;
    discardAsked = 0;
    journalAnswer = null;
    mockPreferences(<String, Object>{});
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

  test('every batch names the game its events are of', () async {
    settings.edsmSendData = true;
    await until(() => settings.edsmSendData);
    upload
      ..onEvent(ev('Fileheader', {'gameversion': '4.2.0.0', 'build': 'a'}))
      ..onEvent(ev('Commander', {'Name': 'Telemund Ac'}))
      ..onEvent(ev('Scan', {'BodyName': 'B'}))
      ..onEvent(
        ev('Fileheader', {
          'gameversion': '4.2.1.0',
          'build': 'b',
        }, '2030-01-01T11:00:00Z'),
      )
      ..onEvent(
        ev('Commander', {'Name': 'Telemund Ac'}, '2030-01-01T11:00:00Z'),
      )
      ..onEvent(ev('Scan', {'BodyName': 'C'}, '2030-01-01T11:00:00Z'));
    await upload.flush();
    await upload.flush();
    expect(versions, ['4.2.0.0', '4.2.1.0']);
    expect(posted.map((b) => b.length), [3, 3]);
  });

  test('a beta of the game is not sent', () async {
    settings.edsmSendData = true;
    await until(() => settings.edsmSendData);
    upload
      ..onEvent(ev('Fileheader', {'gameversion': '4.2.0.0 Beta'}))
      ..onEvent(ev('Scan', {'BodyName': 'B'}));
    expect(upload.queue, isEmpty);
  });

  test('nothing of an Operation or of CQC, nor its system', () async {
    settings.edsmSendData = true;
    await until(() => settings.edsmSendData);
    for (final mode in ['Operation', 'ProvingGrounds']) {
      upload
        ..onEvent(ev('GameModeChange', {'GameMode': mode}))
        ..onEvent(ev('FSDJump', {'StarSystem': 'X', 'SystemAddress': 1}))
        ..onEvent(ev('Scan', {'BodyName': 'B'}));
    }
    expect(upload.queue, isEmpty);
    upload
      ..onEvent(ev('GameModeChange', {'GameMode': 'MainGame'}))
      ..onEvent(ev('Scan', {'BodyName': 'B'}));
    expect(upload.queue.map((e) => e['event']), ['GameModeChange', 'Scan']);
    expect(upload.queue.last['_systemName'], isNull);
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

    // EDSM is back, and the pause its 503 asked for is over.
    reachable = true;
    edsmLimiter.reset();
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

  group('known gaps of 2026-12-09', () {
    Future<void> on() async {
      settings.edsmSendData = true;
      await until(() => settings.edsmSendData);
    }

    EdsmJournalUpload again() => upload = EdsmJournalUpload(
      client: edsm,
      settings: settings,
      account: account,
      interval: const Duration(hours: 1),
    );

    List<PlayerJournalEventRecord> session1() => [
      ev('Commander', {'Name': 'Telemund Ac'}, '2030-01-01T10:00:00Z'),
      ev('Scan', {'BodyName': 'A'}, '2030-01-01T10:00:01Z'),
      ev('Scan', {'BodyName': 'B'}, '2030-01-01T10:00:02Z'),
    ];

    test(
      'what EDSM got is not sent again when the journal is replayed',
      () async {
        await on();
        upload.listenTo(PlayerJournalEventRecordSource.empty());
        session1().forEach(upload.onEvent);
        await upload.flush();
        expect(posted.single, hasLength(3));
        expect(upload.sentUntil, DateTime.utc(2030, 1, 1, 10, 0, 2));
        upload.stop();

        // A restart: the session is replayed, and goes on.
        again().listenTo(PlayerJournalEventRecordSource.empty());
        session1().forEach(upload.onEvent);
        upload.onEvent(ev('Scan', {'BodyName': 'C'}, '2030-01-01T10:00:03Z'));
        expect(upload.queue.map((e) => e['BodyName']), ['C']);
      },
    );

    test(
      'what waited is not taken twice when the journal is replayed',
      () async {
        await on();
        upload.listenTo(PlayerJournalEventRecordSource.empty());
        session1().forEach(upload.onEvent);
        reachable = false;
        await upload.flush();
        upload.stop();

        reachable = true;
        again().listenTo(PlayerJournalEventRecordSource.empty());
        session1().forEach(upload.onEvent);
        expect(upload.queue, hasLength(3));
      },
    );

    test('nothing of the legacy game is sent', () async {
      await on();
      upload
        ..onEvent(ev('Fileheader', {'gameversion': '3.8.0.407'}))
        ..onEvent(ev('Commander', {'Name': 'Telemund Ac'}))
        ..onEvent(ev('Scan', {'BodyName': 'B'}));
      expect(upload.queue, isEmpty);
    });

    test('refused events are not tried again, the others count', () async {
      await on();
      journalAnswer = (events) => http.Response(
        jsonEncode({
          'msgnum': 100,
          'msg': 'OK',
          'events': [
            {'msgnum': 100, 'msg': 'Message processed'},
            {'msgnum': 402, 'msg': 'Item unknown'},
            {'msgnum': 101, 'msg': 'Message already stored'},
          ],
        }),
        200,
      );
      session1().forEach(upload.onEvent);
      await upload.flush();
      expect(upload.queue, isEmpty);
      expect(upload.status.sent, 2);
      expect(upload.status.result, EdsmUploadResult.ok);
    });

    test('a batch refused as a whole is dropped, not tried again', () async {
      await on();
      journalAnswer = (_) =>
          http.Response('{"msgnum":204,"msg":"Software not found"}', 200);
      session1().forEach(upload.onEvent);
      await upload.flush();
      expect(upload.queue, isEmpty);
      expect(upload.status.sent, 0);
    });

    test('an answer EDSM keeps giving drops the batch in the end', () async {
      await on();
      journalAnswer = (_) =>
          http.Response('{"msgnum":302,"msg":"Something else"}', 200);
      session1().forEach(upload.onEvent);
      for (var i = 1; i < EdsmJournalUpload.maxUnclearAnswers; i++) {
        await upload.flush();
        expect(upload.queue, hasLength(3));
      }
      await upload.flush();
      expect(upload.queue, isEmpty);
      expect(posted, hasLength(EdsmJournalUpload.maxUnclearAnswers));
      // EDSM may not want E.D.N.A. at all: the pause is not lifted.
      expect(upload.status.result, EdsmUploadResult.failed);
    });

    test(
      'a refusal or a page that is no JSON drops it in the end too',
      () async {
        for (final answer in [
          http.Response('Forbidden', 403),
          http.Response('<html>Oops</html>', 200),
        ]) {
          await on();
          posted.clear();
          journalAnswer = (_) => answer;
          session1().forEach(upload.onEvent);
          for (var i = 1; i < EdsmJournalUpload.maxUnclearAnswers; i++) {
            await upload.flush();
            expect(upload.queue, hasLength(3), reason: '${answer.statusCode}');
          }
          await upload.flush();
          expect(upload.queue, isEmpty, reason: '${answer.statusCode}');
          upload.stop();
          again();
        }
      },
    );

    test('switched off while a batch is sent: nothing breaks', () async {
      await on();
      journalAnswer = (_) {
        settings.edsmSendData = false;
        return http.Response('{"msgnum":100,"msg":"OK"}', 200);
      };
      upload.listenTo(PlayerJournalEventRecordSource.empty());
      session1().forEach(upload.onEvent);
      await upload.flush();
      expect(upload.queue, isEmpty);
    });

    test('EDSM failing or busy: the batch is kept and tried again', () async {
      await on();
      journalAnswer = (_) => http.Response('busy', 503);
      session1().forEach(upload.onEvent);
      await upload.flush();
      expect(upload.queue, hasLength(3));
      expect(upload.status.result, EdsmUploadResult.failed);
      expect(posted, hasLength(1));
    });

    test('the discard list is asked for again after a day', () async {
      var now = DateTime(2030);
      upload = EdsmJournalUpload(
        client: edsm,
        settings: settings,
        account: account,
        interval: const Duration(hours: 1),
        clock: () => now,
      );
      await on();
      upload.onEvent(ev('Commander', {'Name': 'Telemund Ac'}));
      await upload.flush();
      upload.onEvent(ev('Scan', {'BodyName': 'B'}));
      await upload.flush();
      expect(discardAsked, 1);
      now = now.add(const Duration(hours: 25));
      upload.onEvent(ev('Scan', {'BodyName': 'C'}));
      await upload.flush();
      expect(discardAsked, 2);
      expect(posted, hasLength(3));
    });

    test('saved events go with their own commander, or not at all', () async {
      await on();
      String saved(final String commander, final String body) => jsonEncode({
        'commander': commander,
        'event': {
          'timestamp': '2030-01-01T09:00:00Z',
          'event': 'Scan',
          'BodyName': body,
        },
      });
      await settings.saveEdsmJournalQueue([
        saved('Someone Else', 'theirs'),
        saved('Telemund Ac', 'mine'),
        // Saved before the commander was kept: whose is not known.
        jsonEncode({'timestamp': '2030-01-01T09:00:00Z', 'event': 'Scan'}),
      ]);
      upload.listenTo(PlayerJournalEventRecordSource.empty());
      expect(upload.queue, hasLength(2));
      // The end of the (empty) journal sends what waits: first the events of
      // the other commander, which are dropped, then the player's own.
      await until(() => upload.status.result == EdsmUploadResult.notYours);
      expect(posted, isEmpty);
      expect(upload.queue.map((e) => e['BodyName']), ['mine']);
      await upload.flush();
      await until(() => posted.isNotEmpty);
      expect(posted.single.single['BodyName'], 'mine');
    });
  });
}
