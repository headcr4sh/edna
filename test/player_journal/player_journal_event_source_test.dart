import 'dart:async' show StreamIterator;
import 'dart:io' show Directory, File, FileMode;

import 'package:edna/player_journal/journal_log_file.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

const _fast = Duration(milliseconds: 10);

/// A source on [dir] which looks for changes quickly, as tests need it.
LocalPlayerJournalEventRecordSource _source(final Directory dir) =>
    LocalPlayerJournalEventRecordSource(
      dir,
      retryInterval: _fast,
      pollInterval: _fast,
      newFileCheckInterval: const Duration(milliseconds: 50),
    );

String _line(final String time, final String event, [final String more = '']) =>
    '{ "timestamp":"2023-01-01T$time", "event":"$event"$more }\n';

/// Takes the next record of [events], failing after a few seconds.
Future<PlayerJournalEventRecord> _next(
  final StreamIterator<PlayerJournalEventRecord> events,
) async {
  final hasNext = await events.moveNext().timeout(const Duration(seconds: 5));
  expect(hasNext, isTrue);
  return events.current;
}

void main() {
  group('PlayerJournalEventSource', () {
    test('.journalFilePattern() recognizes valid Journal file names', () {
      final regexMatch = journalFilePattern.firstMatch(
        'Journal.210323223612.01.log',
      );
      expect(regexMatch != null, true);
      expect(regexMatch!.namedGroup('datestamp'), '210323223612');
      expect(regexMatch.namedGroup('part'), '01');
      final newMatch = journalFilePattern.firstMatch(
        'Journal.2023-01-01T000000.02.log',
      );
      expect(newMatch!.namedGroup('datestamp'), '2023-01-01T000000');
      expect(newMatch.namedGroup('part'), '02');
    });
    test('.journalFilePattern() ignores invalid Journal file names', () {
      for (final name in [
        'NotAJournal.210323223612.01.log',
        'Journal.2015-01-02T123456-01.log',
        'Journal.210323223612.01.log.bak',
        'Journal1861072.cache',
      ]) {
        expect(journalFilePattern.firstMatch(name), isNull, reason: name);
      }
    });
    test(
      '.local(path: \$testdata).currentJournalFile() finds the latest journal file',
      () async {
        final journalPath = Directory(
          path.join(
            path.current,
            'test',
            'player_journal',
            'testdata',
            'journal01',
          ),
        );
        assert(journalPath.existsSync());
        final eventSource =
            PlayerJournalEventRecordSource.local(path: journalPath)
                as LocalPlayerJournalEventRecordSource;
        final currentJournalFile = await eventSource.currentJournalLogFile(
          forceRefresh: true,
        );
        expect(
          path.basename(currentJournalFile.path),
          'Journal.210430110100.01.log',
        );
      },
    );
    test(
      '.local(path: \$testdata).stream().first works as supposed to',
      () async {
        final journalPath = Directory(
          path.join(
            path.current,
            'test',
            'player_journal',
            'testdata',
            'journal01',
          ),
        );
        assert(journalPath.existsSync());
        final eventSource = PlayerJournalEventRecordSource.local(
          path: journalPath,
        );
        final stream = eventSource.stream();
        final firstRecord = await stream.first;
        expect(firstRecord.event, PlayerJournalFileheaderEventRecord.type);
      },
    );
  });

  group('journal log file names', () {
    final dir = Directory(
      path.join(path.current, 'test', 'player_journal', 'testdata', 'journal'),
    );

    test('are ordered by time across both name formats', () async {
      final files = await journalLogFiles(playerJournalPath: dir);
      expect(files.map((f) => f.toString()), [
        'Journal.200101000000.01.log',
        'Journal.210101000000.01.log',
        'Journal.2022-01-01T000000.01.log',
        'Journal.2023-01-01T000000.01.log',
      ]);
      final current = await currentJournalLogFile(playerJournalPath: dir);
      expect(path.basename(current!.path), 'Journal.2023-01-01T000000.01.log');
    });

    test('parse the time and part of both formats', () {
      final old = JournalLogFileName.of(File('Journal.210430110100.01.log'))!;
      expect(old.started, DateTime.utc(2021, 4, 30, 11, 1));
      expect(old.part, 1);
      final current = JournalLogFileName.of(
        File('Journal.2024-11-01T120000.02.log'),
      )!;
      expect(current.started, DateTime.utc(2024, 11, 1, 12));
      expect(current.part, 2);
      final continued = JournalLogFileName.of(
        File('Journal.2024-11-01T120000.03.log'),
      )!;
      expect(continued.isNewerThan(current), isTrue);
      expect(current.isNewerThan(old), isTrue);
    });

    test('nextJournalLogFile only returns newer files', () async {
      final newest = File(
        path.join(dir.path, 'Journal.2023-01-01T000000.01.log'),
      );
      final older = File(path.join(dir.path, 'Journal.210101000000.01.log'));
      expect(
        await nextJournalLogFile(
          playerJournalPath: dir,
          currentJournalFile: newest,
        ),
        isNull,
      );
      expect(
        path.basename(
          (await nextJournalLogFile(
            playerJournalPath: dir,
            currentJournalFile: older,
          ))!.path,
        ),
        'Journal.2023-01-01T000000.01.log',
      );
    });
  });

  group('LocalPlayerJournalEventRecordSource', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('edna_journal_');
    });
    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('replays the current file, then moves on after Shutdown', () async {
      File(
        path.join(dir.path, 'Journal.2022-12-31T000000.01.log'),
      ).writeAsStringSync(_line('00:00:00Z', 'Fileheader', ', "part":1'));
      final current =
          File(path.join(dir.path, 'Journal.2023-01-01T000000.01.log'))
            ..writeAsStringSync(
              _line('00:00:00Z', 'Fileheader', ', "part":1') +
                  _line(
                    '00:00:01Z',
                    'Commander',
                    ', "FID":"F1", "Name":"Jameson"',
                  ) +
                  _line('00:00:02Z', 'Shutdown'),
            );
      final events = StreamIterator(_source(dir).stream());
      expect((await _next(events)).event, 'Fileheader');
      expect((await _next(events)).event, 'Commander');
      expect((await _next(events)).event, 'Shutdown');
      expect(current.existsSync(), isTrue);
      File(
        path.join(dir.path, 'Journal.2023-01-01T010000.01.log'),
      ).writeAsStringSync(_line('01:00:00Z', 'Fileheader', ', "part":1'));
      final next = await _next(events);
      expect(next.event, 'Fileheader');
      expect(next.timestamp, DateTime.utc(2023, 1, 1, 1));
      await events.cancel();
    });

    test('marks the end of what it caught up on, then follows', () async {
      final current =
          File(path.join(dir.path, 'Journal.2023-01-01T000000.01.log'))
            ..writeAsStringSync(
              [
                _line('00:00:00Z', 'Fileheader', ', "part":1'),
                _line('00:00:01Z', 'Music', ', "MusicTrack":"MainMenu"'),
                // Not an event E.D.N.A. knows: the one before ends the replay.
                _line('00:00:02Z', 'NewInV9'),
                // The game is still writing this line.
                '{ "timestamp":"2023-01-01T00:00:03Z", "ev',
              ].join(),
            );
      final events = StreamIterator(_source(dir).stream());
      final header = await _next(events);
      expect(header.endsReplay, isFalse);
      expect(header.replayed, isTrue);
      final music = await _next(events);
      expect(music.event, 'Music');
      expect(music.endsReplay, isTrue);
      expect(music.replayed, isTrue);
      current.writeAsStringSync(
        'ent":"Music", "MusicTrack":"Exploration" }\n',
        mode: FileMode.append,
      );
      final live = await _next(events);
      expect(live.string('MusicTrack'), 'Exploration');
      expect(live.endsReplay, isFalse);
      expect(live.replayed, isFalse);
      await events.cancel();
    });

    test('what is appended while it catches up is news', () async {
      final count = 2000;
      final current =
          File(path.join(dir.path, 'Journal.2023-01-01T000000.01.log'))
            ..writeAsStringSync(
              _line('00:00:00Z', 'Fileheader', ', "part":1') +
                  _line('00:00:01Z', 'Music', ', "MusicTrack":"MainMenu"') *
                      count,
            );
      final events = StreamIterator(_source(dir).stream());
      expect((await _next(events)).event, 'Fileheader');
      current.writeAsStringSync(
        _line('00:00:02Z', 'Music', ', "MusicTrack":"Exploration"'),
        mode: FileMode.append,
      );
      for (var i = 1; i <= count; i++) {
        final record = await _next(events);
        expect(record.replayed, isTrue);
        expect(record.endsReplay, i == count);
      }
      final live = await _next(events);
      expect(live.string('MusicTrack'), 'Exploration');
      expect(live.replayed, isFalse);
      await events.cancel();
    });

    group('closed, reads nothing more', () {
      Future<void> nothingAfter(
        final LocalPlayerJournalEventRecordSource source,
        final List<String> read,
        final void Function() write,
      ) async {
        final before = [...read];
        source.close();
        write();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(read, before);
      }

      LocalPlayerJournalEventRecordSource follow(final List<String> read) =>
          _source(dir)..stream().listen((r) => read.add(r.event));
      File log(final String hour) =>
          File(path.join(dir.path, 'Journal.2023-01-01T${hour}0000.01.log'));
      final header = _line('00:00:00Z', 'Fileheader', ', "part":1');

      test('at the end of the file', () async {
        final read = <String>[];
        final file = log('00')..writeAsStringSync(header);
        final source = follow(read);
        while (read.isEmpty) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        await nothingAfter(source, read, () {
          file.writeAsStringSync(header, mode: FileMode.append);
          log('01').writeAsStringSync(header);
        });
      });

      test('while it catches up', () async {
        final read = <String>[];
        log('00').writeAsStringSync(header * 5000);
        final source = follow(read);
        while (read.isEmpty) {
          await Future<void>.delayed(Duration.zero);
        }
        await nothingAfter(source, read, () {});
        expect(read.length, lessThan(5000));
      });

      test('while it waits for a file', () async {
        final read = <String>[];
        final source = follow(read);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await nothingAfter(
          source,
          read,
          () => log('00').writeAsStringSync(header),
        );
      });
    });

    test(
      'switches to a newer file when a session ends without Shutdown',
      () async {
        final crashed = File(path.join(dir.path, 'Journal.230101000000.01.log'))
          ..writeAsStringSync(
            _line('00:00:00Z', 'Fileheader', ', "part":1') +
                _line('00:00:01Z', 'Music', ', "MusicTrack":"MainMenu"'),
          );
        final source = _source(dir);
        final events = StreamIterator(source.stream());
        expect((await _next(events)).event, 'Fileheader');
        expect((await _next(events)).event, 'Music');
        expect(source.activeFile, crashed.path);

        // The game crashes after one more line, then a new session starts -
        // in the other file name format.
        crashed.writeAsStringSync(
          _line('00:00:02Z', 'Music', ', "MusicTrack":"Exploration"') +
              // Valid JSON, but the writer never completed this record.
              _line(
                '00:00:03Z',
                'MissionAccepted',
                ', "MissionID":42',
              ).trimRight(),
          mode: FileMode.append,
        );
        final restarted =
            File(path.join(dir.path, 'Journal.2023-01-01T020000.01.log'))
              ..writeAsStringSync(
                _line('02:00:00Z', 'Fileheader', ', "part":1') +
                    _line(
                      '02:00:01Z',
                      'Commander',
                      ', "FID":"F1", "Name":"Jameson"',
                    ),
              );

        final last = await _next(events);
        expect(last.event, 'Music');
        expect(last.string('MusicTrack'), 'Exploration');
        final header = await _next(events);
        expect(header.event, 'Fileheader');
        expect(header.timestamp, DateTime.utc(2023, 1, 1, 2));
        expect((await _next(events)).event, 'Commander');
        expect(source.activeFile, restarted.path);
        await events.cancel();
      },
    );

    test('skips malformed and waits for partially written lines', () async {
      final file = File(path.join(dir.path, 'Journal.2023-01-01T000000.01.log'))
        ..writeAsStringSync(
          '${_line('00:00:00Z', 'Fileheader', ', "part":1')}'
          '{ "timestamp":"2023-01-01T00:00:01Z", ]\n'
          'garbage\n'
          '\n'
          '[1, 2, 3]\n'
          '${_line('00:00:02Z', 'Music', ', "MusicTrack":"MainMenu"')}',
        );
      final events = StreamIterator(_source(dir).stream());
      expect((await _next(events)).event, 'Fileheader');
      expect((await _next(events)).event, 'Music');

      // The game writes a line in two goes.
      final line = _line(
        '00:00:03Z',
        'Commander',
        ', "FID":"F1", "Name":"Jameson"',
      );
      file.writeAsStringSync(line.substring(0, 20), mode: FileMode.append);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      file.writeAsStringSync(line.substring(20), mode: FileMode.append);
      final commander = await _next(events);
      expect(commander, isA<PlayerJournalCommanderEventRecord>());
      expect((commander as PlayerJournalCommanderEventRecord).name, 'Jameson');

      // Bytes which are not UTF-8 make a line malformed, not the journal.
      file.writeAsBytesSync([0xff, 0xfe, 0x0a], mode: FileMode.append);
      file.writeAsStringSync(
        _line('00:00:04Z', 'Shutdown'),
        mode: FileMode.append,
      );
      expect((await _next(events)).event, 'Shutdown');
      await events.cancel();
    });

    test('attaches the companion file to the event announcing it', () async {
      final now = DateTime.now().toUtc();
      final stamp = '${now.toIso8601String().substring(0, 19)}Z';
      File(path.join(dir.path, 'Market.json')).writeAsStringSync(
        '{ "timestamp":"$stamp", "event":"Market", "MarketID":128, '
        '"StationName":"Jameson Memorial", "Items":[ { "id":1, "Name":"\$gold_name;" } ] }',
      );
      File(
        path.join(dir.path, 'Journal.2023-01-01T000000.01.log'),
      ).writeAsStringSync(
        // A replayed market event: the file belongs to a later one.
        '{ "timestamp":"2023-01-01T00:00:00Z", "event":"Market", "MarketID":127 }\n'
        '{ "timestamp":"$stamp", "event":"Market", "MarketID":128, "StationName":"Jameson Memorial" }\n'
        '{ "timestamp":"$stamp", "event":"Cargo", "Vessel":"Ship", "Count":0, "Inventory":[] }\n',
      );
      final source = _source(dir);
      final events = StreamIterator(source.stream());
      final replayed = await _next(events);
      expect(replayed.companion, isNull);
      final market = await _next(events);
      expect(market, isA<PlayerJournalMarketEventRecord>());
      expect(market.companion?['Items'], hasLength(1));
      expect(market.rawJson.containsKey('Items'), isFalse);
      expect(
        source.companionFiles!.latest(CompanionFile.market)?['MarketID'],
        128,
      );
      // The hold is in the event itself; no file is read.
      final cargo = await _next(events);
      expect(cargo.companion, isNull);
      await events.cancel();
    });
  });
}
