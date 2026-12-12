import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/commander_match.dart';
import 'package:edna/edsm/edsm_account.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// EDSM knows the key `right` as the one of CMDR Telemund Ac.
final asked = <Uri>[];
http.Client edsm() => MockClient((request) async {
  asked.add(request.url);
  final q = request.url.queryParameters;
  final ok = q['apiKey'] == 'right' && q['commanderName'] == 'Telemund Ac';
  return http.Response(
    ok ? '{"msgnum":100,"msg":"OK"}' : '{"msgnum":203,"msg":"not found"}',
    200,
  );
});

Future<void> until(final bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  late SessionStorage session;
  late EdnaAppSettings settings;
  late EdsmAccount account;

  setUp(() async {
    asked.clear();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    settings = await EdnaAppSettings().initialize();
    session = SessionStorage()..clear();
    account = EdsmAccount(client: edsm)..start(session, settings);
  });

  tearDown(() => account.stop());

  void commander(final String name) {
    session.commander =
        PlayerJournalEventRecord.fromJson({
              'timestamp': '2026-12-07T10:00:00Z',
              'event': 'Commander',
              'Name': name,
              'FID': 'F1',
            })
            as PlayerJournalCommanderEventRecord;
    session.notifyListeners();
  }

  test('commanders are the same whatever the case and a CMDR', () {
    expect(sameCommander('CMDR Telemund Ac', 'telemund ac'), isTrue);
    expect(sameCommander('Telemund Ac', 'Hull Serena'), isFalse);
    expect(sameCommander(null, 'x'), isFalse);
  });

  test('without a key nothing is asked', () async {
    commander('Telemund Ac');
    await until(() => false);
    expect(account.state, CommanderMatch.notConfigured);
    expect(asked, isEmpty);
  });

  test('the key of the commander of the journal is used', () async {
    settings.edsmApiKey = 'right';
    await until(() => account.state == CommanderMatch.noCommander);
    expect(asked, isEmpty, reason: 'no commander to check the key with yet');
    commander('Telemund Ac');
    await until(() => account.state == CommanderMatch.match);
    expect(account.state, CommanderMatch.match);
    expect(account.mayShare, isTrue);
    expect(account.apiKeyFor('telemund ac'), 'right');
    expect(account.apiKeyFor('Hull Serena'), isNull);
    expect(asked.single.path, '/api-commander-v1/get-credits');
  });

  test('the key of another commander is not used', () async {
    settings.edsmApiKey = 'right';
    commander('Hull Serena');
    await until(() => account.state == CommanderMatch.mismatch);
    expect(account.state, CommanderMatch.mismatch);
    expect(account.mayShare, isFalse);
    expect(account.apiKeyFor('Hull Serena'), isNull);
    // Another commander takes over the journal: checked again.
    commander('Telemund Ac');
    await until(() => account.state == CommanderMatch.match);
    expect(account.mayShare, isTrue);
  });

  test('when EDSM cannot be reached nothing is shared', () async {
    final offline = EdsmAccount(
      client: () => MockClient((_) async => http.Response('', 503)),
    )..start(session, settings);
    addTearDown(offline.stop);
    settings.edsmApiKey = 'right';
    commander('Telemund Ac');
    await until(() => offline.state == CommanderMatch.unavailable);
    expect(offline.state, CommanderMatch.unavailable);
    expect(offline.apiKeyFor('Telemund Ac'), isNull);
  });

  test('the answer is kept for eight hours: a restart asks nothing', () async {
    settings.edsmApiKey = 'right';
    commander('Telemund Ac');
    await until(() => account.state == CommanderMatch.match);
    expect(asked, hasLength(1));
    account.stop();

    // The next run, the same key and commander.
    final next = EdsmAccount(client: edsm)..start(session, settings);
    addTearDown(next.stop);
    await until(() => next.state == CommanderMatch.match);
    expect(next.state, CommanderMatch.match);
    expect(asked, hasLength(1), reason: 'the answer of the last run is kept');
    expect(EdsmAccount.checkTtl, const Duration(hours: 8));

    // Asked to, EDSM is asked whatever is kept.
    await next.recheck();
    expect(asked, hasLength(2));
  });

  for (final (what, answer) in [
    ('an error of EDSM', http.Response('{"msgnum":201,"msg":"no name"}', 200)),
    ('an HTTP refusal', http.Response('', 403)),
  ]) {
    test('$what is kept, and nothing shared', () async {
      var count = 0;
      http.Client refusing() => MockClient((_) async {
        count++;
        return answer;
      });
      final first = EdsmAccount(client: refusing)..start(session, settings);
      settings.edsmApiKey = 'right';
      commander('Telemund Ac');
      await until(() => first.state == CommanderMatch.mismatch);
      expect(first.state, CommanderMatch.mismatch);
      expect(first.apiKeyFor('Telemund Ac'), isNull);
      first.stop();

      final next = EdsmAccount(client: refusing)..start(session, settings);
      addTearDown(next.stop);
      await until(() => next.state == CommanderMatch.mismatch);
      expect(next.state, CommanderMatch.mismatch);
      expect(count, 1);
    });
  }
}
