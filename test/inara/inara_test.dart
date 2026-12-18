import 'dart:async' show Stream, StreamController;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Request, Response;
import 'package:http/testing.dart' show MockClient;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/commander_match.dart' show CommanderMatch;
import 'package:edna/inara/inara.dart' show Inara, inaraEventOf;
import 'package:edna/inara/inara_api.dart'
    show
        InaraApi,
        InaraEvent,
        debugInaraBuiltInGenericApiKey,
        inaraApiUrl,
        inaraHttpClient;
import 'package:edna/inara/inara_commander.dart'
    show InaraCommander, fetchInaraCommander, inaraAvatarAt, inaraAvatarImage;
import 'package:edna/inara/inara_cache.dart'
    show InaraCache, inaraCacheFile, inaraCacheTtl;
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournalEventRecord, PlayerJournalEventRecordSource;
import '../mock_preferences.dart';

/// The journal this instance reads, fed by hand.
class _FakeJournal extends PlayerJournalEventRecordSource {
  final StreamController<PlayerJournalEventRecord> _events =
      StreamController<PlayerJournalEventRecord>.broadcast();

  void emit(final Map<String, Object?> json) =>
      _events.add(PlayerJournalEventRecord.fromJson(json));

  @override
  Stream<PlayerJournalEventRecord> stream() => _events.stream;

  void dispose() => _events.close();
}

/// The journal events the tests feed, as Elite Dangerous writes them.
const Map<String, Object?> _commander = <String, Object?>{
  'event': 'Commander',
  'timestamp': '2026-01-01T09:59:00Z',
  'Name': 'Telemund Ac',
  'FID': 'F42',
};

const Map<String, Object?> _jump = <String, Object?>{
  'event': 'FSDJump',
  'timestamp': '2026-01-01T10:00:00Z',
  'StarSystem': 'Deciat',
  'StarPos': <num>[12.5, -30.0, 44.0],
  'JumpDist': 12.5,
};

const Map<String, Object?> _secondJump = <String, Object?>{
  'event': 'FSDJump',
  'timestamp': '2026-01-01T10:09:00Z',
  'StarSystem': 'Shinrarta Dezhra',
  'StarPos': <num>[55.6, 17.8, 27.6],
  'JumpDist': 12.0,
};

const Map<String, Object?> _shutdown = <String, Object?>{
  'event': 'Shutdown',
  'timestamp': '2026-01-01T10:10:00Z',
};

/// Counts the tests, see the key `setUp` configures.
int _testNumber = 0;

void main() {
  late Directory temporary;
  late List<Map<String, Object?>> sent;
  late List<Uri> askedAddresses;
  late List<Map<String, Object?>> answers;

  /// What the next question to Inara answers with, `null` for "Inara does not
  /// take the batch".
  setUp(() async {
    temporary = Directory.systemTemp.createTempSync('edna_inara_test');
    inaraCacheFile = () => File('${temporary.path}/inara_cache.db');
    sent = <Map<String, Object?>>[];
    askedAddresses = <Uri>[];
    askedAddresses = <Uri>[];
    answers = <Map<String, Object?>>[];
    inaraHttpClient = () => MockClient((final Request request) async {
      askedAddresses.add(request.url);
      sent.add(jsonDecode(request.body) as Map<String, Object?>);
      if (answers.isEmpty) {
        return Response('', 500);
      }
      final events = (sent.last['events']! as List).length;
      return Response(
        jsonEncode(<String, Object?>{
          'header': <String, Object?>{'eventStatus': 200},
          'events': answers.length == 1
              ? List<Map<String, Object?>>.filled(events, answers.single)
              : answers,
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    // A key of its own per test, so that `Inara` builds a client of its own
    // too instead of holding on to the one of the test before.
    mockPreferences(<String, Object>{});
    await EdnaAppSettings().initialize()
      ..inaraApiKey = 'the-key-of-the-player-${_testNumber++}'
      ..inaraSendData = false;
    await InaraCache().close();
    Inara().stop();
    addTearDown(() => Inara().stop());
  });

  tearDown(() => temporary.deleteSync(recursive: true));

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 30));

  /// Waits for [done], at most two seconds: the cache is SQLite, real I/O.
  Future<void> until(final bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  group('what Inara is asked', () {
    test('every batch carries the key and the commander', () async {
      answers = <Map<String, Object?>>[
        <String, Object?>{'eventStatus': 200},
      ];
      final api = InaraApi(
        apiKey: EdnaAppSettings().inaraApiKey!,
        commanderName: 'Telemund Ac',
        commanderFrontierId: 'F42',
      );

      await api.send(<InaraEvent>[
        InaraEvent('getCommanderProfile', <String, Object?>{
          'searchName': 'Telemund Ac',
        }),
      ]);

      final header = sent.single['header']! as Map<String, Object?>;
      expect(header['appName'], 'E.D.N.A.');
      // The version of pubspec.yaml, never one of its own which goes stale.
      final pubspecVersion = RegExp(
        r'^version: ([^+\s]+)',
        multiLine: true,
      ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
      expect(header['appVersion'], pubspecVersion);
      // Tests run debug builds: Inara is told they are under development.
      expect(header['isBeingDeveloped'], isTrue);
      expect(header['APIkey'], EdnaAppSettings().inaraApiKey);
      expect(header['commanderName'], 'Telemund Ac');
      expect(header['commanderFrontierID'], 'F42');

      final event =
          (sent.single['events']! as List).single as Map<String, Object?>;
      expect(event['eventName'], 'getCommanderProfile');
      expect(event['eventData'], <String, Object?>{
        'searchName': 'Telemund Ac',
      });
      expect(event['eventTimestamp'], matches(r'^\d{4}-\d{2}-.*Z$'));
    });

    test('release builds do not say they are under development', () async {
      answers = <Map<String, Object?>>[
        <String, Object?>{'eventStatus': 200},
      ];
      final api = InaraApi(
        apiKey: EdnaAppSettings().inaraApiKey!,
        isBeingDeveloped: false,
      );

      await api.send(<InaraEvent>[
        InaraEvent('getCommanderProfile', <String, Object?>{
          'searchName': 'Telemund Ac',
        }),
      ]);

      final header = sent.single['header']! as Map<String, Object?>;
      expect(header.containsKey('isBeingDeveloped'), isFalse);
    });

    test('what Inara answers is believed for eight hours', () {
      expect(inaraCacheTtl, const Duration(hours: 8));
      expect(InaraCache().maxAge, inaraCacheTtl);
    });

    test('an answer is asked for once and kept', () async {
      answers = <Map<String, Object?>>[
        <String, Object?>{
          'eventStatus': 200,
          'eventData': <String, Object?>{'userName': 'Telemund Ac'},
        },
      ];
      final api = InaraApi(
        apiKey: EdnaAppSettings().inaraApiKey!,
        cache: InaraCache(),
      );

      final first = await api.query('getCommanderProfile', <String, Object?>{
        'searchName': 'Telemund Ac',
      });
      final second = await api.query('getCommanderProfile', <String, Object?>{
        'searchName': 'Telemund Ac',
      });

      expect(first?.isOk, isTrue);
      expect(first?.data, <String, Object?>{'userName': 'Telemund Ac'});
      expect(second?.data, first?.data);
      expect(
        sent,
        hasLength(1),
        reason: 'the second question is answered out of SQLite',
      );

      // What Inara refused is kept as well: asked again, it would refuse
      // again.
      answers = <Map<String, Object?>>[
        <String, Object?>{'eventStatus': 400, 'eventStatusText': 'bad key'},
      ];
      for (var i = 0; i < 2; i++) {
        final refused = await api.query(
          'getCommanderProfile',
          <String, Object?>{'searchName': 'Nobody'},
        );
        expect(refused?.status, 400);
        expect(refused?.isOk, isFalse);
      }
      expect(sent, hasLength(2));
    });

    test('an answer for one key is never one for another', () async {
      final cache = InaraCache();
      Future<Object?> profile(final String key, final String name) async {
        answers = <Map<String, Object?>>[
          <String, Object?>{
            'eventStatus': 200,
            'eventData': <String, Object?>{'userName': name},
          },
        ];
        return (await InaraApi(apiKey: key, cache: cache).query(
          'getCommanderProfile',
          <String, Object?>{},
          anonymous: true,
        ))?.data;
      }

      expect(await profile('key-a', 'Telemund Ac'), {
        'userName': 'Telemund Ac',
      });
      expect(await profile('key-b', 'Hull Serena'), {
        'userName': 'Hull Serena',
      });
      expect(sent, hasLength(2));
    });

    test(
      'a batch carries the commander of the moment it was handed over',
      () async {
        answers = <Map<String, Object?>>[
          <String, Object?>{'eventStatus': 200},
        ];
        final api = InaraApi(apiKey: 'key-a', commanderName: 'Telemund Ac');
        // Handed over, then another commander - and an anonymous question -
        // while it waits for its turn.
        final upload = api.send(<InaraEvent>[
          InaraEvent('addCommanderTravelFSDJump', {}),
        ]);
        api.commanderName = 'Hull Serena';
        final check = api.query(
          'getCommanderProfile',
          <String, Object?>{},
          anonymous: true,
        );
        await Future.wait<Object?>([upload, check]);

        final headers = [for (final b in sent) b['header']! as Map];
        expect(headers.first['commanderName'], 'Telemund Ac');
        expect(headers.last.containsKey('commanderName'), isFalse);
        expect(api.commanderName, 'Hull Serena');
      },
    );

    test('the same question asked twice at once is sent once', () async {
      answers = <Map<String, Object?>>[
        <String, Object?>{'eventStatus': 200, 'eventData': <String, Object?>{}},
      ];
      final api = InaraApi(apiKey: 'key-a', cache: InaraCache());
      await Future.wait([
        for (var i = 0; i < 2; i++)
          api.query(
            'getCommanderProfile',
            <String, Object?>{},
            anonymous: true,
          ),
      ]);
      expect(sent, hasLength(1));
    });

    test('a read-only key asks, but never writes', () async {
      answers = <Map<String, Object?>>[
        <String, Object?>{'eventStatus': 200},
      ];
      final api = InaraApi(apiKey: 'generic', readOnly: true);

      expect(
        await api.send(<InaraEvent>[
          InaraEvent('getCommanderProfile', {}),
          InaraEvent('addCommanderTravelFSDJump', {}),
        ]),
        isEmpty,
      );
      expect(sent, isEmpty);

      await api.send(<InaraEvent>[InaraEvent('getCommanderProfile', {})]);
      expect(sent, hasLength(1));
    });

    test('a developer build takes the generic key entered, '
        'a release build its own', () async {
      final settings = EdnaAppSettings()..inaraApplicationKey = ' entered ';
      addTearDown(() {
        debugInaraBuiltInGenericApiKey = null;
        settings.inaraApplicationKey = null;
      });

      expect(settings.inaraGenericApiKey, 'entered');
      expect(InaraApi(apiKey: 'entered').readOnly, isTrue);
      expect(InaraApi(apiKey: settings.inaraApiKey!).readOnly, isFalse);

      debugInaraBuiltInGenericApiKey = 'built-in';
      expect(settings.inaraGenericApiKey, 'built-in');
      expect(InaraApi(apiKey: 'built-in').readOnly, isTrue);
    });

    test('a commander is looked up with the generic key, and kept', () async {
      answers = <Map<String, Object?>>[
        <String, Object?>{
          'eventStatus': 200,
          'eventData': <String, Object?>{
            'commanderName': 'Erimus Kamzel',
            'avatarImageURL': 'https://inara.cz/data/users/1/1x1.jpg',
            'inaraURL': 'https://inara.cz/elite/cmdr/1/',
          },
        },
      ];
      final settings = EdnaAppSettings()..inaraApiKey = '';
      debugInaraBuiltInGenericApiKey = 'generic';
      addTearDown(() => debugInaraBuiltInGenericApiKey = null);

      final found = InaraCommander.fromJson(
        await fetchInaraCommander('erimus kamzel'),
      )!;
      expect(found.name, 'Erimus Kamzel');
      expect(found.avatarImage?.path, '/inara/avatars/data/users/1/1x1.jpg');
      expect(found.avatarImage?.maxAge, const Duration(days: 7));
      final header = sent.single['header']! as Map<String, Object?>;
      expect(header['APIkey'], 'generic');
      expect(header.containsKey('commanderName'), isFalse);
      expect(
        (sent.single['events']! as List).single,
        containsPair('eventName', 'getCommanderProfile'),
      );

      // Kept: not asked again.
      await fetchInaraCommander('erimus kamzel');
      expect(sent, hasLength(1));
      expect(settings.inaraGenericApiKey, 'generic');
    });

    test('a commander Inara does not know is none', () async {
      answers = <Map<String, Object?>>[
        <String, Object?>{'eventStatus': 204},
      ];
      expect(await fetchInaraCommander('Nobody'), isNull);
    });

    test('only pictures of inara.cz are kept, and in their place', () {
      expect(inaraAvatarImage(Uri.parse('https://example.com/a.jpg')), isNull);
      // Dots are resolved: the picture stays where pictures are kept.
      expect(
        inaraAvatarImage(
          Uri.parse('https://inara.cz/data/../../etc.jpg'),
        )?.path,
        '/inara/avatars/etc.jpg',
      );
      expect(
        inaraAvatarAt('/inara/avatars/../secret')?.path,
        '/inara/avatars/secret',
      );
      expect(inaraAvatarAt('/inara/avatars/x?a=1'), isNull);
      expect(
        inaraAvatarAt('/inara/avatars/data/users/1/1x1.jpg')?.source,
        Uri.parse('https://inara.cz/data/users/1/1x1.jpg'),
      );
    });

    test('without a key nothing leaves the machine', () async {
      final api = InaraApi(apiKey: '');

      expect(
        await api.send(<InaraEvent>[InaraEvent('getCommanderProfile', {})]),
        isEmpty,
      );
      expect(sent, isEmpty);
    });
  });

  group('what the journal becomes', () {
    test('a jump, a docking and the ranks are handed over', () {
      expect(
        inaraEventOf(
          PlayerJournalEventRecord.fromJson(<String, Object?>{
            'event': 'FSDJump',
            'timestamp': '2026-01-01T10:00:00Z',
            'StarSystem': 'Deciat',
            'StarPos': <num>[12.5, -30.0, 44.0],
            'JumpDist': 12.5,
          }),
        )?.toJson(),
        <String, Object?>{
          'eventName': 'addCommanderTravelFSDJump',
          'eventTimestamp': '2026-01-01T10:00:00Z',
          'eventData': <String, Object?>{
            'starsystemName': 'Deciat',
            'starsystemCoords': <num>[12.5, -30.0, 44.0],
            'jumpDistance': 12.5,
          },
        },
      );

      expect(
        inaraEventOf(
          PlayerJournalEventRecord.fromJson(<String, Object?>{
            'event': 'Docked',
            'timestamp': '2026-01-01T10:05:00Z',
            'StationName': 'Hutton Orbital',
            'StarSystem': 'Sol',
            'MarketID': 128666762,
          }),
        )?.toJson()['eventName'],
        'addCommanderTravelDock',
      );

      expect(
        inaraEventOf(
          PlayerJournalEventRecord.fromJson(<String, Object?>{
            'event': 'Rank',
            'timestamp': '2026-01-01T10:06:00Z',
            'Combat': 8,
            'Trade': 4,
            'Explore': 5,
            'Empire': 2,
            'Federation': 3,
            'CQC': 1,
          }),
        )?.toJson()['eventData'],
        <Object?>[
          <String, Object?>{'rankName': 'combat', 'rankValue': 8},
          <String, Object?>{'rankName': 'trade', 'rankValue': 4},
          <String, Object?>{'rankName': 'explore', 'rankValue': 5},
          <String, Object?>{'rankName': 'empire', 'rankValue': 2},
          <String, Object?>{'rankName': 'federation', 'rankValue': 3},
          <String, Object?>{'rankName': 'cqc', 'rankValue': 1},
        ],
      );

      // The statistics go over as the journal writes them, without the fields
      // which say which event it was.
      final statistics = inaraEventOf(
        PlayerJournalEventRecord.fromJson(<String, Object?>{
          'event': 'Statistics',
          'timestamp': '2026-01-01T10:07:00Z',
          'Bank_Account': <String, Object?>{'Current': 100, 'Loans': 0},
        }),
      );
      expect(statistics?.toJson()['eventName'], 'setCommanderGameStatistics');
      expect(statistics?.toJson()['eventData'], <String, Object?>{
        'Bank_Account': <String, Object?>{'Current': 100, 'Loans': 0},
      });

      // What Inara has no event for stays at home.
      expect(
        inaraEventOf(
          PlayerJournalEventRecord.fromJson(<String, Object?>{
            'event': 'LoadGame',
            'timestamp': '2026-01-01T10:08:00Z',
            'Ship': 'Hauler',
          }),
        ),
        isNull,
      );
    });
  });

  group('what the journal hands over', () {
    test('a replay of the journal sends nothing twice', () async {
      answers = <Map<String, Object?>>[
        <String, Object?>{
          'eventStatus': 200,
          'eventData': <String, Object?>{'commanderName': 'telemund ac'},
        },
      ];
      EdnaAppSettings()
        ..inaraSendData = true
        ..inaraSentUntil = DateTime.utc(2026, 1, 1, 9);
      List<Object?> uploaded() => [
        for (final batch in sent)
          for (final event in batch['events']! as List)
            if ((event as Map)['eventName'] != 'getCommanderProfile')
              (event['eventData'] as Map)['starsystemName'],
      ];

      final first = _FakeJournal();
      Inara().listenTo(first);
      first
        ..emit(_commander)
        ..emit(_jump)
        ..emit(_shutdown);
      await until(() => uploaded().isNotEmpty);
      expect(uploaded(), ['Deciat']);

      // E.D.N.A. starts again: the journal is replayed from the start of the
      // session, with one jump which is new.
      final replay = _FakeJournal();
      Inara().listenTo(replay);
      replay
        ..emit(_commander)
        ..emit(_jump)
        ..emit(_secondJump)
        ..emit(_shutdown);
      await until(() => uploaded().length >= 2);
      await settle();
      expect(uploaded(), ['Deciat', 'Shinrarta Dezhra']);
    });

    // E.D.N.A. starts during a long session: what Inara did not get yet is
    // sent, but batched like any other - not in one request, and not in
    // several at once while the replay is still coming in.
    test('a long replay goes in batches, each event once', () async {
      answers = <Map<String, Object?>>[
        <String, Object?>{
          'eventStatus': 200,
          'eventData': <String, Object?>{'commanderName': 'telemund ac'},
        },
      ];
      EdnaAppSettings()
        ..inaraSendData = true
        ..inaraSentUntil = DateTime.utc(2026, 1, 1, 9);
      final journal = _FakeJournal();
      Inara().listenTo(journal);
      journal.emit(_commander);
      for (var i = 0; i < 120; i++) {
        journal.emit({
          ..._jump,
          'timestamp': DateTime.utc(
            2026,
            1,
            1,
            10,
          ).add(Duration(seconds: i)).toIso8601String(),
          'StarSystem': 'System $i',
        });
        // The replay comes in while the first batch is on its way.
        await Future<void>.delayed(Duration.zero);
      }
      await until(() => sent.length >= 2);
      await settle();

      final batches = [
        for (final request in sent)
          if (((request['events']! as List).first as Map)['eventName'] !=
              'getCommanderProfile')
            request['events']! as List,
      ];
      expect(batches, hasLength(1), reason: 'the next one waits a minute');
      expect(batches.single, hasLength(50));
      expect(
        [
          for (final e in batches.single)
            (e as Map)['eventData']['starsystemName'],
        ],
        [for (var i = 0; i < 50; i++) 'System $i'],
      );
      journal.dispose();
    });

    test('nothing leaves the machine until the player allows it', () async {
      final journal = _FakeJournal();
      // The account of the key is the commander of the journal.
      answers = <Map<String, Object?>>[
        <String, Object?>{
          'eventStatus': 200,
          'eventData': <String, Object?>{'commanderName': 'telemund ac'},
        },
      ];
      Inara().listenTo(journal);

      journal.emit(_commander);
      journal.emit(_jump);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      // Without uploads Inara is not asked at all, not even whose the key is.
      expect(sent, isEmpty, reason: 'uploads are off until the player says so');

      EdnaAppSettings().inaraSendData = true;
      // The journal of the test is older than the test: the player said yes
      // between the first jump and the second.
      EdnaAppSettings().inaraSentUntil = DateTime.utc(2026, 1, 1, 10, 5);
      journal.emit(_secondJump);
      journal.emit(_shutdown);
      await until(() => sent.length >= 2);

      // First Inara is asked whom the key belongs to - without a commander
      // in the header, so that it answers about the account of the key.
      expect(sent, hasLength(2));
      final question = sent.first;
      expect(
        (question['header']! as Map<String, Object?>)['commanderName'],
        isNull,
      );
      expect(
        ((question['events']! as List).single as Map)['eventName'],
        'getCommanderProfile',
      );
      expect(Inara().commanderMatch, CommanderMatch.match);
      // What happened before the player said yes stays at home; what happens
      // after is sent in one batch, carrying the commander of the journal.
      final batch = sent.last;
      expect(
        (batch['header']! as Map<String, Object?>)['commanderName'],
        'Telemund Ac',
      );
      expect(askedAddresses.toSet(), {Uri.parse(inaraApiUrl)});
      expect(
        (batch['events']! as List)
            .map((final event) => (event as Map)['eventData'])
            .toList(),
        <Map<String, Object?>>[
          <String, Object?>{
            'starsystemName': 'Shinrarta Dezhra',
            'starsystemCoords': <num>[55.6, 17.8, 27.6],
            'jumpDistance': 12.0,
          },
        ],
      );
      journal.dispose();
    });

    for (final (what, account, expected) in [
      ('of another commander', 'Hull Serena', CommanderMatch.mismatch),
      ('of an account without commander', null, CommanderMatch.unverifiable),
    ]) {
      test('nothing is sent with a key $what', () async {
        final journal = _FakeJournal();
        answers = <Map<String, Object?>>[
          <String, Object?>{
            'eventStatus': 200,
            'eventData': <String, Object?>{
              'userName': 'someone',
              'commanderName': ?account,
            },
          },
        ];
        EdnaAppSettings().inaraSendData = true;
        Inara().listenTo(journal);
        journal.emit(_commander);
        journal.emit(_jump);
        journal.emit(_shutdown);
        await until(() => Inara().commanderMatch == expected);
        await settle();

        expect(Inara().commanderMatch, expected);
        // Only the question whose key it is went out, none of the journal.
        expect(sent, hasLength(1));
        expect(
          ((sent.single['events']! as List).single as Map)['eventName'],
          'getCommanderProfile',
        );
        journal.dispose();
      });
    }

    test('without a key the player is told and nothing is asked', () async {
      EdnaAppSettings().inaraApiKey = '';
      answers = <Map<String, Object?>>[
        <String, Object?>{'eventStatus': 200},
      ];

      await Inara().refreshProfile();

      expect(sent, isEmpty);
      expect(Inara().profile, isNull);
      expect(Inara().profileError, contains('no API key'));
    });

    test('the profile of the commander is what Inara answers', () async {
      answers = <Map<String, Object?>>[
        <String, Object?>{
          'eventStatus': 200,
          'eventData': <String, Object?>{
            'userName': 'Telemund Ac',
            'inaraURL': 'https://inara.cz/elite-commander/1/',
          },
        },
      ];

      await Inara().refreshProfile();

      expect(Inara().profile, contains('Telemund Ac'));
      expect(Inara().profile, contains('https://inara.cz/elite-commander/1/'));
      expect(Inara().profileError, isNull);
      expect(sent, hasLength(1));

      // The next look is answered out of SQLite and does not reach Inara.
      await Inara().refreshProfile();
      expect(sent, hasLength(1));

      // A new key is a new commander: what the old one was asked about is
      // thrown away and asked again.
      EdnaAppSettings().inaraApiKey = '${EdnaAppSettings().inaraApiKey!}-other';
      answers = <Map<String, Object?>>[
        <String, Object?>{
          'eventStatus': 200,
          'eventData': <String, Object?>{'userName': 'Hull Serena'},
        },
      ];
      await Inara().refreshProfile();
      expect(sent, hasLength(2));
      expect(Inara().profile, contains('Hull Serena'));

      // And when Inara does not answer, the player hears about it.
      answers = <Map<String, Object?>>[];
      EdnaAppSettings().inaraApiKey = '';
      await Inara().refreshProfile();
      expect(Inara().profile, isNull);
      expect(Inara().profileError, isNotNull);
    });
  });
}
