import 'dart:async' show Completer, Stream, StreamController;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException, Request, Response;
import 'package:http/testing.dart' show MockClient;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/commander_match.dart' show CommanderMatch;
import 'package:edna/inara/inara.dart' show Inara, InaraJournal, inaraNow;
import 'package:edna/inara/inara_api.dart'
    show
        InaraApi,
        InaraEvent,
        debugInaraBuiltInGenericApiKey,
        inaraApiUrl,
        inaraHttpClient,
        inaraLimiter;
import 'package:edna/inara/inara_commander.dart'
    show InaraCommander, fetchInaraCommander, inaraAvatarAt, inaraAvatarImage;
import 'package:edna/inara/inara_topics.dart' show InaraTopic;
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
    // The events of the tests are of the day before: not too old to send.
    inaraNow = () => DateTime.utc(2026, 1, 2);
    addTearDown(() => inaraNow = DateTime.now);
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

    /// What Inara answers about the commander [name].
    Map<String, Object?> profileOf(
      final String name, {
      final int status = 200,
    }) => {
      'eventStatus': status,
      'eventData': {
        'userName': name,
        'commanderName': name,
        'inaraURL': 'https://inara.cz/elite/cmdr/1/',
      },
    };
    Object? asked(final int i) =>
        ((sent[i]['events']! as List).single as Map)['eventData'];
    String keyOf(final int i) =>
        (sent[i]['header']! as Map)['APIkey'] as String;

    test('a commander is asked for in one spelling', () async {
      answers = [profileOf('Kayahr')];
      for (final name in ['KAYAHR', 'kayahr', ' CMDR Kayahr ']) {
        expect((await fetchInaraCommander(name))!['name'], 'Kayahr');
      }
      expect(sent, hasLength(1));
      expect(asked(0), {'searchName': 'kayahr'});
    });

    test('a warning is no obstacle, another commander is', () async {
      answers = [profileOf('Kayahr', status: 202)];
      expect((await fetchInaraCommander('kayahr'))!['name'], 'Kayahr');
      for (final status in [200, 202]) {
        answers = [profileOf('Kayahra', status: status)];
        expect(await fetchInaraCommander('kaya$status'), isNull);
      }
    });

    test('the player is who their key belongs to', () async {
      answers = [profileOf('Kayahr')];
      expect(
        (await fetchInaraCommander('KAYAHR', own: true))!['name'],
        'Kayahr',
      );
      expect(asked(0), isEmpty);
      expect(sent, hasLength(1));
      // The key check has its answer already.
      await Inara().refreshProfile();
      expect(Inara().accountCommander, 'Kayahr');
      expect(sent, hasLength(1));
    });

    test('the player is searched for when the key is of another', () async {
      answers = [profileOf('Somebody Else')];
      expect(await fetchInaraCommander('Kayahr', own: true), isNull);
      expect(
        [asked(0), asked(1)],
        [
          isEmpty,
          {'searchName': 'kayahr'},
        ],
      );
    });

    test('after a refusal of the own key the generic one is used', () async {
      debugInaraBuiltInGenericApiKey = 'generic-after-refusal';
      addTearDown(() => debugInaraBuiltInGenericApiKey = null);
      final bodies = <Map<String, Object?>>[
        // As Inara refuses an invalid key: the header only.
        {
          'header': {'eventStatus': 400, 'eventStatusText': 'Invalid API key'},
        },
        {
          'header': {'eventStatus': 200},
          'events': [profileOf('Kayahr')],
        },
      ];
      inaraHttpClient = () => MockClient((final request) async {
        sent.add(jsonDecode(request.body) as Map<String, Object?>);
        return Response(jsonEncode(bodies[sent.length - 1]), 200);
      });
      final own = EdnaAppSettings().inaraApiKey!;
      addTearDown(inaraLimiter.reset);
      // Inara is given its rest, the generic key does not go around it.
      for (var i = 0; i < 2; i++) {
        await expectLater(
          fetchInaraCommander('Kayahr', own: true),
          throwsA(isA<ClientException>()),
        );
      }
      expect(sent, hasLength(1));
      expect(keyOf(0), own);

      inaraLimiter.reset();
      expect(
        (await fetchInaraCommander('Kayahr', own: true))!['name'],
        'Kayahr',
      );
      expect(keyOf(1), 'generic-after-refusal');
      expect(sent, hasLength(2));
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
    List<Map<String, Object?>> all(
      final InaraJournal journal,
      final String event, [
      final Map<String, Object?> fields = const {},
    ]) => [
      for (final e in journal.eventsOf(
        PlayerJournalEventRecord.fromJson(<String, Object?>{
          'event': event,
          'timestamp': '2026-01-01T10:00:00Z',
          ...fields,
        }),
      ))
        e.toJson(),
    ];

    Map<String, Object?>? of(
      final InaraJournal journal,
      final String event, [
      final Map<String, Object?> fields = const {},
    ]) => all(journal, event, fields).firstOrNull;

    const docked = <String, Object?>{
      'StarSystem': 'Sol',
      'StationName': 'Abraham Lincoln',
      'MarketID': 128016640,
    };

    test('a jump, the ranks and the statistics are handed over', () {
      final j = InaraJournal();
      expect(
        of(j, 'FSDJump', {
          'StarSystem': 'Deciat',
          'StarPos': <num>[12.5, -30.0, 44.0],
          'JumpDist': 12.5,
        }),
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

      // The ranks go with their progress, which the game writes next.
      expect(
        of(j, 'Rank', {
          'Combat': 8,
          'Trade': 4,
          'Explore': 5,
          'Soldier': 0,
          'Exobiologist': 2,
          'Empire': 2,
          'Federation': 3,
          'CQC': 1,
        }),
        isNull,
      );
      final ranks = of(j, 'Progress', {
        'Combat': 0,
        'Trade': 50,
        'Explore': 25,
        'Soldier': 0,
        'Exobiologist': 10,
        'Empire': 100,
        'Federation': 5,
        'CQC': 0,
      });
      expect(ranks?['eventName'], 'setCommanderRankPilot');
      expect((ranks?['eventData']! as List).take(3), <Object?>[
        <String, Object?>{
          'rankName': 'combat',
          'rankValue': 8,
          'rankProgress': 0,
        },
        <String, Object?>{
          'rankName': 'trade',
          'rankValue': 4,
          'rankProgress': 0.5,
        },
        <String, Object?>{
          'rankName': 'explore',
          'rankValue': 5,
          'rankProgress': 0.25,
        },
      ]);
      expect((ranks?['eventData']! as List), hasLength(8));
      expect(of(j, 'Promotion', {'Trade': 5})?['eventData'], <Object?>[
        <String, Object?>{
          'rankName': 'trade',
          'rankValue': 5,
          'rankProgress': 0,
        },
      ]);

      // The statistics go over as the journal writes them, without the fields
      // which say which event it was.
      final statistics = of(j, 'Statistics', {
        'Bank_Account': <String, Object?>{'Current': 100, 'Loans': 0},
      });
      expect(statistics?['eventName'], 'setCommanderGameStatistics');
      expect(statistics?['eventData'], <String, Object?>{
        'Bank_Account': <String, Object?>{'Current': 100, 'Loans': 0},
      });

      // What Inara has no event for stays at home.
      expect(of(j, 'LoadGame', {'Ship': 'Hauler'}), isNull);
      expect(of(j, 'Music', {'MusicTrack': 'Exploration'}), isNull);
    });

    test('friends made and lost in the game, nothing else', () {
      final j = InaraJournal();
      Map<String, Object?>? friend(final String status) =>
          of(j, 'Friends', {'Name': 'Kayahr', 'Status': status});
      expect(friend('Added'), <String, Object?>{
        'eventName': 'addCommanderFriend',
        'eventTimestamp': '2026-01-01T10:00:00Z',
        'eventData': <String, Object?>{
          'commanderName': 'Kayahr',
          'gamePlatform': 'pc',
        },
      });
      expect(friend('Lost')?['eventName'], 'delCommanderFriend');
      // Inara would send a friend request: not for coming online, nor for a
      // request still open in the game.
      for (final status in ['Online', 'Offline', 'Requested', 'Declined']) {
        expect(friend(status), isNull, reason: status);
      }
      expect(of(j, 'Friends', {'Status': 'Added'}), isNull);
    });

    test('the base of an operation is no station', () {
      const base = {
        'StarSystem': 'Benapus',
        'StationName': r'$Operations_Runner_Name:#index=1;',
        'StationName_Localised': 'Frontline Runner',
        'MarketID': 127000256,
      };
      final j = InaraJournal();
      expect(of(j, 'Docked', base), isNull);
      expect(of(j, 'Location', {...base, 'Docked': true})?['eventData'], {
        'starsystemName': 'Benapus',
      });
    });

    test('a docking is sent once per visit', () {
      final j = InaraJournal();
      expect(of(j, 'Docked', docked), <String, Object?>{
        'eventName': 'addCommanderTravelDock',
        'eventTimestamp': '2026-01-01T10:00:00Z',
        'eventData': <String, Object?>{
          'starsystemName': 'Sol',
          'stationName': 'Abraham Lincoln',
          'marketID': 128016640,
        },
      });
      // Undocked and docked again without leaving: the same visit.
      of(j, 'Undocked', {'MarketID': 128016640});
      expect(of(j, 'Docked', docked), isNull);
      of(j, 'SupercruiseEntry', {'StarSystem': 'Sol'});
      expect(of(j, 'Docked', docked), isNotNull);

      // The game starts docked: `Location` tells it, its `Docked` is the same.
      final location = of(j, 'Location', {
        ...docked,
        'Docked': true,
        'StarPos': <num>[0, 0, 0],
        'Body': 'Abraham Lincoln',
        'BodyType': 'Station',
      });
      expect(location?['eventData'], <String, Object?>{
        'starsystemName': 'Sol',
        'starsystemCoords': <num>[0, 0, 0],
        'stationName': 'Abraham Lincoln',
        'marketID': 128016640,
      });
      expect(of(j, 'Docked', docked), isNull);

      // A carrier jump moves the player and the carrier they are docked at.
      expect(
        of(j, 'CarrierJump', {
          'Docked': true,
          'StarSystem': 'Deciat',
          'StationName': 'X9Z-B0B',
          'MarketID': 3700000000,
          'StarPos': <num>[12.5, -30.0, 44.0],
        })?['eventData'],
        <String, Object?>{
          'starsystemName': 'Deciat',
          'stationName': 'X9Z-B0B',
          'marketID': 3700000000,
          'starsystemCoords': <num>[12.5, -30.0, 44.0],
        },
      );
      expect(
        of(j, 'Docked', {
          'StarSystem': 'Deciat',
          'StationName': 'X9Z-B0B',
          'MarketID': 3700000000,
        }),
        isNull,
      );
    });

    test('the ship, or the taxi, goes with the journey', () {
      final j = InaraJournal();
      const jump = <String, Object?>{'StarSystem': 'Deciat'};
      // Not known yet: left out.
      expect(of(j, 'FSDJump', jump)?['eventData'], <String, Object?>{
        'starsystemName': 'Deciat',
      });
      of(j, 'Loadout', {'Ship': 'Anaconda', 'ShipID': 7});
      // The fighter the player launches is not their ship.
      of(j, 'Loadout', {'Ship': 'independent_fighter', 'ShipID': 99});
      expect(of(j, 'FSDJump', jump)?['eventData'], <String, Object?>{
        'starsystemName': 'Deciat',
        'shipType': 'anaconda',
        'shipGameID': 7,
      });
      of(j, 'ShipyardSwap', {'ShipType': 'python', 'ShipID': 3});
      expect(
        of(j, 'Docked', docked)?['eventData'],
        containsPair('shipGameID', 3),
      );

      // A taxi: never the ship of the player.
      of(j, 'Disembark', {'SRV': false, 'Taxi': false});
      of(j, 'Embark', {'Taxi': true});
      final taxi = of(j, 'FSDJump', {...jump, 'Taxi': true})?['eventData'];
      expect(taxi, containsPair('isTaxiShuttle', true));
      expect(taxi, isNot(contains('shipType')));
      // Inara takes no taxi on a carrier jump, and the ship is not there.
      final carrier = of(j, 'CarrierJump', {
        ...jump,
        'Taxi': true,
        'StationName': 'X9Z-B0B',
      })?['eventData'];
      expect(carrier, isNot(contains('isTaxiShuttle')));
      expect(carrier, isNot(contains('shipType')));
      of(j, 'Disembark', {'Taxi': true});
      of(j, 'BookDropship', {'Cost': 0});
      of(j, 'Embark', {'Taxi': true});
      expect(
        of(j, 'FSDJump', {...jump, 'Taxi': true})?['eventData'],
        containsPair('isTaxiDropship', true),
      );
      of(j, 'DropshipDeploy', {'StarSystem': 'Deciat'});
      of(j, 'Embark', {'Taxi': false});
      expect(
        of(j, 'FSDJump', jump)?['eventData'],
        containsPair('shipType', 'python'),
      );
    });

    test('a body is named only on its surface', () {
      final j = InaraJournal();
      expect(
        of(j, 'Location', {
          'StarSystem': 'Sol',
          'Docked': false,
          'Body': 'Earth',
          'BodyType': 'Planet',
          'Latitude': 51.5,
          'Longitude': -0.1,
        })?['eventData'],
        <String, Object?>{
          'starsystemName': 'Sol',
          'starsystemBodyName': 'Earth',
          'starsystemBodyCoords': <num>[51.5, -0.1],
        },
      );
    });

    test('only the live galaxy', () {
      const jump = <String, Object?>{'StarSystem': 'Deciat'};
      final j = InaraJournal();
      of(j, 'Fileheader', {'gameversion': '4.2.0.0 Beta'});
      expect(of(j, 'FSDJump', jump), isNull);
      of(j, 'Fileheader', {'gameversion': '3.8.0.407'});
      expect(of(j, 'FSDJump', jump), isNull);
      of(j, 'Fileheader', {'gameversion': '4.5.0.0'});
      expect(of(j, 'FSDJump', jump), isNotNull);
      for (final mode in ['Operation', 'ProvingGrounds']) {
        of(j, 'GameModeChange', {'GameMode': mode});
        expect(of(j, 'FSDJump', jump), isNull);
        expect(of(j, 'Docked', docked), isNull);
      }
      of(j, 'GameModeChange', {'GameMode': 'MainGame'});
      expect(of(j, 'FSDJump', jump), isNotNull);
      // The docking in the Operation was no visit of the galaxy.
      expect(of(j, 'Docked', docked), isNotNull);
      expect(of(j, 'Location', {'StarSystem': 'Training'}), isNull);
    });
    test('credits once per session, and what the commander has', () {
      final j = InaraJournal();
      expect(of(j, 'LoadGame', {'Credits': 1200, 'Loan': 0}), {
        'eventName': 'setCommanderCredits',
        'eventTimestamp': '2026-01-01T10:00:00Z',
        'eventData': {'commanderCredits': 1200, 'commanderLoan': 0},
      });

      // The hold, the stolen part apart; the same again is no news.
      const cargo = {
        'Vessel': 'Ship',
        'Count': 5,
        'Inventory': [
          {'Name': 'gold', 'Count': 3, 'Stolen': 1},
          {'Name': 'drones', 'Count': 2, 'Stolen': 0},
        ],
      };
      expect(of(j, 'Cargo', cargo)?['eventData'], [
        {'itemName': 'gold', 'itemCount': 2},
        {'itemName': 'gold', 'itemCount': 1, 'isStolen': true},
        {'itemName': 'drones', 'itemCount': 2},
      ]);
      expect(of(j, 'Cargo', cargo), isNull);
      // `Cargo.json`, which the source attaches, when the event has none.
      final record =
          PlayerJournalEventRecord.fromJson({
              'event': 'Cargo',
              'timestamp': '2026-01-01T10:00:00Z',
              'Vessel': 'Ship',
              'Count': 1,
            })
            ..companion = {
              'Inventory': [
                {'Name': 'gold', 'Count': 1, 'Stolen': 0},
              ],
            };
      expect(j.eventsOf(record).single.data, [
        {'itemName': 'gold', 'itemCount': 1},
      ]);
      expect(of(j, 'Cargo', {'Vessel': 'SRV', 'Count': 0}), isNull);

      // The materials, all of them, after every change.
      expect(
        of(j, 'Materials', {
          'Raw': [
            {'Name': 'iron', 'Count': 10},
          ],
          'Manufactured': <Object?>[],
          'Encoded': <Object?>[],
        })?['eventData'],
        [
          {'itemName': 'iron', 'itemCount': 10},
        ],
      );
      expect(
        of(j, 'MaterialCollected', {
          'Category': 'Raw',
          'Name': 'iron',
          'Count': 2,
        })?['eventData'],
        [
          {'itemName': 'iron', 'itemCount': 12},
        ],
      );
      // A mission rewards a permit and materials at once.
      expect(
        all(j, 'MissionCompleted', {
          'PermitsAwarded': ['Alioth'],
          'MaterialsReward': [
            {'Name': 'iron', 'Category': 'Raw', 'Count': 1},
          ],
        }).map((e) => e['eventName']),
        ['addCommanderPermit', 'setCommanderInventoryMaterials'],
      );

      expect(
        of(j, 'StoredModules', {
          'StarSystem': 'Sol',
          'StationName': 'Abraham Lincoln',
          'MarketID': 128016640,
          'Items': [
            {
              'Name': '\$int_hyperdrive_size5_class5_name;',
              'StarSystem': 'Sol',
              'MarketID': 128016640,
              'BuyPrice': 5103950,
              'Hot': false,
              'EngineerModifications': 'FSD_LongRange',
              'Level': 5,
              'Quality': 1.0,
            },
            {'Name': '\$int_cargorack_size4_class1_name;', 'BuyPrice': 34328},
          ],
        })?['eventData'],
        [
          {
            'itemName': '\$int_hyperdrive_size5_class5_name;',
            'itemValue': 5103950,
            'isHot': false,
            'starsystemName': 'Sol',
            'marketID': 128016640,
            'stationName': 'Abraham Lincoln',
            'engineering': {
              'blueprintName': 'FSD_LongRange',
              'blueprintLevel': 5,
              'blueprintQuality': 1.0,
            },
          },
          {
            'itemName': '\$int_cargorack_size4_class1_name;',
            'itemValue': 34328,
          },
        ],
      );
    });

    test('engineers, powers and factions', () {
      final j = InaraJournal();
      expect(
        of(j, 'EngineerProgress', {
          'Engineers': [
            {'Engineer': 'Felicity Farseer', 'Progress': 'Unlocked', 'Rank': 5},
            {'Engineer': 'Tod McQuinn', 'Progress': 'Known'},
          ],
        })?['eventData'],
        [
          {
            'engineerName': 'Felicity Farseer',
            'rankStage': 'Unlocked',
            'rankValue': 5,
          },
          {'engineerName': 'Tod McQuinn', 'rankStage': 'Known'},
        ],
      );
      expect(
        of(j, 'EngineerProgress', {
          'Engineer': 'Elvira Martuuk',
          'Progress': 'Invited',
        })?['eventData'],
        {'engineerName': 'Elvira Martuuk', 'rankStage': 'Invited'},
      );

      // Merits name no rank: the rank of the power the player has.
      expect(
        of(j, 'PowerplayMerits', {'Power': 'Aisling Duval', 'TotalMerits': 9}),
        isNull,
      );
      expect(
        of(j, 'Powerplay', {
          'Power': 'Aisling Duval',
          'Rank': 12,
          'Merits': 100,
        })?['eventData'],
        {'powerName': 'Aisling Duval', 'rankValue': 12, 'meritsValue': 100},
      );
      expect(
        of(j, 'PowerplayMerits', {
          'Power': 'Aisling Duval',
          'TotalMerits': 120,
        })?['eventData'],
        {'powerName': 'Aisling Duval', 'rankValue': 12, 'meritsValue': 120},
      );
      expect(
        of(j, 'PowerplayLeave', {'Power': 'Aisling Duval'})?['eventData'],
        {'powerName': 'Aisling Duval', 'rankValue': -1},
      );

      expect(
        of(j, 'Reputation', {
          'Empire': 75.0,
          'Federation': -10.0,
        })?['eventData'],
        [
          {'majorfactionName': 'empire', 'majorfactionReputation': 0.75},
          {'majorfactionName': 'federation', 'majorfactionReputation': -0.1},
        ],
      );
      final jump = all(j, 'FSDJump', {
        'StarSystem': 'Deciat',
        'Factions': [
          {'Name': 'Deciat Blue Dragons', 'MyReputation': 50.0},
          {'Name': 'Kremainn Corp.'},
        ],
      });
      expect(jump.map((e) => e['eventName']), [
        'addCommanderTravelFSDJump',
        'setCommanderReputationMinorFaction',
      ]);
      expect(jump.last['eventData'], [
        {
          'minorfactionName': 'Deciat Blue Dragons',
          'minorfactionReputation': 0.5,
        },
      ]);
    });

    test('ships, their loadouts and the shipyard', () {
      final j = InaraJournal();
      const loadout = {
        'Ship': 'Anaconda',
        'ShipID': 7,
        'ShipName': 'Space Dad',
        'ShipIdent': 'SD-01',
        'HullValue': 100,
        'ModulesValue': 200,
        'Rebuy': 15,
        'MaxJumpRange': 40.5,
        'CargoCapacity': 32,
        'Modules': [
          {
            'Slot': 'FrameShiftDrive',
            'Item': 'int_hyperdrive_size5_class5',
            'On': true,
            'Priority': 0,
            'Health': 1.0,
            'Value': 5103950,
            'Engineering': {
              'BlueprintName': 'FSD_LongRange',
              'Level': 5,
              'Quality': 0.5,
              'ExperimentalEffect': 'special_fsd_heavy',
              'Modifiers': [
                {
                  'Label': 'Mass',
                  'Value': 26.0,
                  'OriginalValue': 20.0,
                  'LessIsGood': 1,
                },
                {'Label': 'DamageType', 'ValueStr': '\$Thermic;'},
              ],
            },
          },
        ],
      };
      final ship = all(j, 'Loadout', loadout);
      expect(ship.first['eventData'], {
        'shipType': 'anaconda',
        'shipGameID': 7,
        'shipName': 'Space Dad',
        'shipIdent': 'SD-01',
        'isCurrentShip': true,
        'shipHullValue': 100,
        'shipModulesValue': 200,
        'shipRebuyCost': 15,
        'shipMaxJumpRange': 40.5,
        'shipCargoCapacity': 32,
      });
      expect(ship.last['eventData'], {
        'shipType': 'anaconda',
        'shipGameID': 7,
        'shipLoadout': [
          {
            'slotName': 'FrameShiftDrive',
            'itemName': 'int_hyperdrive_size5_class5',
            'itemValue': 5103950,
            'itemHealth': 1.0,
            'isOn': true,
            'itemPriority': 0,
            'engineering': {
              'blueprintName': 'FSD_LongRange',
              'blueprintLevel': 5,
              'blueprintQuality': 0.5,
              'experimentalEffect': 'special_fsd_heavy',
              'modifiers': [
                {
                  'name': 'Mass',
                  'value': 26.0,
                  'originalValue': 20.0,
                  'lessIsGood': true,
                },
                {'name': 'DamageType', 'value': '\$Thermic;'},
              ],
            },
          },
        ],
      });
      // The game writes the same loadout again and again.
      expect(all(j, 'Loadout', loadout), isEmpty);
      // Not the fighter the player launches.
      expect(
        all(j, 'Loadout', {'Ship': 'independent_fighter', 'ShipID': 9}),
        isEmpty,
      );

      // A swap at a station: the old ship stays there.
      of(j, 'Docked', {
        'StarSystem': 'Sol',
        'StationName': 'Abraham Lincoln',
        'MarketID': 128016640,
      });
      final swap = all(j, 'ShipyardSwap', {
        'ShipType': 'python',
        'ShipID': 3,
        'StoreOldShip': 'Anaconda',
        'StoreShipID': 7,
      });
      expect(swap.map((e) => e['eventData']), [
        {
          'shipType': 'anaconda',
          'shipGameID': 7,
          'starsystemName': 'Sol',
          'stationName': 'Abraham Lincoln',
          'marketID': 128016640,
        },
        {'shipType': 'python', 'shipGameID': 3, 'isCurrentShip': true},
      ]);
      expect(
        all(j, 'ShipyardBuy', {
          'ShipType': 'hauler',
          'SellOldShip': 'Python',
          'SellShipID': 3,
        }).single,
        containsPair('eventName', 'delCommanderShip'),
      );
      for (final name in ['ShipyardNew', 'ShipRedeemed']) {
        expect(of(j, name, {'ShipType': 'hauler', 'NewShipID': 8}), {
          'eventName': 'addCommanderShip',
          'eventTimestamp': '2026-01-01T10:00:00Z',
          'eventData': {'shipType': 'hauler', 'shipGameID': 8},
        });
      }
      expect(
        of(j, 'SellShipOnRebuy', {
          'ShipType': 'sidewinder',
          'SellShipId': 2,
        })?['eventData'],
        {'shipType': 'sidewinder', 'shipGameID': 2},
      );
      expect(
        of(j, 'SetUserShipName', {
          'Ship': 'hauler',
          'ShipID': 8,
          'UserShipName': 'Box',
          'UserShipId': 'BX-01',
        })?['eventData'],
        {
          'shipType': 'hauler',
          'shipGameID': 8,
          'shipName': 'Box',
          'shipIdent': 'BX-01',
        },
      );

      // Crew in the ship of another commander: not the player's.
      of(j, 'JoinACrew', {'Captain': 'Kayahr'});
      expect(all(j, 'Loadout', {...loadout, 'ShipName': 'Other'}), isEmpty);
      expect(of(j, 'Cargo', {'Vessel': 'Ship', 'Count': 0}), isNull);
      of(j, 'QuitACrew', {'Captain': 'Kayahr'});
    });

    test('missions, from the station they were taken at', () {
      final j = InaraJournal();
      of(j, 'Docked', {
        'StarSystem': 'Inara',
        'StationName': 'Koontz Port',
        'MarketID': 1,
      });
      expect(
        of(j, 'MissionAccepted', {
          'Faction': 'Inara Crimson Vision Network',
          'Name': 'Mission_Massacre_Legal_Military',
          'TargetType': r'$MissionUtil_FactionTag_Pirate;',
          'TargetFaction': 'Social Warnones Resistance',
          'KillCount': 16,
          'DestinationSystem': 'HIP 15415',
          'Expiry': '2017-07-18T10:48:33Z',
          'Influence': '+++++',
          'Reputation': '+++',
          'MissionID': 170577201,
        })?['eventData'],
        {
          'missionName': 'Mission_Massacre_Legal_Military',
          'missionGameID': 170577201,
          'starsystemNameOrigin': 'Inara',
          'stationNameOrigin': 'Koontz Port',
          'missionExpiry': '2017-07-18T10:48:33Z',
          'influenceGain': '+++++',
          'reputationGain': '+++',
          'minorfactionNameOrigin': 'Inara Crimson Vision Network',
          'starsystemNameTarget': 'HIP 15415',
          'minorfactionNameTarget': 'Social Warnones Resistance',
          'targetType': r'$MissionUtil_FactionTag_Pirate;',
          'killCount': 16,
        },
      );
      final done = all(j, 'MissionCompleted', {
        'MissionID': 171735583,
        'Reward': 12000,
        'CommodityReward': [
          {'Name': 'Bromellite', 'Count': 2},
        ],
        'FactionEffects': [
          {
            'Faction': 'Inara Nexus',
            'Influence': [
              {'SystemAddress': 1, 'Influence': '++'},
              {'SystemAddress': 2, 'Influence': '++++'},
            ],
            'Reputation': '++',
          },
          {'Faction': '', 'Influence': <Object?>[]},
        ],
      });
      expect(done.single['eventData'], {
        'missionGameID': 171735583,
        'rewardCredits': 12000,
        'rewardCommodities': [
          {'itemName': 'Bromellite', 'itemCount': 2},
        ],
        'minorfactionEffects': [
          {
            'minorfactionName': 'Inara Nexus',
            'influenceGain': '++++',
            'reputationGain': '++',
          },
        ],
      });
      expect(of(j, 'MissionFailed', {'MissionID': 5}), {
        'eventName': 'setCommanderMissionFailed',
        'eventTimestamp': '2026-01-01T10:00:00Z',
        'eventData': {'missionGameID': 5},
      });
      expect(
        of(j, 'MissionAbandoned', {'MissionID': 6})?['eventName'],
        'setCommanderMissionAbandoned',
      );
    });

    test('the combat log, in the system it happened in', () {
      final j = InaraJournal();
      // Not knowing where: nothing.
      expect(of(j, 'PVPKill', {'Victim': 'Kayahr'}), isNull);
      of(j, 'FSDJump', {'StarSystem': 'Lave'});
      expect(of(j, 'PVPKill', {'Victim': 'Kayahr'})?['eventData'], {
        'starsystemName': 'Lave',
        'opponentName': 'Kayahr',
      });
      expect(
        of(j, 'Died', {
          'Killers': [
            {'Name': 'Cmdr Narkoleptik'},
            {'Name': 'Cmdr Almara Potrhla'},
          ],
        })?['eventData'],
        {
          'starsystemName': 'Lave',
          'wingOpponentNames': ['Cmdr Narkoleptik', 'Cmdr Almara Potrhla'],
        },
      );
      expect(of(j, 'Died', {'KillerShip': 'viper'})?['eventData'], {
        'starsystemName': 'Lave',
        'opponentName': 'viper',
      });
      // A collision: Inara logs no fight without an opponent.
      expect(of(j, 'Died', {}), isNull);
      expect(
        of(j, 'Interdicted', {
          'Submitted': true,
          'Interdictor': 'White Rabbit',
          'IsPlayer': true,
        })?['eventData'],
        {
          'starsystemName': 'Lave',
          'opponentName': 'White Rabbit',
          'isPlayer': true,
          'isSubmit': true,
        },
      );
      expect(
        of(j, 'Interdiction', {
          'Success': false,
          'IsPlayer': false,
          'Faction': 'Lave Radio',
        })?['eventData'],
        {
          'starsystemName': 'Lave',
          'opponentName': 'Lave Radio',
          'isPlayer': false,
          'isSuccess': false,
        },
      );
      expect(
        of(j, 'EscapeInterdiction', {
          'IsPlayer': false,
          'IsThargoid': true,
        })?['eventData'],
        {
          'starsystemName': 'Lave',
          'opponentName': 'Thargoid',
          'isPlayer': false,
        },
      );
    });

    test('community goals: the part of the player only', () {
      final j = InaraJournal();
      const goals = {
        'CurrentGoals': [
          {
            'CGID': 726,
            'Title': 'Alliance Research Initiative',
            'PlayerContribution': 562,
            'PlayerPercentileBand': 50,
            'PlayerInTopRank': false,
            'Bonus': 200000,
          },
        ],
      };
      expect(all(j, 'CommunityGoal', goals), [
        {
          'eventName': 'setCommanderCommunityGoalProgress',
          'eventTimestamp': '2026-01-01T10:00:00Z',
          'eventData': {
            'communitygoalGameID': 726,
            'contribution': 562,
            'percentileBand': 50,
            'percentileBandReward': 200000,
            'isTopRank': false,
          },
        },
      ]);
      expect(all(j, 'CommunityGoal', goals), isEmpty);
    });

    test('suit loadouts and the ship locker', () {
      final j = InaraJournal();
      const suit = {
        'SuitID': 1700315870155528,
        'SuitName': 'utilitysuit_class3',
        'SuitMods': ['suit_backpackcapacity'],
        'LoadoutID': 4293000004,
        'LoadoutName': 'Scavenging',
        'Modules': [
          {
            'SlotName': 'PrimaryWeapon1',
            'SuitModuleID': 1700214103674125,
            'ModuleName': 'wpn_m_sniper_plasma_charged',
            'Class': 4,
            'WeaponMods': ['scope'],
          },
        ],
      };
      expect(of(j, 'SuitLoadout', suit)?['eventData'], {
        'loadoutGameID': 4293000004,
        'loadoutName': 'Scavenging',
        'suitGameID': 1700315870155528,
        'suitType': 'utilitysuit_class3',
        'suitMods': ['suit_backpackcapacity'],
        'suitLoadout': [
          {
            'slotName': 'PrimaryWeapon1',
            'itemName': 'wpn_m_sniper_plasma_charged',
            'itemClass': 4,
            'itemGameID': 1700214103674125,
            'engineering': [
              {'blueprintName': 'scope'},
            ],
          },
        ],
      });
      // Written whenever the player changes suits: no news.
      expect(of(j, 'SuitLoadout', suit), isNull);
      expect(
        of(j, 'RenameSuitLoadout', {
          'LoadoutID': 4293000004,
          'LoadoutName': 'Mining',
        })?['eventData'],
        {'loadoutGameID': 4293000004, 'loadoutName': 'Mining'},
      );
      expect(
        of(j, 'DeleteSuitLoadout', {'LoadoutID': 4293000004})?['eventName'],
        'delCommanderSuitLoadout',
      );

      // The locker, from the event or from ShipLocker.json.
      final record =
          PlayerJournalEventRecord.fromJson({
              'event': 'ShipLocker',
              'timestamp': '2026-01-01T10:00:00Z',
            })
            ..companion = {
              'Items': [
                {'Name': 'suitschematic', 'Count': 6},
              ],
              'Components': <Object?>[],
              'Data': <Object?>[],
              'Consumables': [
                {'Name': 'healthpack', 'Count': 2},
              ],
            };
      final locker = [for (final e in j.eventsOf(record)) e.toJson()];
      expect(locker.map((e) => e['eventName']), [
        'resetCommanderInventory',
        'setCommanderInventory',
      ]);
      expect(locker.last['eventData'], [
        {
          'itemName': 'suitschematic',
          'itemCount': 6,
          'itemType': 'Items',
          'itemLocation': 'ShipLocker',
        },
        {
          'itemName': 'healthpack',
          'itemCount': 2,
          'itemType': 'Consumables',
          'itemLocation': 'ShipLocker',
        },
      ]);
      expect(j.eventsOf(record), isEmpty);
    });

    test('the fleet and ship transfers', () {
      final j = InaraJournal();
      final fleet = all(j, 'StoredShips', {
        'StarSystem': 'Sol',
        'StationName': 'Abraham Lincoln',
        'MarketID': 128016640,
        'ShipsHere': [
          {'ShipID': 2, 'ShipType': 'Asp', 'Name': 'Wanderer', 'Hot': false},
        ],
        'ShipsRemote': [
          {
            'ShipID': 3,
            'ShipType': 'python',
            'StarSystem': 'Lave',
            'ShipMarketID': 7,
            'Hot': false,
          },
          {'ShipID': 4, 'ShipType': 'hauler', 'InTransit': true, 'Hot': false},
        ],
      });
      expect(fleet.map((e) => e['eventData']), [
        {
          'shipType': 'asp',
          'shipGameID': 2,
          'shipName': 'Wanderer',
          'isHot': false,
          'starsystemName': 'Sol',
          'stationName': 'Abraham Lincoln',
          'marketID': 128016640,
        },
        {
          'shipType': 'python',
          'shipGameID': 3,
          'isHot': false,
          'starsystemName': 'Lave',
          'marketID': 7,
        },
        {'shipType': 'hauler', 'shipGameID': 4, 'isHot': false},
      ]);
      // The transfer goes to where the player is.
      expect(
        of(j, 'ShipyardTransfer', {'ShipType': 'Python', 'ShipID': 3}),
        isNull,
      );
      of(j, 'Docked', {
        'StarSystem': 'Sol',
        'StationName': 'Abraham Lincoln',
        'MarketID': 128016640,
      });
      expect(
        of(j, 'ShipyardTransfer', {
          'ShipType': 'Python',
          'ShipID': 3,
          'TransferTime': 2262,
        })?['eventData'],
        {
          'shipType': 'python',
          'shipGameID': 3,
          'starsystemName': 'Sol',
          'stationName': 'Abraham Lincoln',
          'marketID': 128016640,
          'transferTime': 2262,
        },
      );
    });

    test('landings by the player, not a recalled ship', () {
      final j = InaraJournal();
      const touchdown = {
        'PlayerControlled': true,
        'Taxi': false,
        'StarSystem': 'Gateway',
        'Body': "Saunder's Rock",
        'OnPlanet': true,
        'Latitude': 54.79665,
        'Longitude': -99.498253,
      };
      expect(of(j, 'Touchdown', touchdown)?['eventData'], {
        'starsystemName': 'Gateway',
        'starsystemBodyName': "Saunder's Rock",
        'starsystemBodyCoords': [54.79665, -99.498253],
      });
      expect(
        of(j, 'Touchdown', {...touchdown, 'PlayerControlled': false}),
        isNull,
      );
      expect(
        of(j, 'DropshipDeploy', {
          'StarSystem': 'Gateway',
          'Body': 'Gateway 1',
        })?['eventData'],
        {
          'starsystemName': 'Gateway',
          'starsystemBodyName': 'Gateway 1',
          'isTaxiDropship': true,
        },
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

    test(
      'of a state, only the newest goes; nothing older than 30 days',
      () async {
        answers = <Map<String, Object?>>[
          <String, Object?>{
            'eventStatus': 200,
            'eventData': <String, Object?>{'commanderName': 'telemund ac'},
          },
        ];
        EdnaAppSettings()
          ..inaraSendData = true
          ..inaraSentUntil = DateTime.utc(2025, 1, 1);
        inaraNow = () => DateTime.utc(2026, 1, 31, 10, 5);
        List<Object?> uploaded() => [
          for (final batch in sent)
            for (final event in batch['events']! as List)
              if ((event as Map)['eventName'] != 'getCommanderProfile')
                [event['eventName'], event['eventData']],
        ];
        Map<String, Object?> cargo(final int count, final String at) => {
          'event': 'Cargo',
          'timestamp': at,
          'Vessel': 'Ship',
          'Count': count,
          'Inventory': [
            {'Name': 'gold', 'Count': count, 'Stolen': 0},
          ],
        };
        final journal = _FakeJournal();
        Inara().listenTo(journal);
        journal
          ..emit(_commander)
          // 30 days and a minute before "now": too old.
          ..emit(_jump)
          ..emit(cargo(1, '2026-01-31T10:00:00Z'))
          ..emit(cargo(2, '2026-01-31T10:01:00Z'))
          ..emit({..._shutdown, 'timestamp': '2026-01-31T10:02:00Z'});
        await until(() => uploaded().isNotEmpty);
        expect(uploaded(), [
          [
            'setCommanderInventoryCargo',
            [
              {'itemName': 'gold', 'itemCount': 2},
            ],
          ],
        ]);
      },
    );

    test('only the topics the player lets go', () async {
      answers = <Map<String, Object?>>[
        <String, Object?>{
          'eventStatus': 200,
          'eventData': <String, Object?>{'commanderName': 'telemund ac'},
        },
      ];
      EdnaAppSettings()
        ..inaraSendData = true
        ..inaraSentUntil = DateTime.utc(2026, 1, 1, 9)
        ..inaraTopicsOff = {InaraTopic.travel};
      await settle();
      List<Object?> uploaded() => [
        for (final batch in sent)
          for (final event in batch['events']! as List)
            if ((event as Map)['eventName'] != 'getCommanderProfile')
              event['eventName'],
      ];
      final journal = _FakeJournal();
      Inara().listenTo(journal);
      journal
        ..emit(_commander)
        ..emit(_jump)
        ..emit({
          'event': 'PVPKill',
          'timestamp': '2026-01-01T10:01:00Z',
          'Victim': 'Kayahr',
        })
        ..emit(_shutdown);
      await until(() => uploaded().isNotEmpty);
      expect(uploaded(), ['addCommanderCombatKill']);
    });

    test('what waited over a restart goes only if it still may', () async {
      EdnaAppSettings()
        ..inaraSendData = true
        ..inaraSentUntil = DateTime.utc(2026, 1, 1, 9)
        ..inaraTopicsOff = {};
      await settle();
      final journal = _FakeJournal();
      Inara().listenTo(journal);
      journal
        ..emit(_commander)
        ..emit(_jump)
        ..emit({
          'event': 'PVPKill',
          'timestamp': '2026-01-01T10:01:00Z',
          'Victim': 'Kayahr',
        });
      await settle();
      List<Object?> waiting() => [
        for (final e in (Inara().toCheckpoint()! as Map)['pending'] as List)
          (e as Map)['eventName'],
      ];
      expect(waiting(), [
        'addCommanderTravelFSDJump',
        'addCommanderCombatKill',
      ]);
      final saved = jsonEncode(Inara().toCheckpoint());

      EdnaAppSettings().inaraTopicsOff = {InaraTopic.travel};
      await settle();
      // Nor does it go if the choice was made while it waited here.
      answers = <Map<String, Object?>>[
        <String, Object?>{
          'eventStatus': 200,
          'eventData': <String, Object?>{'commanderName': 'telemund ac'},
        },
      ];
      List<Object?> uploaded() => [
        for (final batch in sent)
          for (final event in batch['events']! as List)
            if ((event as Map)['eventName'] != 'getCommanderProfile')
              event['eventName'],
      ];
      inaraLimiter.reset();
      await Inara().refreshProfile();
      inaraLimiter.reset();
      journal.emit(_shutdown);
      await until(() => uploaded().isNotEmpty);
      expect(uploaded(), ['addCommanderCombatKill']);

      EdnaAppSettings().inaraSentUntil = DateTime.utc(2026, 1, 1, 9);
      Inara()
        ..listenTo(_FakeJournal())
        ..resume(jsonDecode(saved));
      expect(waiting(), ['addCommanderCombatKill']);
      EdnaAppSettings().inaraSendData = false;
      await settle();
      Inara()
        ..listenTo(_FakeJournal())
        ..resume(jsonDecode(saved));
      expect(waiting(), isEmpty);
    });

    test('a batch under way stays with its commander', () async {
      EdnaAppSettings()
        ..inaraSendData = true
        ..inaraSentUntil = DateTime.utc(2026, 1, 1, 9);
      inaraLimiter.reset();
      final answer = Completer<void>();
      addTearDown(() => answer.isCompleted ? null : answer.complete());
      final client = inaraHttpClient;
      var sending = false;
      answers = <Map<String, Object?>>[
        <String, Object?>{
          'eventStatus': 200,
          'eventData': <String, Object?>{'commanderName': 'telemund ac'},
        },
      ];
      inaraHttpClient = () => MockClient((final request) async {
        if (request.body.contains('FSDJump')) {
          sending = true;
          await answer.future;
        }
        final copy = Request(request.method, request.url)..body = request.body;
        return Response.fromStream(await client().send(copy));
      });
      List<Object?> waiting() =>
          (Inara().toCheckpoint()! as Map)['pending'] as List;
      final journal = _FakeJournal();
      Inara().listenTo(journal);
      journal
        ..emit(_commander)
        ..emit(_jump)
        ..emit(_shutdown);
      await until(() => sending);
      expect(sending, isTrue);
      expect(waiting(), hasLength(1), reason: 'not sent yet');
      // The same name, but a new career.
      journal.emit({..._commander, 'FID': 'F43'});
      await settle();
      expect(waiting(), isEmpty);
      journal.emit({..._commander, 'Name': 'Jameson', 'FID': 'F1'});
      await settle();
      expect(waiting(), isEmpty);
      answer.complete();
      await settle();
    });

    test('while Inara is given a rest, the events wait for it', () async {
      answers = <Map<String, Object?>>[
        <String, Object?>{
          'eventStatus': 200,
          'eventData': <String, Object?>{'commanderName': 'telemund ac'},
        },
      ];
      EdnaAppSettings()
        ..inaraSendData = true
        ..inaraSentUntil = DateTime.utc(2026, 1, 1, 9);
      // No gap left over from the tests before.
      inaraLimiter.reset();
      addTearDown(inaraLimiter.reset);
      bool jumped() => sent.any(
        (b) => (b['events']! as List).any(
          (e) => (e as Map)['eventName'] == 'addCommanderTravelFSDJump',
        ),
      );
      final journal = _FakeJournal();
      Inara().listenTo(journal);
      // The key is checked first (a new key lifts any pause), then Inara
      // fails and is given an hour.
      journal.emit(_commander);
      // The cache of Inara's answers is a database: slow on a busy machine.
      // The match must be this test's: `Inara` keeps the last one.
      bool checked() =>
          Inara().commanderMatch == CommanderMatch.match &&
          sent.any(
            (b) => (b['events']! as List).any(
              (e) => (e as Map)['eventName'] == 'getCommanderProfile',
            ),
          );
      for (var i = 0; i < 100 && !checked(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(Inara().commanderMatch, CommanderMatch.match);
      inaraLimiter.blockUntil(DateTime.now().add(const Duration(hours: 1)));
      journal
        ..emit(_jump)
        ..emit(_shutdown);
      await settle();
      expect(jumped(), isFalse);

      // The rest is over: what waited goes now, nothing of it was lost.
      inaraLimiter.reset();
      journal.emit({..._shutdown, 'timestamp': '2026-01-01T10:11:00Z'});
      await until(jumped);
      expect(jumped(), isTrue);
      journal.dispose();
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
