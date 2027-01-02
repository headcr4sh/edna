import 'dart:convert';

import 'package:edna/app_settings.dart';
import 'package:edna/eddn/eddn_messages.dart';
import 'package:edna/eddn/eddn_upload.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import '../mock_preferences.dart';

String now() => DateTime.now().toUtc().toIso8601String();

const sol = {
  'StarSystem': 'Sol',
  'SystemAddress': 10477373803,
  'StarPos': [0.0, 0.0, 0.0],
};

Map<String, dynamic> e(
  final String event, [
  final Map<String, dynamic> f = const {},
]) => {'timestamp': '2030-01-01T10:00:00Z', 'event': event, ...f};

/// A builder which knows the game and that the player is in Sol.
EddnMessageBuilder inSol() => EddnMessageBuilder()
  ..apply(e('Fileheader', {'gameversion': '4.0.0.1904', 'build': 'r1 '}))
  ..apply(
    e('LoadGame', {'Commander': 'Jameson', 'Horizons': true, 'Odyssey': true}),
  )
  ..apply(e('Location', {...sol, 'Docked': false}));

void main() {
  group('journal/1', () {
    test('a jump without anything personal', () {
      final m = inSol()
          .apply(
            e('FSDJump', {
              'StarSystem': 'Alpha Centauri',
              'SystemAddress': 1,
              'StarPos': [3.0, -0.1, 3.2],
              'JumpDist': 4.4,
              'FuelUsed': 0.3,
              'FuelLevel': 31.2,
              'BoostUsed': 0,
              'SystemEconomy_Localised': 'Industrial',
              'SystemEconomy': r'$economy_Industrial;',
              'Factions': [
                {
                  'Name': 'Hutton Orbital Truckers',
                  'MyReputation': 12.5,
                  'HappiestSystem': 'x',
                  'Influence': 0.5,
                  'ActiveStates': [
                    {'State': 'Boom', 'State_Localised': 'Boom'},
                  ],
                },
              ],
            }),
          )
          .single;
      expect(m.schema, EddnSchema.journal);
      final msg = m.message;
      for (final k in [
        'JumpDist',
        'FuelUsed',
        'FuelLevel',
        'BoostUsed',
        'SystemEconomy_Localised',
      ]) {
        expect(msg.containsKey(k), isFalse, reason: k);
      }
      expect(msg['SystemEconomy'], r'$economy_Industrial;');
      final faction = (msg['Factions'] as List).single as Map;
      expect(
        faction.keys,
        unorderedEquals(['Name', 'Influence', 'ActiveStates']),
      );
      expect(((faction['ActiveStates'] as List).single as Map).keys, ['State']);
      expect(msg['horizons'], isTrue);
      expect(msg['odyssey'], isTrue);
    });

    test('a docking is completed with the position of the system', () {
      final m = inSol()
          .apply(
            e('Docked', {
              'StarSystem': 'Sol',
              'SystemAddress': 10477373803,
              'StationName': 'Abraham Lincoln',
              'MarketID': 128016640,
              'Wanted': true,
              'ActiveFine': true,
              'CockpitBreach': false,
            }),
          )
          .single;
      expect(m.message['StarPos'], [0.0, 0.0, 0.0]);
      expect(m.message.containsKey('Wanted'), isFalse);
      expect(m.message.containsKey('ActiveFine'), isFalse);
      expect(m.message.containsKey('CockpitBreach'), isFalse);
    });

    test('a scan of another system is not completed but left out', () {
      final b = inSol();
      expect(
        b.apply(
          e('Scan', {'BodyName': 'X 1', 'StarSystem': 'X', 'SystemAddress': 5}),
        ),
        isEmpty,
      );
      final signals = b
          .apply(
            e('SAASignalsFound', {
              'BodyName': 'Earth',
              'SystemAddress': 10477373803,
            }),
          )
          .single;
      expect(signals.message['StarSystem'], 'Sol');
      // Nothing known of where the player is: nothing to complete with.
      expect(
        EddnMessageBuilder().apply(e('Docked', {'StarSystem': 'Sol'})),
        isEmpty,
      );
    });
  });

  group('systems around the player', () {
    const near = {
      'StarSystem': 'Barnard\'s Star',
      'SystemAddress': 2,
      'StarPos': [-3.0, 1.0, 5.0],
    };
    const far = {
      'StarSystem': 'Colonia',
      'SystemAddress': 3,
      'StarPos': [-9530.5, -910.3, 19808.1],
    };

    test('an event of a system of the route is completed', () {
      final b = inSol()
        ..apply(
          e('NavRoute'),
          companion: {
            'Route': [
              {...sol, 'StarClass': 'G'},
              {...near, 'StarClass': 'M'},
            ],
          },
        );
      final m = b
          .apply(
            e('FSSBodySignals', {
              'SystemAddress': 2,
              'BodyName': 'Barnard\'s Star 1',
              'BodyID': 1,
              'Signals': <Object?>[],
            }),
          )
          .single
          .message;
      expect(m['StarSystem'], "Barnard's Star");
      expect(m['StarPos'], [-3.0, 1.0, 5.0]);
      // A name which does not go with the address: left out.
      expect(
        b.apply(
          e('CodexEntry', {'SystemAddress': 2, 'System': 'Sol', 'EntryID': 1}),
        ),
        isEmpty,
      );
    });

    test('only the sphere around the player is kept, and the route', () {
      final b = inSol()
        ..apply(e('FSDJump', near))
        ..apply(e('FSDJump', far));
      expect(b.known.keys, [3]);
      b
        ..apply(
          e('NavRoute'),
          companion: {
            'Route': [
              {...far, 'StarClass': 'K'},
              {...sol, 'StarClass': 'G'},
            ],
          },
        )
        ..apply(e('FSDJump', far));
      expect(b.known.keys, unorderedEquals([3, sol['SystemAddress']]));
      b
        ..apply(e('NavRouteClear'))
        ..apply(e('FSDJump', far));
      expect(b.known.keys, [3]);
    });
  });

  group('fsssignaldiscovered/1', () {
    Map<String, dynamic> signal(
      final String name, {
      final int address = 7,
      final Map<String, dynamic> more = const {},
    }) => e('FSSSignalDiscovered', {
      'SystemAddress': address,
      'SignalName': name,
      'SignalName_Localised': name,
      'TimeRemaining': 900.0,
      ...more,
    });

    const next = {
      'StarSystem': 'Next',
      'SystemAddress': 7,
      'StarPos': [1.0, 2.0, 3.0],
    };

    test('a run before the jump goes with the system jumped to', () {
      final b = inSol();
      expect(b.apply(signal('Alpha')), isEmpty);
      expect(b.apply(signal('Stale', address: 99)), isEmpty);
      expect(b.apply(signal('Beta')), isEmpty);
      final messages = b.apply(e('FSDJump', next));
      expect(messages, hasLength(2));
      final m = messages.first;
      expect(m.schema, EddnSchema.fssSignalDiscovered);
      expect(m.message['StarSystem'], 'Next');
      expect(m.message['StarPos'], [1.0, 2.0, 3.0]);
      final signals = (m.message['signals'] as List)
          .cast<Map<String, dynamic>>();
      expect(signals.map((s) => s['SignalName']), ['Alpha', 'Beta']);
      for (final s in signals) {
        expect(
          s.keys,
          unorderedEquals(['timestamp', 'SignalName']),
          reason: 'no event, address, time remaining or localised name',
        );
      }
    });

    test('a run with a mission target is not sent', () {
      final b = inSol()
        ..apply(e('FSDJump', next))
        ..apply(signal('Alpha'))
        ..apply(signal('USS', more: {'USSType': r'$USS_Type_MissionTarget;'}));
      expect(b.apply(e('Music', {'MusicTrack': 'x'})), isEmpty);
    });
  });

  test('fcmaterials_journal/1 from FCMaterials.json', () {
    final m = inSol()
        .apply(
          e('FCMaterials', {'MarketID': 3700000000}),
          companion: {
            'timestamp': '2030-01-01T10:00:00Z',
            'event': 'FCMaterials',
            'MarketID': 3700000000,
            'CarrierName': 'BAR',
            'CarrierID': 'X9Z-B0B',
            'Items': [
              {
                'id': 128961533,
                'Name': r'$compactlibrary_name;',
                'Name_Localised': 'Compact Library',
                'Price': 4500,
                'Stock': 0,
                'Demand': 10,
              },
            ],
          },
        )
        .single;
    expect(m.schema, EddnSchema.fcMaterials);
    expect(m.message['CarrierID'], 'X9Z-B0B');
    expect(((m.message['Items'] as List).single as Map).keys, [
      'id',
      'Name',
      'Price',
      'Stock',
      'Demand',
    ]);
    expect(m.message['horizons'], isTrue);
  });

  test('a codex entry without a body E.D.N.A. cannot vouch for', () {
    final m = inSol()
        .apply(
          e('CodexEntry', {
            'EntryID': 1,
            'System': 'Sol',
            'SystemAddress': sol['SystemAddress'],
            'BodyID': 4,
            'IsNewEntry': true,
          }),
        )
        .single
        .message;
    expect(m.containsKey('BodyID'), isFalse);
    expect(m.containsKey('IsNewEntry'), isFalse);
    expect(m['StarPos'], [0.0, 0.0, 0.0]);
  });

  test('commodity/3 from Market.json', () {
    final b = inSol();
    final market = {
      'timestamp': '2030-01-01T10:00:00Z',
      'MarketID': 128016640,
      'StationName': 'Abraham Lincoln',
      'StationType': 'Orbis',
      'StarSystem': 'Sol',
      'Items': [
        {
          'id': 1,
          'Name': r'$gold_name;',
          'Name_Localised': 'Gold',
          'Category': r'$MARKET_category_metals;',
          'BuyPrice': 9000,
          'SellPrice': 8800,
          'MeanPrice': 9100,
          'StockBracket': 2,
          'DemandBracket': 0,
          'Stock': 100,
          'Demand': 0,
          'Producer': true,
        },
        {
          'Name': r'$drones_name;',
          'Category': r'$MARKET_category_NonMarketable;',
          'BuyPrice': 101,
        },
      ],
    };
    final m = b
        .apply(e('Market', {'MarketID': 128016640}), companion: market)
        .single;
    expect(m.schema, EddnSchema.commodity);
    expect(m.message['stationName'], 'Abraham Lincoln');
    // The README asks for it to be removed, though the schema knows it.
    expect(m.message.containsKey('stationType'), isFalse);
    final c = (m.message['commodities'] as List).single as Map;
    expect(c, {
      'name': 'gold',
      'meanPrice': 9100,
      'buyPrice': 9000,
      'stock': 100,
      'stockBracket': 2,
      'sellPrice': 8800,
      'demand': 0,
      'demandBracket': 0,
      'statusFlags': ['Producer'],
    });
    // Market.json of another station: nothing.
    expect(b.apply(e('Market', {'MarketID': 1}), companion: market), isEmpty);
  });

  test('outfitting/2, shipyard/2 and navroute/1', () {
    final b = inSol();
    const station = {'MarketID': 7, 'StationName': 'S', 'StarSystem': 'Sol'};
    final outfitting = b
        .apply(
          e('Outfitting', {'MarketID': 7}),
          companion: {
            ...station,
            'Items': [
              {'Name': 'hpt_pulselaser_fixed_small'},
              {'Name': 'int_planetapproachsuite'},
              {'Name': 'sidewinder_armour_grade1'},
              {'Name': 'int_hyperdrive_size2_class1'},
              {'Name': 'decal_something'},
            ],
          },
        )
        .single;
    expect(outfitting.message['modules'], [
      'hpt_pulselaser_fixed_small',
      'sidewinder_armour_grade1',
      'int_hyperdrive_size2_class1',
    ]);
    final shipyard = b
        .apply(
          e('Shipyard', {'MarketID': 7}),
          companion: {
            ...station,
            'AllowCobraMkIV': false,
            'PriceList': [
              {'ShipType': 'sidewinder', 'ShipPrice': 1},
              {'ShipType': 'eagle'},
            ],
          },
        )
        .single;
    expect(shipyard.message['ships'], ['sidewinder', 'eagle']);
    expect(shipyard.message['allowCobraMkIV'], isFalse);
    final route = b
        .apply(
          e('NavRoute'),
          companion: {
            'Route': [
              {...sol, 'StarClass': 'G'},
              {
                'StarSystem': 'B',
                'SystemAddress': 2,
                'StarPos': [1, 2, 3],
                'StarClass': 'M',
              },
            ],
          },
        )
        .single;
    expect(route.schema, EddnSchema.navRoute);
    expect(route.message['Route'], hasLength(2));
  });

  test('the smaller schemas', () {
    final b = inSol();
    final discovery = b
        .apply(
          e('FSSDiscoveryScan', {
            'Progress': 0.5,
            'BodyCount': 9,
            'NonBodyCount': 2,
            'SystemName': 'Sol',
            'SystemAddress': 10477373803,
          }),
        )
        .single;
    expect(discovery.schema, EddnSchema.fssDiscoveryScan);
    expect(discovery.message.containsKey('Progress'), isFalse);
    expect(discovery.message['StarPos'], [0.0, 0.0, 0.0]);
    final beacon = b
        .apply(
          e('NavBeaconScan', {'SystemAddress': 10477373803, 'NumBodies': 3}),
        )
        .single;
    expect(beacon.message['StarSystem'], 'Sol');
    final codex = b
        .apply(
          e('CodexEntry', {
            'System': 'Sol',
            'SystemAddress': 10477373803,
            'Name': r'$x;',
            'Name_Localised': 'X',
            'IsNewEntry': true,
            'NewTraitsDiscovered': true,
          }),
        )
        .single;
    expect(codex.message.keys, isNot(contains('IsNewEntry')));
    expect(codex.message.keys, isNot(contains('Name_Localised')));
    expect(
      b.apply(
        e('ApproachSettlement', {'Name': 'S', 'SystemAddress': 10477373803}),
      ),
      isEmpty,
      reason: 'no latitude: EDDN does not take it',
    );
    expect(
      b
          .apply(
            e('DockingGranted', {
              'StationName': 'S',
              'MarketID': 7,
              'LandingPad': 3,
              'StationType_Localised': 'x',
            }),
          )
          .single
          .message
          .keys,
      isNot(contains('StationType_Localised')),
    );
    expect(b.apply(e('Music', {'MusicTrack': 'x'})), isEmpty);
  });

  test('beta and legacy are known', () {
    final beta = EddnMessageBuilder()
      ..apply(e('Fileheader', {'gameversion': '4.1.0.100 Beta'}));
    expect(beta.isBeta, isTrue);
    final legacy = EddnMessageBuilder()
      ..apply(e('Fileheader', {'gameversion': '3.8.0.407'}));
    expect(legacy.isLegacy, isTrue);
    expect(inSol().isBeta || inSol().isLegacy, isFalse);
  });

  // Game 4.5: Operations and CQC are instances of their own.
  test('an Operation is isolated and forgets the location', () {
    final b = inSol();
    expect(b.isIsolated, isFalse);
    b.apply(e('GameModeChange', {'GameMode': 'Operation'}));
    expect(b.isIsolated, isTrue);
    // The docking cannot be completed with Sol any more.
    expect(b.apply(e('Docked', {'StationName': 'X', 'MarketID': 1})), isEmpty);
    b.apply(e('GameModeChange', {'GameMode': 'MainGame'}));
    expect(b.isIsolated, isFalse);
    b.apply(e('GameModeChange', {'GameMode': 'ProvingGrounds'}));
    expect(b.isIsolated, isTrue);
    b.apply(e('LoadGame', {'Commander': 'Jameson'}));
    expect(b.isIsolated, isFalse);
  });

  group('EddnUpload', () {
    late EdnaAppSettings settings;
    final posted = <Map<String, dynamic>>[];
    var answer = 200;

    setUp(() async {
      posted.clear();
      answer = 200;
      mockPreferences(<String, Object>{});
      settings = await EdnaAppSettings().initialize();
    });

    EddnUpload upload({final bool test = false}) => EddnUpload(
      client: () => MockClient((request) async {
        posted.add(jsonDecode(request.body) as Map<String, dynamic>);
        expect(request.headers['content-type'], startsWith('application/json'));
        return http.Response(answer == 200 ? 'OK' : 'FAIL', answer);
      }),
      settings: settings,
      testSchemas: test,
    );

    void play(
      final EddnUpload u, {
      final String version = '4.0.0.1904',
      final String? at,
      final bool replayed = false,
    }) {
      for (final ev in [
        e('Fileheader', {'gameversion': version, 'build': 'r1'}),
        e('LoadGame', {
          'Commander': 'Jameson',
          'Horizons': true,
          'Odyssey': true,
        }),
        {
          ...e('FSDJump', {...sol}),
          'timestamp': at ?? now(),
        },
      ]) {
        u.onEvent(PlayerJournalEventRecord.fromJson(ev)..replayed = replayed);
      }
    }

    Future<void> enable() async {
      settings.eddnSendData = true;
      for (var i = 0; i < 100 && !settings.eddnSendData; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test('nothing without the opt-in', () async {
      final u = upload();
      play(u);
      expect(u.queue, isEmpty);
    });

    test('sends the envelope, the commander only as a hash', () async {
      await enable();
      final u = upload(test: true);
      play(u);
      expect(u.queue, hasLength(1));
      await u.flush();
      final sent = posted.single;
      expect(sent[r'$schemaRef'], '${EddnSchema.journal}/test');
      final header = sent['header'] as Map;
      expect(header['softwareName'], 'E.D.N.A.');
      expect(header['gameversion'], '4.0.0.1904');
      expect(header['gamebuild'], 'r1');
      expect(header['uploaderID'], EddnUpload.uploaderId('Jameson'));
      expect(jsonEncode(sent), isNot(contains('Jameson')));
      expect(u.status.sent, 1);
      expect(u.queue, isEmpty);
      u.stop();
    });

    test('nothing of a beta, the legacy game or the past', () async {
      await enable();
      final u = upload();
      play(u, version: '4.1.0.100 Beta');
      play(u, version: '3.8.0.407');
      play(
        u,
        at: DateTime.now()
            .toUtc()
            .subtract(const Duration(hours: 1))
            .toIso8601String(),
      );
      expect(u.queue, isEmpty);
      u.stop();
    });

    // A restart within minutes of a jump: it was sent when it happened.
    test('nothing of the replay, however recent', () async {
      await enable();
      final u = upload();
      play(u, replayed: true);
      expect(u.queue, isEmpty);
      play(u);
      expect(u.queue, hasLength(1));
      u.stop();
    });

    test('nothing of an Operation or of CQC', () async {
      await enable();
      final u = upload();
      play(u);
      expect(u.queue, hasLength(1));
      for (final mode in ['Operation', 'ProvingGrounds']) {
        u
          ..onEvent(
            PlayerJournalEventRecord.fromJson({
              ...e('GameModeChange', {'GameMode': mode}),
              'timestamp': now(),
            }),
          )
          ..onEvent(
            PlayerJournalEventRecord.fromJson({
              ...e('FSDJump', {...sol}),
              'timestamp': now(),
            }),
          );
      }
      expect(u.queue, hasLength(1));
      u.stop();
    });

    test('a restart keeps apart which signals were replayed', () async {
      await enable();
      final signal = e('FSSSignalDiscovered', {
        'SystemAddress': sol['SystemAddress'],
        'SignalName': 'Alpha',
      });
      for (final replayed in [true, false]) {
        final before = upload();
        play(before, replayed: true);
        before.onEvent(
          PlayerJournalEventRecord.fromJson(signal)..replayed = replayed,
        );
        final after = upload()
          ..resume(jsonDecode(jsonEncode(before.toCheckpoint())))
          ..onEvent(PlayerJournalEventRecord.fromJson(e('FSDJump', {...sol})));
        expect(after.queue.map((m) => m[r'$schemaRef']), [
          if (!replayed) EddnSchema.fssSignalDiscovered,
          EddnSchema.journal,
        ]);
        before.stop();
        after.stop();
      }
    });

    test('no signals of the replay with the first live event', () async {
      await enable();
      final u = upload();
      play(u, replayed: true);
      PlayerJournalEventRecord signal({final bool replayed = false}) =>
          PlayerJournalEventRecord.fromJson(
            e('FSSSignalDiscovered', {
              'SystemAddress': sol['SystemAddress'],
              'SignalName': 'Alpha',
            }),
          )..replayed = replayed;
      u
        ..onEvent(signal(replayed: true))
        ..onEvent(PlayerJournalEventRecord.fromJson(e('FSDJump', {...sol})));
      expect(u.queue.map((m) => m[r'$schemaRef']), [EddnSchema.journal]);
      // A live run is sent.
      u
        ..onEvent(signal())
        ..onEvent(PlayerJournalEventRecord.fromJson(e('FSDJump', {...sol})));
      expect(u.queue.map((m) => m[r'$schemaRef']), [
        EddnSchema.journal,
        EddnSchema.fssSignalDiscovered,
        EddnSchema.journal,
      ]);
      u.stop();
    });

    test('switched off while a message is sent: nothing breaks', () async {
      await enable();
      final u = EddnUpload(
        client: () => MockClient((request) async {
          settings.eddnSendData = false;
          while (settings.eddnSendData) {
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }
          return http.Response('OK', 200);
        }),
        settings: settings,
      )..listenTo(PlayerJournalEventRecordSource.empty());
      play(u);
      expect(u.queue, hasLength(1));
      await u.flush();
      expect(u.queue, isEmpty);
      u.stop();
    });

    test('kept when EDDN is away, dropped when it refuses', () async {
      await enable();
      final u = upload();
      play(u);
      answer = 503;
      await u.flush();
      expect(u.queue, hasLength(1));
      expect(u.status.result, EddnUploadResult.failed);
      expect(settings.eddnQueue, hasLength(1), reason: 'kept over a restart');
      answer = 400;
      await u.flush();
      expect(u.queue, isEmpty);
      expect(u.status.refused, 1);
      u.stop();
    });

    test('nothing of a game newer than E.D.N.A. knows', () async {
      await enable();
      final u = upload();
      play(u, version: '4.6.0.0');
      expect(u.queue, isEmpty);
      expect(u.status.heldBack, '4.6.0.0');
      expect(
        EddnUploadStatus.tryFromJson(u.status.toJson())!.heldBack,
        '4.6.0.0',
        reason: 'clients see it too',
      );
      play(u);
      expect(u.queue, hasLength(1));
      expect(u.status.heldBack, isNull);
      u.stop();
    });

    test('what waited too long is dropped, not sent', () async {
      await enable();
      final u = upload();
      play(u);
      (u.queue.single['message'] as Map)['timestamp'] = DateTime.now()
          .toUtc()
          .subtract(EddnUpload.maxDelay + const Duration(minutes: 1))
          .toIso8601String();
      await u.flush();
      expect(posted, isEmpty);
      expect(u.queue, isEmpty);
      u.stop();
    });

    test('an answer about the address keeps the messages', () async {
      await enable();
      final u = upload();
      play(u);
      for (final status in [403, 404, 301]) {
        answer = status;
        await u.flush();
        expect(u.queue, hasLength(1), reason: '$status');
        expect(u.status.refused, 0);
      }
      answer = 200;
      await u.flush();
      expect(u.status.sent, 1);
      u.stop();
    });

    test('tests never go to the live schemas', () {
      // `flutter test` runs a debug build.
      expect(EddnUpload.isTestBuild, isTrue);
      expect(EddnUpload.softwareVersion, isNot('undefined'));
    });

    test('switching off drops what waits', () async {
      await enable();
      final u = upload();
      u.listenTo(PlayerJournalEventRecordSource.empty());
      play(u);
      expect(u.queue, hasLength(1));
      settings.eddnSendData = false;
      for (var i = 0; i < 100 && u.queue.isNotEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(u.queue, isEmpty);
      u.stop();
    });
  });
}
