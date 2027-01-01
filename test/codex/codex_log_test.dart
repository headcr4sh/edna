import 'dart:convert' show JsonCodec, jsonEncode;
import 'dart:io';

import 'package:edna/codex/codex_log.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

Map<String, dynamic> _entry(
  int id,
  String at, {
  String system = 'Colonia',
  String region = 'Inner Orion Spur',
  String name = 'Stratum Tectonicas - Green',
}) => {
  'timestamp': at,
  'event': 'CodexEntry',
  'EntryID': id,
  'Name': r'$Codex_Ent_Stratum_07_M_Name;',
  'Name_Localised': name,
  'Region': r'$Codex_RegionName_18;',
  'Region_Localised': region,
  'System': system,
  'IsNewEntry': true,
};

Map<String, dynamic> _sale(String at, int value, int bonus) => {
  'timestamp': at,
  'event': 'SellOrganicData',
  'MarketID': 1,
  'BioData': [
    {
      'Genus': r'$Codex_Ent_Stratum_Genus_Name;',
      'Species': r'$Codex_Ent_Stratum_07_Name;',
      'Variant': r'$Codex_Ent_Stratum_07_M_Name;',
      'Value': value,
      'Bonus': bonus,
    },
  ],
};

void main() {
  test('every place an entry was logged at is kept, once', () async {
    final dir = Directory.systemTemp.createTempSync('edna_codex');
    addTearDown(() => dir.deleteSync(recursive: true));
    final visited = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
    String find(String at, Map<String, Object?> more) =>
        jsonEncode({..._entry(1, at), 'IsNewEntry': false, ...more});
    File('${dir.path}/Journal.2026-01-01T000000.01.log').writeAsStringSync(
      '${[
        '{"timestamp":"2026-01-01T00:00:00Z","event":"Commander","FID":"F1","Name":"A"}',
        find('2026-01-02T10:00:00Z', {'SystemAddress': 7, 'BodyID': 0, 'Latitude': 1.5, 'Longitude': 2, 'IsNewEntry': true, 'VoucherAmount': 50000}),
        find('2026-01-02T11:00:00Z', {'SystemAddress': 7, 'BodyID': 0, 'Latitude': 9, 'Longitude': 9}),
        find('2026-01-02T12:00:00Z', {'SystemAddress': 7, 'BodyID': 3}),
        find('2026-01-02T13:00:00Z', {'SystemAddress': 7}),
        find('2026-01-02T14:00:00Z', {'SystemAddress': 7}),
        // Older journals do not tell the system.
        find('2026-01-02T15:00:00Z', {}),
      ].join('\n')}\n',
    );
    await visited.importJournals(dir);
    await visited.readJournalsAgain(dir, onBytes: (_) {});
    await visited.close();
    final db = sqlite3.open('${dir.path}/galaxy.db');
    addTearDown(db.close);
    int ms(int hour) => DateTime.utc(2026, 1, 2, hour).millisecondsSinceEpoch;
    const region = r'$Codex_RegionName_18;';
    expect(db.select('SELECT * FROM codex_find ORDER BY first_at').rows, [
      ['F1', 1, 7, 0, ms(10), ms(11), region, 1.5, 2, 1, 50000],
      ['F1', 1, 7, 3, ms(12), ms(12), region, null, null, 0, null],
      ['F1', 1, 7, null, ms(13), ms(14), region, null, null, 0, null],
    ]);
  });

  test('keeps where an entry was first logged, to bookmark it', () {
    final t = CodexTracker();
    t.apply({
      ..._entry(1, '2026-01-02T10:00:00Z'),
      'SystemAddress': 3238296097059,
      'BodyID': 12,
      'Latitude': 1.5,
      'Longitude': -2.5,
    });
    // Logged again later elsewhere: the first place stays.
    t.apply({..._entry(1, '2026-01-03T10:00:00Z'), 'SystemAddress': 7});
    final find = t.log.finds[1]!;
    expect(
      (find.systemAddress, find.bodyId, find.latitude, find.longitude),
      ('3238296097059', 12, 1.5, -2.5),
    );
    final back = CodexLog.tryFromJson(
      const JsonCodec().decode(jsonEncode(t.log.toJson())),
    ).finds[1]!;
    expect((back.systemAddress, back.bodyId), ('3238296097059', 12));
  });

  test('logs the entries of the commander playing, once each', () {
    final t = CodexTracker();
    expect(t.apply(_entry(2420707, '2026-01-02T10:00:00Z')), isTrue);
    expect(t.apply(_entry(2420707, '2026-01-02T10:00:00Z')), isFalse);
    // Logged earlier elsewhere, then in another region.
    expect(
      t.apply(_entry(2420707, '2026-01-01T12:00:00Z', system: 'Sol')),
      isTrue,
    );
    expect(
      t.apply(
        _entry(2420707, '2026-01-03T10:00:00Z', region: 'Galactic Centre'),
      ),
      isTrue,
    );
    expect(t.apply(_sale('2026-01-04T10:00:00Z', 1000, 4000)), isTrue);
    expect(t.apply(_sale('2026-01-04T10:00:00Z', 1000, 4000)), isFalse);
    final find = t.log.finds[2420707]!;
    expect(find.first, DateTime.utc(2026, 1, 1));
    expect(find.system, 'Sol');
    expect(find.regions, ['Galactic Centre', 'Inner Orion Spur']);
    expect(find.name, 'Stratum Tectonicas - Green');
    expect(find.paid, 5000);
  });

  test('clients get it compact, and read it back', () {
    final log = CodexLog({
      1: CodexFind(
        id: 1,
        first: DateTime.utc(3311, 5, 4),
        system: 'Colonia',
        regions: const ['A', 'B'],
        name: 'X',
        paid: 7,
      ),
      2: CodexFind(id: 2, first: DateTime.utc(3311), regions: const ['B']),
    });
    final json = log.toJson();
    expect(json['regions'], ['A', 'B']);
    final back = CodexLog.tryFromJson(jsonDecodeRoundTrip(json));
    expect(back.finds[1]!.first, DateTime.utc(3311, 5, 4));
    expect(back.finds[1]!.regions, ['A', 'B']);
    expect(back.finds[1]!.paid, 7);
    expect(back.finds[2]!.name, isNull);
    expect(back.finds[2]!.regions, ['B']);
    expect(CodexLog.tryFromJson('garbage').isEmpty, isTrue);
  });

  test('what is known of two logs is put together', () {
    final t = CodexTracker()
      ..apply(_entry(1, '2026-01-02T10:00:00Z'))
      ..apply(_entry(3, '2026-01-02T10:00:00Z'))
      ..apply(_sale('2026-01-04T10:00:00Z', 1000, 4000));
    final older = CodexTracker()
      ..apply(
        _entry(1, '2026-01-01T10:00:00Z', system: 'Sol', region: 'Elsewhere'),
      )
      ..apply(_entry(2, '2026-01-01T10:00:00Z'))
      ..apply(_sale('2026-01-03T10:00:00Z', 1, 1));
    t.merge(jsonDecodeRoundTrip(older.toJson()));
    final finds = t.log.finds;
    expect(finds.keys, unorderedEquals([1, 2, 3]));
    expect(finds[1]!.system, 'Sol');
    expect(finds[1]!.regions, ['Elsewhere', 'Inner Orion Spur']);
    expect(finds[1]!.paid, 5000);
    expect((t.toJson()['logged']! as Map)['1']['last'], contains('01-02'));
  });
}

/// [json] as it arrives after the network: encoded and decoded.
Object? jsonDecodeRoundTrip(Object? json) =>
    const JsonCodec().decode(const JsonCodec().encode(json));
