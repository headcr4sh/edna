import 'dart:convert' show JsonEncoder, jsonDecode;
import 'dart:io' show File;

import 'package:edna/data/direct_fetchers.dart' show DirectFetchers;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/intra/intra_lookup.dart';
import 'package:edna/intra/intra_model.dart';
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/intra/hunting_panels.dart';
import 'package:edna/intra/hunting_search.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A real answer of I.N.T.R.A. (two results around Sol).
final answer = File('test/intra/intra_answer.json').readAsStringSync();

void main() {
  test('a query becomes the request object of the API', () {
    expect(const IntraQuery().toJson(), {
      'ver': 1,
      'lim': 25,
      'shop': <String, Object?>{},
      'arena': <String, Object?>{},
    });
    expect(
      const IntraQuery(
        mode: IntraMode.arena,
        x: 1,
        y: 2,
        z: 3,
        maxLy: 50,
        requireCnb: true,
        limit: 500,
      ).toJson(),
      {
        'ver': 1,
        'lim': 99,
        'ref': {'x': 1.0, 'y': 2.0, 'z': 3.0, 'max': 50.0},
        'arena': {'cnb4': 1},
      },
    );
    expect(
      const IntraQuery(mode: IntraMode.shop, minFactions: 5).toJson()['shop'],
      {
        'fac': {'all': 5},
      },
    );
  });

  test('answers are read, missing values are null', () {
    final results = IntraResult.listFromJson(jsonDecode(answer));
    expect(results, hasLength(2));
    final shop = results.first.shop!;
    expect(shop.name, '16 Cygni');
    expect(shop.distanceLy, 68.8);
    expect(shop.starportLs, 170937);
    expect(shop.outpostLs, 2324);
    expect(shop.factions, 7);
    expect(shop.factionsByAllegiance, {'Federation': 4, 'Independent': 3});
    expect(shop.power, 'Yuri Grom');
    final arena = results.first.arena!;
    expect(arena.name, 'Uluri');
    expect(arena.starportLs, isNull);
    expect(arena.compromisedNavBeacon, isFalse);
    expect(arena.res['Hazardous']!.present, isTrue);
    expect(arena.res['Hazardous']!.body, '1');
    expect(arena.res['Hazardous']!.distanceLs, 651);
    // Unknown is not "none".
    final wakawal = results.last.shop!;
    expect(wakawal.res['Low']!.present, isNull);
    expect(results.first.shop!.res['Low']!.present, isFalse);

    expect(
      () => IntraResult.listFromJson({'ok': 0, 'msg': 'Nothing requested'}),
      throwsA(isA<IntraException>()),
    );
  });

  test('the server asks I.N.T.R.A. with a POST of the query', () async {
    http.Request? sent;
    final fetchers = DirectFetchers(
      client: MockClient((request) async {
        sent = request;
        return http.Response(answer, 200);
      }),
    );
    final query = const IntraQuery(x: 0, y: 0, z: 0, maxLy: 100).toJson();
    final data = await fetchers.fetch(DataKind.intraSearch, query);
    expect(sent!.method, 'POST');
    expect(sent!.url, Uri.parse(intraApiUrl));
    expect(sent!.headers['Content-Type'], startsWith('application/json'));
    expect(jsonDecode(sent!.body), jsonDecode(jsonEncodeQuery(query)));
    expect(IntraResult.listFromJson(data), hasLength(2));
  });

  testWidgets('the list searches around the player and shows the pairs', (
    tester,
  ) async {
    final asked = <Map<String, Object?>>[];
    final lookup = IntraLookup(
      data: RemoteData(
        persist: false,
        direct: (kind, params) async {
          asked.add(params);
          return jsonDecode(answer);
        },
      ),
    );
    final search = HuntingSearch(lookup: lookup);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              Expanded(
                child: HuntingList(
                  from: const GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0),
                  search: search,
                ),
              ),
              HuntingFilterButton(search: search),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(asked.single['ref'], {'x': 0.0, 'y': 0.0, 'z': 0.0, 'max': 100.0});
    expect(find.text('1.  Shop: 16 Cygni'), findsOneWidget);
    expect(find.text('Arena: Uluri'), findsOneWidget);
    expect(find.text('Hazardous RES  ·  1  ·  651 ls'), findsOneWidget);

    // Arenas only, with a Compromised Nav Beacon, from the filters.
    await tester.tap(find.byKey(const ValueKey('intra-filters')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('intra-shops')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('intra-cnb')));
    await tester.pumpAndSettle();
    expect(asked.last.containsKey('shop'), isFalse);
    expect(asked.last['arena'], {'cnb4': 1});

    // Arenas, now alone, cannot be turned off too.
    await tester.tap(find.byKey(const ValueKey('intra-arenas')));
    await tester.pumpAndSettle();
    expect(asked.last.containsKey('shop'), isFalse);
  });

  testWidgets('the list says when I.N.T.R.A. cannot be reached', (
    tester,
  ) async {
    final lookup = IntraLookup(
      data: RemoteData(
        persist: false,
        direct: (kind, params) async => throw http.ClientException('down'),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HuntingList(from: null, search: HuntingSearch(lookup: lookup)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('intra-error')), findsOneWidget);
  });

  testWidgets('a short jump keeps the results, a long one searches again', (
    tester,
  ) async {
    final asked = <Map<String, Object?>>[];
    final lookup = IntraLookup(
      data: RemoteData(
        persist: false,
        direct: (kind, params) async {
          asked.add(params);
          return jsonDecode(answer);
        },
      ),
    );
    final search = HuntingSearch(lookup: lookup);
    Widget page(final GalaxySystem from, {final Key? key}) => MaterialApp(
      home: Scaffold(
        body: HuntingList(key: key, from: from, search: search),
      ),
    );
    await tester.pumpWidget(
      page(const GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0)),
    );
    await tester.pumpAndSettle();
    expect(asked, hasLength(1));

    // 20 ly within a radius of 100 ly: the same results, still around Sol.
    await tester.pumpWidget(
      page(const GalaxySystem(name: 'Near', x: 20, y: 0, z: 0)),
    );
    await tester.pumpAndSettle();
    expect(asked, hasLength(1));
    expect(find.text('Around Sol, best first.'), findsOneWidget);

    // Looking at another system builds the list anew: still around Sol,
    // with the filters chosen before.
    search.requireCnb = true;
    await tester.pumpWidget(
      page(
        const GalaxySystem(name: 'Near', x: 20, y: 0, z: 0),
        key: UniqueKey(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Around Sol, best first.'), findsOneWidget);
    expect(search.requireCnb, isTrue);
    expect(asked, hasLength(2));

    await tester.pumpWidget(
      page(const GalaxySystem(name: 'Far', x: 30, y: 0, z: 0)),
    );
    await tester.pumpAndSettle();
    expect(asked, hasLength(3));
    expect(asked.last['ref'], {'x': 30.0, 'y': 0.0, 'z': 0.0, 'max': 100.0});
    expect(find.text('Around Far, best first.'), findsOneWidget);
  });

  test('I.N.T.R.A. is asked again after a quarter of the radius', () {
    expect(intraSearchAgainLy(100), 25);
    expect(intraSearchAgainLy(null), 50);
  });
}

String jsonEncodeQuery(final Map<String, Object?> q) =>
    const JsonEncoder().convert(q);
