import 'dart:io' show Directory, File;

import 'package:edna/player_journal/player_journal.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

void main() {
  group('CompanionFiles', () {
    late Directory dir;
    late CompanionFiles files;
    final now = DateTime.utc(2024, 11, 1, 12, 0, 30);

    PlayerJournalEventRecord event(
      final String name, [
      final String time = '2024-11-01T12:00:30Z',
      final String more = '',
    ]) => PlayerJournalEventRecord.fromString(
      '{ "timestamp":"$time", "event":"$name"$more }',
    );

    void write(final CompanionFile file, final String content) =>
        File(path.join(dir.path, file.fileName)).writeAsStringSync(content);

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('edna_companion_');
      files = CompanionFiles(
        dir,
        retries: 20,
        retryDelay: const Duration(milliseconds: 10),
        clock: () => now,
      );
    });
    tearDown(() async {
      files.dispose();
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('knows which event announces which file', () {
      expect(
        CompanionFiles.announcedBy(event('ModuleInfo')),
        CompanionFile.modulesInfo,
      );
      expect(
        CompanionFiles.announcedBy(event('NavRoute')),
        CompanionFile.navRoute,
      );
      expect(CompanionFiles.announcedBy(event('Cargo')), CompanionFile.cargo);
      expect(
        CompanionFiles.announcedBy(
          event('Cargo', '2024-11-01T12:00:30Z', ', "Inventory":[]'),
        ),
        isNull,
      );
      expect(CompanionFiles.announcedBy(event('FSDJump')), isNull);
      expect(CompanionFiles.announcedBy(event('NoSuchEvent')), isNull);
    });

    test('attaches each companion file to its event', () async {
      for (final (name, file) in [
        ('Market', CompanionFile.market),
        ('NavRoute', CompanionFile.navRoute),
        ('ModuleInfo', CompanionFile.modulesInfo),
        ('Outfitting', CompanionFile.outfitting),
        ('Shipyard', CompanionFile.shipyard),
        ('Backpack', CompanionFile.backpack),
        ('ShipLocker', CompanionFile.shipLocker),
        ('FCMaterials', CompanionFile.fcMaterials),
        ('Cargo', CompanionFile.cargo),
      ]) {
        write(
          file,
          '{ "timestamp":"2024-11-01T12:00:30Z", "event":"$name", "Data":"$name" }',
        );
        final record = event(name);
        var notified = 0;
        void listener() => notified++;
        files.listenable(file).addListener(listener);
        expect(await files.attach(record), isTrue, reason: name);
        files.listenable(file).removeListener(listener);
        expect(record.companion?['Data'], name);
        expect(record.rawJson.containsKey('Data'), isFalse);
        expect(files.latest(file)?['Data'], name);
        expect(notified, 1, reason: name);
      }
    });

    test('the sample ModulesInfo.json belongs to its journal event', () async {
      final sample = CompanionFiles(
        Directory(path.join('test', 'player_journal', 'testdata', 'journal01')),
        clock: () => DateTime.utc(2021, 4, 30, 9, 6, 21),
      );
      final record = event('ModuleInfo', '2021-04-30T09:06:21Z');
      expect(await sample.attach(record), isTrue);
      expect(record.list('Modules'), isNull);
      expect(record.companion?['Modules'], isNotEmpty);
      sample.dispose();
    });

    test('waits for a file the game writes after the event', () async {
      write(
        CompanionFile.navRoute,
        '{ "timestamp":"2024-11-01T12:00:00Z", "event":"NavRoute", "Route":[] }',
      );
      final record = event('NavRoute') as PlayerJournalNavRouteEventRecord;
      final attached = files.attach(record);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      // Half written first, then complete.
      write(CompanionFile.navRoute, '{ "timestamp":"2024-11-01T12:00:30Z", ');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      write(
        CompanionFile.navRoute,
        '{ "timestamp":"2024-11-01T12:00:30Z", "event":"NavRoute", '
        '"Route":[ { "StarSystem":"Sol", "SystemAddress":10477373803, '
        '"StarPos":[0,0,0], "StarClass":"G" } ] }',
      );
      expect(await attached, isTrue);
      expect(record.route.single.starSystem, 'Sol');
      expect(record.route.single.starPos, [0.0, 0.0, 0.0]);
    });

    test('gives up on a file which never matches', () async {
      write(
        CompanionFile.market,
        '{ "timestamp":"2024-11-01T12:00:00Z", "event":"Market" }',
      );
      final record = event('Market');
      expect(await files.attach(record), isFalse);
      expect(record.companion, isNull);
    });

    test('does not attach newer files to replayed events', () async {
      write(
        CompanionFile.market,
        '{ "timestamp":"2024-11-01T12:00:30Z", "event":"Market" }',
      );
      final record = event('Market', '2024-10-01T08:00:00Z');
      final watch = Stopwatch()..start();
      expect(await files.attach(record), isFalse);
      expect(record.companion, isNull);
      expect(files.latest(CompanionFile.market), isNull);
      // Old events are not waited for.
      expect(watch.elapsedMilliseconds, lessThan(150));
    });

    test('reads a file once for all the older events', () async {
      const content = '{ "timestamp":"2024-10-01T09:00:00Z" }';
      write(CompanionFile.market, content);
      expect(
        await files.attach(event('Market', '2024-10-01T08:00:00Z')),
        isFalse,
      );
      // Only a second look at the file would find this.
      write(CompanionFile.market, '{ "timestamp":"2024-10-01T08:30:00Z" }');
      expect(
        await files.attach(event('Market', '2024-10-01T08:30:00Z')),
        isFalse,
      );
      // It may belong to an event which is not older.
      write(CompanionFile.market, content);
      expect(
        await files.attach(event('Market', '2024-10-01T09:00:00Z')),
        isTrue,
      );
    });

    test('a missing file attaches nothing', () async {
      final record = event('Shipyard', '2024-10-01T08:00:00Z');
      expect(await files.attach(record), isFalse);
      expect(await files.read(CompanionFile.shipyard), isNull);
    });
  });
}
