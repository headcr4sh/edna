import 'dart:async' show unawaited;
import 'dart:convert' show LineSplitter, utf8;
import 'dart:io' show Directory, File, FileMode, IOSink;

import 'package:path/path.dart' as path;
import 'package:file/memory.dart' show FileSystemStyle, MemoryFileSystem;
import 'package:test/test.dart';
import 'package:edna/player_journal/file_tailer.dart';

late Directory tmpDir;

/// Test data
List<String> movies = [
  'Star Wars Episode IV - A New Hope',
  'Star Wars Episode V - The Empire Strikes Back',
  'Star Wars Episode VI - Return of the Jedi',
  'Star Wars Episode VII - The Force Awakens',
];

typedef AsyncCallback = Future<void> Function();

class FileContentsTester {
  final File _file;
  final List<String> _lines;
  final AsyncCallback? _onClose;
  final IOSink _ioSink;
  int _linesWritten = 0;
  FileContentsTester(final File file, final List<String> lines, {this._onClose})
    : _file = file,
      _lines = lines,
      _ioSink = file.openWrite(mode: FileMode.writeOnlyAppend);

  File get file => _file;

  bool get hasNext {
    return _linesWritten < _lines.length;
  }

  Future<void> writeNext() async {
    if (hasNext) {
      _ioSink.writeln(_lines[_linesWritten]);
      await _ioSink.flush();
      _linesWritten++;
    } else {
      throw StateError('Cannot write data past last line.');
    }
  }

  Future<void> writeAll() async {
    while (hasNext) {
      await writeNext();
    }

    await _ioSink.flush();
    await _ioSink.close();
    if (_onClose != null) {
      await _onClose();
    }
  }
}

/// Everything [tailer] reads, as lines, until it ends.
Future<List<String>> _lines(final FileTailer tailer) => tailer
    .stream()
    .transform(utf8.decoder)
    .transform(const LineSplitter())
    .toList();

void main() {
  setUp(() async {
    tmpDir = await Directory.systemTemp.createTemp('dart-file-tailer_');
  });
  tearDown(() async {
    if (await tmpDir.exists()) {
      await tmpDir.delete(recursive: true);
    }
  });
  group('FileTailer', () {
    final fs = MemoryFileSystem(style: FileSystemStyle.posix);

    test('Default constructor / factory', () {
      // The file is not touched before it is streamed, so it need not exist.
      final file = fs.file('/tmp/does-not-exist.txt');
      final tailer = FileTailer(file);
      expect(tailer.file, file);
    });

    test('a missing file which is not followed yields nothing', () async {
      final tailer = FileTailer(fs.file('/tmp/does-not-exist.txt'));
      expect(await _lines(tailer), isEmpty);
    });

    test('rejects malformed positions', () {
      final file = fs.file('/x.txt');
      expect(() => FileTailer(file, lines: 'ten'), throwsArgumentError);
      expect(() => FileTailer(file, bytes: '-3'), throwsArgumentError);
      expect(
        () => FileTailer(file, lines: '1', bytes: '1'),
        throwsArgumentError,
      );
    });

    test('rejects buffers, pauses and counts it cannot work with', () {
      final file = fs.file('/x.txt');
      expect(() => FileTailer(file, bufferSize: 0), throwsArgumentError);
      expect(
        () => FileTailer(file, readTimeout: Duration.zero),
        throwsArgumentError,
      );
      expect(
        () => FileTailer(file, bytes: '99999999999999999999999'),
        throwsArgumentError,
      );
    });

    test('is streamed once', () {
      final tailer = FileTailer.fromStart(fs.file('/x.txt'));
      tailer.stream();
      expect(tailer.stream, throwsStateError);
    });

    test('tail()', () async {
      final file = await File(path.join(tmpDir.path, 'movies.txt')).create();
      final tailer = FileTailer(file, follow: true);
      final tester = FileContentsTester(
        file,
        movies,
        onClose: () async => await tailer.cancel(pos: await file.length()),
      );

      var idx = 0;

      await Future.wait([
        tester.writeAll(),
        tailer
            .stream()
            .transform(utf8.decoder)
            .transform(LineSplitter())
            .forEach((line) async {
              expect(line, movies[idx]);
              idx++;
            }),
      ]);

      expect(movies.length, idx);
    });

    test('cancel() before streaming completes right away', () async {
      final tailer = FileTailer.fromStart(fs.file('/nothing.txt'));
      await tailer.cancel().timeout(const Duration(seconds: 1));
    });
  });

  group('FileTailer lines mode', () {
    final fs = MemoryFileSystem(style: FileSystemStyle.posix);
    final numbered = [for (var i = 1; i <= 25; i++) 'line $i'];

    File write(final String name, final String content) =>
        fs.file('/$name')..writeAsStringSync(content);

    test('reads the last ten lines by default', () async {
      final file = write('a.txt', '${numbered.join('\n')}\n');
      expect(await _lines(FileTailer(file)), numbered.sublist(15));
    });

    test(
      'NUM reads the last NUM lines, with or without final newline',
      () async {
        final withNewline = write('b.txt', '${numbered.join('\n')}\n');
        final without = write('c.txt', numbered.join('\n'));
        for (final file in [withNewline, without]) {
          expect(await _lines(FileTailer(file, lines: '3')), [
            'line 23',
            'line 24',
            'line 25',
          ]);
          expect(await _lines(FileTailer(file, lines: '0')), isEmpty);
          expect(await _lines(FileTailer(file, lines: '100')), numbered);
        }
      },
    );

    test('+NUM starts at line NUM', () async {
      final file = write('d.txt', '${numbered.join('\n')}\n');
      expect(await _lines(FileTailer(file, lines: '+24')), [
        'line 24',
        'line 25',
      ]);
      expect(await _lines(FileTailer(file, lines: '+1')), numbered);
      expect(await _lines(FileTailer(file, lines: '+0')), numbered);
      expect(await _lines(FileTailer(file, lines: '+26')), isEmpty);
    });

    test('counts lines across buffer boundaries', () async {
      final long = [for (var i = 0; i < 2000; i++) 'entry number $i'];
      final file = write('e.txt', '${long.join('\n')}\n');
      expect(
        await _lines(FileTailer(file, lines: '1500', bufferSize: 64)),
        long.sublist(500),
      );
      expect(
        await _lines(FileTailer(file, lines: '+1999', bufferSize: 64)),
        long.sublist(1998),
      );
    });

    test('bytes mode', () async {
      final file = write('f.txt', 'abcdef\nghij\n');
      expect(await _lines(FileTailer(file, bytes: '5')), ['ghij']);
      expect(await _lines(FileTailer(file, bytes: '+7')), ['ghij']);
      expect(await _lines(FileTailer(file, bytes: '+100')), isEmpty);
    });

    test('follows what is appended after the last lines', () async {
      final file = File(path.join(tmpDir.path, 'follow.txt'))
        ..writeAsStringSync('${numbered.join('\n')}\n');
      final tailer = FileTailer(
        file,
        lines: '2',
        follow: true,
        readTimeout: const Duration(milliseconds: 10),
      );
      final received = <String>[];
      final done = tailer
          .stream()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .forEach(received.add);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      file.writeAsStringSync('appended\n', mode: FileMode.append);
      await tailer.cancel(pos: file.lengthSync());
      await done;
      expect(received, ['line 24', 'line 25', 'appended']);
    });

    test('a slow listener is not held up a poll at a time', () async {
      // Many chunks, each read only after the listener is done with the one
      // before: resumed at once, not after the next poll (a minute here).
      final file = File(path.join(tmpDir.path, 'big.txt'))
        ..writeAsStringSync('x' * 64 * 1024);
      final tailer = FileTailer(
        file,
        bytes: '+0',
        follow: true,
        bufferSize: 1024,
        readTimeout: const Duration(minutes: 1),
      );
      var read = 0;
      await for (final chunk in tailer.stream().timeout(
        const Duration(seconds: 10),
      )) {
        await Future<void>.delayed(Duration.zero);
        read += chunk.length;
        if (read == 64 * 1024) break;
      }
      expect(read, 64 * 1024);
    });

    test('a cancel wakes a waiting tailer at once', () async {
      final file = File(path.join(tmpDir.path, 'idle.txt'))
        ..writeAsStringSync('');
      final tailer = FileTailer(
        file,
        bytes: '+0',
        follow: true,
        readTimeout: const Duration(minutes: 1),
      );
      final done = tailer.stream().toList();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tailer.cancel().timeout(const Duration(seconds: 5));
      expect(await done, isEmpty);
    });

    test('a later cancel does not put off an earlier one', () async {
      final file = File(path.join(tmpDir.path, 'stop.txt'))
        ..writeAsStringSync('');
      final tailer = FileTailer(
        file,
        bytes: '+0',
        follow: true,
        readTimeout: const Duration(milliseconds: 10),
      );
      final done = tailer.stream().toList();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final stopped = tailer.cancel();
      // Stop only once 1000 bytes were read - which never come.
      unawaited(tailer.cancel(pos: 1000));
      await stopped.timeout(const Duration(seconds: 5));
      expect(await done, isEmpty);
    });
  });
}
