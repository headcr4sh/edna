import 'dart:convert' show jsonEncode;
import 'dart:io';

import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/network/protocol.dart' show ColonisationRequestMessage;
import 'package:test/test.dart';

Map<String, dynamic> _e(
  final String event,
  final String at, [
  final Map<String, dynamic> fields = const {},
]) => {'timestamp': at, 'event': event, ...fields};

/// As the game writes it (from EDDI's samples of real journals).
Map<String, dynamic> _depot(
  final String at, {
  final int titanium = 1240,
  final double progress = 0.241349,
  final bool complete = false,
}) => _e('ColonisationConstructionDepot', at, {
  'MarketID': 3950995714,
  'ConstructionProgress': progress,
  'ConstructionComplete': complete,
  'ConstructionFailed': false,
  'ResourcesRequired': [
    {
      'Name': r'$aluminium_name;',
      'Name_Localised': 'Aluminium',
      'RequiredAmount': 502,
      'ProvidedAmount': 0,
      'Payment': 3239,
    },
    {
      'Name': r'$ceramiccomposites_name;',
      'Name_Localised': 'Ceramic Composites',
      'RequiredAmount': 513,
      'ProvidedAmount': 513,
      'Payment': 724,
    },
    {
      'Name': r'$titanium_name;',
      'Name_Localised': 'Titanium',
      'RequiredAmount': 5390,
      'ProvidedAmount': titanium,
      'Payment': 5360,
    },
  ],
});

final _docked = _e('Docked', '2025-04-11T08:00:00Z', {
  'StationName': 'Orbital Construction Site: Founders Rest',
  'StationType': 'SpaceConstructionDepot',
  'StarSystem': 'Col 285 Sector PT-Q c5-24',
  'SystemAddress': 6680922572810,
  'MarketID': 3950995714,
});

void main() {
  test('commodity symbols match the hold whatever the case', () {
    expect(commoditySymbol(r'$CeramicComposites_name;'), 'ceramiccomposites');
    expect(commoditySymbol(r'$ceramiccomposites_name;'), 'ceramiccomposites');
    expect(commoditySymbol('steel'), 'steel');
  });

  test('a depot tells what the site still needs, named by the dock', () {
    final t = ColonisationTracker();
    expect(t.apply(_docked), isFalse);
    expect(t.apply(_depot('2025-04-11T08:01:00Z')), isTrue);
    final d = t.state.current!;
    expect(d.station, 'Orbital Construction Site: Founders Rest');
    expect(d.system, 'Col 285 Sector PT-Q c5-24');
    expect(d.progress, closeTo(0.2413, 0.0001));
    expect(d.remaining, 502 + 4150);
    expect(d.missing.map((r) => r.symbol), ['titanium', 'aluminium']);
    expect(
      d.resources.firstWhere((r) => r.symbol == 'aluminium').payment,
      3239,
    );
  });

  test('contributions count once, also when the journal is read again', () {
    final t = ColonisationTracker()
      ..apply(_docked)
      ..apply(_depot('2025-04-11T08:01:00Z'));
    final give = _e('ColonisationContribution', '2025-04-11T08:16:05Z', {
      'MarketID': 3950995714,
      'Contributions': [
        {
          'Name': r'$Titanium_name;',
          'Name_Localised': 'Titanium',
          'Amount': 56,
        },
      ],
    });
    expect(t.apply(give), isTrue);
    var d = t.state.current!;
    expect(d.contributed, {'titanium': 56});
    // Shown at once, before the depot tells again.
    expect(d.missing.first.remaining, 4150 - 56);
    // The same line once more, as on the next run.
    expect(t.apply(give), isFalse);
    expect(t.state.current!.delivered, 56);
    // The depot's next word is the truth; what the player gave stays.
    t.apply(_depot('2025-04-11T08:20:00Z', titanium: 1296));
    d = t.state.current!;
    expect(d.missing.first.remaining, 5390 - 1296);
    expect(d.contributed, {'titanium': 56});
    // An older depot line changes nothing.
    expect(t.apply(_depot('2025-04-11T08:05:00Z', titanium: 0)), isFalse);
  });

  test('a finished site goes behind the active ones', () {
    final t = ColonisationTracker()
      ..apply(_depot('2025-04-11T08:01:00Z'))
      ..apply(_depot('2025-04-12T10:00:00Z', progress: 1, complete: true));
    expect(t.state.current, isNull);
    expect(t.state.depots.single.complete, isTrue);
  });

  test('a completed primary depot takes its name from the finished port', () {
    final ship = {
      ..._docked,
      'StationName': r'$EXT_PANEL_ColonisationShip; Venture',
    };
    final port = _e('Docked', '2025-04-11T08:03:00Z', {
      'MarketID': 42,
      'StarSystem': ship['StarSystem'],
      'SystemAddress': ship['SystemAddress'],
      'StationState': 'Construction',
      'StationName': 'Founders Rest',
    });
    final snapshot = _depot(
      '2025-04-11T08:04:00Z',
      progress: 1,
      complete: true,
    );
    final t = ColonisationTracker()
      ..apply(ship)
      ..apply(_depot('2025-04-11T08:05:00Z', progress: 1, complete: true));

    t.apply({...port, 'SystemAddress': 42});
    expect(t.apply(snapshot), isFalse);
    expect(t.state.depots.single.station, 'Venture');

    t.apply(port);
    expect(t.apply(snapshot), isTrue);
    final depot = t.state.depots.single;
    expect(depot.station, 'Founders Rest');
    expect(depot.marketId, ship['MarketID']);
    expect(depot.updated, DateTime.utc(2025, 4, 11, 8, 5));
    expect(
      ConstructionDepot.tryFromJson(depot.toJson())?.station,
      'Founders Rest',
    );

    t.apply(ship);
    t.apply(_depot('2025-04-11T08:06:00Z', progress: 1, complete: true));
    expect(t.state.depots.single.station, 'Founders Rest');
  });

  test('the claim, its beacon and its release', () {
    final t = ColonisationTracker();
    t.apply(
      _e('ColonisationSystemClaim', '2025-04-09T03:45:54Z', {
        'StarSystem': 'Col 285 Sector PT-Q c5-24',
        'SystemAddress': 6680653861562,
      }),
    );
    expect(t.state.claim!.system, 'Col 285 Sector PT-Q c5-24');
    expect(t.state.claim!.beaconDeployed, isFalse);
    t.apply(_e('ColonisationBeaconDeployed', '2025-04-09T08:09:37Z'));
    expect(t.state.claim!.beaconDeployed, isTrue);
    // A release of another system leaves the claim alone.
    t.apply(
      _e('ColonisationSystemClaimRelease', '2025-04-09T12:00:00Z', {
        'StarSystem': 'Col 285 Sector HM-I b11-2',
      }),
    );
    expect(t.state.claim, isNotNull);
    t.apply(
      _e('ColonisationSystemClaimRelease', '2025-04-09T12:33:19Z', {
        'StarSystem': 'Col 285 Sector PT-Q c5-24',
      }),
    );
    expect(t.state.claim, isNull);
  });

  test('only completion of the claimed primary port ends its claim', () {
    final t = ColonisationTracker()
      ..apply(
        _e('ColonisationSystemClaim', '2025-04-09T03:45:54Z', {
          'StarSystem': _docked['StarSystem'],
          'SystemAddress': _docked['SystemAddress'],
        }),
      )
      ..apply(_e('ColonisationBeaconDeployed', '2025-04-09T08:09:37Z'))
      ..apply({..._docked, 'MarketID': 42})
      ..apply({
        ..._depot('2025-04-11T08:01:00Z', progress: 1, complete: true),
        'MarketID': 42,
      });
    expect(t.state.claim?.beaconDeployed, isTrue);

    t.apply({
      ..._docked,
      'StationName': r'$EXT_PANEL_ColonisationShip; Venture',
    });
    t.apply(_depot('2025-04-11T09:00:00Z'));
    expect(t.state.current?.station, 'Venture');
    expect(t.state.claim, isNotNull);
    t.apply(_depot('2025-04-11T09:01:00Z', progress: 1, complete: true));

    expect(t.state.claim, isNull);
    expect(t.state.depots.last.station, 'Venture');
    expect(t.state.depots.last.complete, isTrue);
  });

  test(
    'loads a completed primary port and keeps its claim closed on replay',
    () async {
      final dir = Directory.systemTemp.createTempSync('edna_colonisation');
      addTearDown(() => dir.deleteSync(recursive: true));
      final claim = _e('ColonisationSystemClaim', '2025-04-09T03:45:54Z', {
        'StarSystem': _docked['StarSystem'],
        'SystemAddress': _docked['SystemAddress'],
      });
      const marketId = 3950995714;
      final file = File('${dir.path}/colonisation.json')
        ..writeAsStringSync(
          jsonEncode({
            'claim': {
              'system': claim['StarSystem'],
              'address': claim['SystemAddress'],
              'at': claim['timestamp'],
              'beaconDeployed': true,
            },
            'depots': [
              {
                'marketId': marketId,
                'station': r'$EXT_PANEL_ColonisationShip; Venture',
                'system': _docked['StarSystem'],
                'systemAddress': _docked['SystemAddress'],
                'updated': '2025-04-11T09:00:00Z',
                'progress': 1,
                'complete': true,
              },
            ],
          }),
        );
      final t = ColonisationTracker(file: file);
      expect(await t.load(), isTrue);
      expect(t.state.depots.single.station, 'Venture');
      expect(t.state.claim, isNull);
      expect(t.remove(marketId), isTrue);
      await t.saved;

      final next = ColonisationTracker(file: file);
      await next.load();
      expect(next.apply(claim), isFalse);
      expect(next.state.claim, isNull);
      expect(
        next.apply({...claim, 'timestamp': '2025-04-12T10:00:00Z'}),
        isTrue,
      );
      expect(next.state.claim, isNotNull);
      await next.saved;
    },
  );

  test('the state is kept between runs, and survives the round trip', () async {
    final dir = Directory.systemTemp.createTempSync('edna_colonisation');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/colonisation.json');
    final first = ColonisationTracker(file: file)
      ..apply(_docked)
      ..apply(_depot('2025-04-11T08:01:00Z'))
      ..apply(
        _e('ColonisationSystemClaim', '2025-04-09T03:45:54Z', {
          'StarSystem': 'Col 285 Sector PT-Q c5-24',
        }),
      );
    await first.saved;
    final next = ColonisationTracker(file: file);
    await next.load();
    expect(next.state.toJson(), first.state.toJson());
    expect(next.state.depots.single.systemAddress, 6680922572810);
    expect(
      ColonisationState.tryFromJson(first.state.toJson()).toJson(),
      first.state.toJson(),
    );
    // Reading the same journal again changes nothing.
    expect(next.apply(_depot('2025-04-11T08:01:00Z')), isFalse);
  });

  test('events which come while the file is read are not lost', () async {
    final dir = Directory.systemTemp.createTempSync('edna_colonisation');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/colonisation.json');
    final first = ColonisationTracker(file: file)
      ..apply(_depot('2025-04-11T08:01:00Z'));
    await first.saved;
    final next = ColonisationTracker(file: file);
    final loading = next.load();
    // The journal starts while the file is still being read.
    next.apply(
      _e('ColonisationSystemClaim', '2025-04-12T03:45:54Z', {
        'StarSystem': 'Col 285 Sector PT-Q c5-24',
      }),
    );
    expect(await loading, isTrue);
    expect(next.state.claim?.system, 'Col 285 Sector PT-Q c5-24');
    expect(next.state.depots, hasLength(1));
  });

  test(
    'site priority and enabled state survive depot updates and a restart',
    () async {
      final dir = Directory.systemTemp.createTempSync('edna_colonisation');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/colonisation.json');
      const site = 3950995714;
      final first = ColonisationTracker(file: file)
        ..apply(_depot('2025-04-11T08:01:00Z'))
        ..apply({..._depot('2025-04-11T08:01:01Z'), 'MarketID': 42});
      expect(first.move(42, site), isTrue);
      expect(first.setEnabled(42, false), isTrue);
      expect(first.move(site, 99), isFalse);
      first.apply({..._depot('2025-04-11T08:02:00Z'), 'MarketID': 42});
      await first.saved;

      final next = ColonisationTracker(file: file);
      await next.load();
      expect(next.state.depots.map((d) => (d.marketId, d.enabled)), [
        (42, false),
        (site, true),
      ]);
      expect(next.state.current?.marketId, site);
      expect(next.setEnabled(42, true), isTrue);
      expect(next.state.current?.marketId, 42);
      expect(next.move(42, null), isTrue);
      expect(next.state.depots.map((d) => d.marketId), [site, 42]);
      await next.saved;
    },
  );

  test('a site removed by hand stays away when the journal is read again, '
      'and comes back with a newer word of its depot', () async {
    final dir = Directory.systemTemp.createTempSync('edna_colonisation');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/colonisation.json');
    final journal = [_docked, _depot('2025-04-11T08:01:00Z')];
    final first = ColonisationTracker(file: file);
    journal.forEach(first.apply);
    expect(first.remove(3950995714, now: DateTime.utc(2025, 4, 11, 9)), isTrue);
    expect(first.state.depots, isEmpty);
    expect(first.remove(3950995714), isFalse);
    await first.saved;

    // The next run: the file, then the same journal from its start.
    final next = ColonisationTracker(file: file);
    await next.load();
    journal.forEach(next.apply);
    expect(next.state.depots, isEmpty);

    // The player opens the depot again.
    expect(next.apply(_depot('2025-04-12T10:00:00Z')), isTrue);
    expect(next.state.current?.marketId, 3950995714);
    expect(next.state.removed, isEmpty);
  });

  test('a site removed with a clock behind the game stays removed', () {
    final t = ColonisationTracker()..apply(_depot('2025-04-11T08:01:00Z'));
    // The computer's clock is a day behind the journal.
    t.remove(3950995714, now: DateTime.utc(2025, 4, 10));
    expect(t.apply(_depot('2025-04-11T08:01:00Z')), isFalse);
    expect(t.state.toJson()['removed'], isNotNull);
    expect(
      ColonisationState.tryFromJson(t.state.toJson()).removed,
      t.state.removed,
    );
  });

  test('a damaged file starts empty', () async {
    final dir = Directory.systemTemp.createTempSync('edna_colonisation');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/colonisation.json')
      ..writeAsStringSync('{nope');
    final t = ColonisationTracker(file: file);
    await t.load();
    expect(t.state.isEmpty, isTrue);
  });

  test('the request travels to the server and back', () {
    const request = ColonisationRequestMessage(ColonisationOp.remove, {
      'marketId': 3950995714,
    });
    final decoded = ColonisationRequestMessage.tryDecode(request.encode())!;
    expect(decoded.op, ColonisationOp.remove);
    expect(decoded.params['marketId'], 3950995714);
    expect(ColonisationRequestMessage.tryDecode('{"type":"bookmark"}'), isNull);
  });
}
