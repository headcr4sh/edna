import 'dart:io' show Directory, File;
import 'dart:typed_data' show ByteData, Endian, Uint8List;

import 'package:archive/archive.dart' show Archive, ArchiveFile, ZipEncoder;
import 'package:edna/frontier/capi.dart';
import 'package:edna/frontier/visited_stars.dart';
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A `VisitedStarsCache.dat` as Frontier hands it out: header, records of
/// 16 bytes (address, count, day), and a 4 byte trailer.
Uint8List _dat(final int account, final List<int> addresses) {
  final data = ByteData(48 + addresses.length * 16 + 4);
  for (final (i, c) in 'VisitedStars'.codeUnits.indexed) {
    data.setUint8(i, c);
  }
  data
    ..setUint32(16, 200, Endian.little)
    ..setUint32(20, 48, Endian.little)
    ..setUint32(24, addresses.length, Endian.little)
    ..setUint32(28, 16, Endian.little)
    ..setUint32(32, account, Endian.little);
  for (final (i, a) in addresses.indexed) {
    data
      ..setInt64(48 + i * 16, a, Endian.little)
      ..setUint32(56 + i * 16, 1, Endian.little)
      ..setUint32(60 + i * 16, 155572, Endian.little);
  }
  data.setUint32(48 + addresses.length * 16, 0x5afec0de, Endian.little);
  return data.buffer.asUint8List();
}

List<int> _zip(final int account, final List<int> addresses) =>
    ZipEncoder().encode(
      Archive()
        ..addFile(
          ArchiveFile.bytes('readme.txt', 'VisitedStarsCache'.codeUnits),
        )
        ..addFile(
          ArchiveFile.bytes(
            '$account/VisitedStarsCache.dat',
            _dat(account, addresses),
          ),
        ),
    );

void main() {
  test('reads the systems and the commander of the zip', () {
    final stars = readVisitedStarsZip(_zip(1861072, [10477373803, 7]));
    expect(stars?.fid, 'F1861072');
    expect(stars?.addresses, [10477373803, 7]);
    expect(readVisitedStarsZip([1, 2, 3]), isNull);
    expect(readVisitedStars(Uint8List.fromList('Visited'.codeUnits)), isNull);
  });

  group('FrontierVisitedStars', () {
    late Directory dir;
    late VisitedSystems store;
    late List<int> statuses;
    late int asked;
    late DateTime clock;

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('edna_visited_stars');
      store = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
      final original = visitedStarsRequestFile;
      addTearDown(() => visitedStarsRequestFile = original);
      visitedStarsRequestFile = () => File('${dir.path}/cache/request.json');
      statuses = [];
      asked = 0;
      clock = DateTime(2026, 12, 21, 12);
      await store.upsertSystems([
        const GalaxySystem(address: 10, name: 'Sol', x: 0, y: 0, z: 0),
        const GalaxySystem(address: 20, name: 'Lave', x: 75, y: 48, z: 70),
      ]);
    });
    tearDown(() async {
      await store.close();
      dir.deleteSync(recursive: true);
    });

    FrontierVisitedStars visited() => FrontierVisitedStars.forTest(
      api: CompanionApi(
        client: () => MockClient((request) async {
          asked++;
          expect(request.url.path, '/visitedstars');
          final status = statuses.removeAt(0);
          return status == 200
              ? http.Response.bytes(_zip(42, [10, 20, 30]), 200)
              : http.Response('', status);
        }),
        token: () async => 't',
        minGap: Duration.zero,
      ),
      store: store,
      now: () => clock,
    );

    test('waits while Frontier prepares the list, also after a restart, '
        'and imports it once a day', () async {
      statuses.add(102);
      final first = visited();
      await first.start();
      expect(first.requestedAt, clock);
      expect(first.canImport, isFalse);
      expect(visitedStarsRequestFile().existsSync(), isTrue);

      // A restart: the request is taken up again once due.
      clock = clock.add(const Duration(minutes: 3));
      statuses.add(200);
      final again = visited();
      await again.load();
      expect(again.requestedAt, isNotNull);
      for (var i = 0; i < 250 && (again.last == null || again.busy); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(asked, 2);
      expect(again.last?.fid, 'F42');
      expect(again.last?.systems, 3);
      expect(again.requestedAt, isNull);
      expect(visitedStarsRequestFile().existsSync(), isFalse);

      // Systems with a known position show, without visits.
      expect(
        (await store.all(
          commander: 'F42',
        )).map((s) => (s.name, s.visits, s.lastVisit)),
        unorderedEquals([('Sol', null, null), ('Lave', null, null)]),
      );

      // Not again within a day.
      expect(again.nextImport, clock.add(const Duration(days: 1)));
      await again.start();
      expect(asked, 2);
      clock = clock.add(const Duration(days: 1, minutes: 1));
      expect(again.canImport, isTrue);
    });

    test(
      'ends when the login is missing or Frontier keeps preparing',
      () async {
        statuses.add(401);
        final stars = FrontierVisitedStars.forTest(
          api: CompanionApi(
            client: () => MockClient((_) async => http.Response('', 401)),
            token: () async => 't',
            renewToken: () async => null,
          ),
          store: store,
          now: () => clock,
        );
        await stars.start();
        expect(stars.problem, 'Log in at Frontier first');
        expect(stars.requestedAt, isNull);

        statuses
          ..clear()
          ..add(102);
        final waiting = visited();
        await waiting.start();
        clock = clock.add(const Duration(hours: 1));
        statuses.add(102);
        // Due again: a fresh load takes it up and gives up.
        final later = visited();
        await later.load();
        for (var i = 0; i < 250 && (later.requestedAt != null || later.busy); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(
          later.problem,
          'Frontier did not hand the list out within an hour',
        );
        expect(later.last, isNull);
      },
    );
  });
}
