import 'dart:convert' show JsonCodec, jsonEncode;
import 'dart:io';

import 'package:edna/codex/codex_log.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _commander(String name) => {
  'timestamp': '2026-01-01T10:00:00Z',
  'event': 'Commander',
  'FID': 'F1',
  'Name': name,
};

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
  test('keeps where an entry was first logged, to bookmark it', () {
    final t = CodexTracker()..apply(_commander('Jameson'));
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
    // Nobody is known to play yet.
    expect(t.apply(_entry(2420707, '2026-01-02T10:00:00Z')), isFalse);
    expect(t.apply(_commander('Jameson')), isTrue);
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

    // Another commander has a log of their own.
    t.apply(_commander('Other'));
    expect(t.log.isEmpty, isTrue);
    t.apply(_commander('Jameson'));
    expect(t.log.finds, hasLength(1));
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

  group('kept between runs', () {
    late Directory dir;
    late VisitedSystems store;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('codex');
      store = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
    });
    tearDown(() async {
      await store.close();
      await dir.delete(recursive: true);
    });

    test('the log is kept; events during loading come after', () async {
      final kept = store.kept('codex');
      CodexTracker(kept: kept)
        ..apply(_commander('Jameson'))
        ..apply(_entry(1, '2026-01-02T10:00:00Z'));
      await kept.written;

      final second = CodexTracker(kept: kept);
      final loading = second.load();
      second
        ..apply(_commander('Jameson'))
        ..apply(_entry(2, '2026-01-05T10:00:00Z'));
      expect(await loading, isTrue);
      expect(second.log.finds.keys, unorderedEquals([1, 2]));
    });

    test('older journals are read once; the newest is left to the live '
        'reader', () async {
      final journals = await Directory('${dir.path}/journals').create();
      void journal(String name, List<Map<String, dynamic>> events) => File(
        '${journals.path}/$name',
      ).writeAsStringSync('${events.map(jsonEncode).join('\n')}\nnot json\n');
      journal('Journal.2026-01-01T100000.01.log', [
        _commander('Jameson'),
        _entry(1, '2026-01-01T11:00:00Z'),
        {'timestamp': '2026-01-01T11:30:00Z', 'event': 'Music'},
      ]);
      journal('Journal.2026-01-02T100000.01.log', [
        _commander('Other'),
        _entry(2, '2026-01-02T11:00:00Z'),
      ]);
      journal('Journal.2026-01-03T100000.01.log', [
        _commander('Jameson'),
        _entry(3, '2026-01-03T11:00:00Z'),
      ]);
      final kept = store.kept('codex');
      final t = CodexTracker(kept: kept)..apply(_commander('Jameson'));
      expect(await t.readJournals(journals), isTrue);
      expect(t.log.finds.keys, [1]);
      await kept.written;

      // The next run reads only what is new since.
      final next = CodexTracker(kept: kept);
      await next.load();
      next.apply(_commander('Jameson'));
      expect(await next.readJournals(journals), isFalse);
      journal('Journal.2026-01-04T100000.01.log', [_commander('Jameson')]);
      expect(await next.readJournals(journals), isTrue);
      expect(next.log.finds.keys, unorderedEquals([1, 3]));
      await kept.written;
    });
  });
}

/// [json] as it arrives after the network: encoded and decoded.
Object? jsonDecodeRoundTrip(Object? json) =>
    const JsonCodec().decode(const JsonCodec().encode(json));
