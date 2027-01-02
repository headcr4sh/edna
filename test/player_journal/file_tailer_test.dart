import 'dart:async' show unawaited;
import 'dart:convert' show LineSplitter, utf8;
import 'dart:io' show Directory, File, FileMode, IOSink;

import 'package:path/path.dart' as path;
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

/// A file in [tmpDir] holding [content].
File _write(final String name, final String content) =>
    File(path.join(tmpDir.path, name))..writeAsStringSync(content);

/// The lines [tailer] reads until it ends.
Future<List<String>> _lines(final FileTailer tailer) => tailer
    .stream()
    .transform(utf8.decoder)
    .transform(const LineSplitter())
    .toList();

/// The lines of [file] from the byte offset [from] up to its current end.
Future<List<String>> _linesFrom(final File file, final int from) async {
  final tailer = FileTailer(file, from: from);
  final lines = _lines(tailer);
  await tailer.cancel(pos: file.lengthSync());
  return lines;
}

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
    test('rejects an offset and a pause it cannot work with', () {
      final file = File(path.join(tmpDir.path, 'x.txt'));
      expect(() => FileTailer(file, from: -3), throwsArgumentError);
      expect(
        () => FileTailer(file, readTimeout: Duration.zero),
        throwsArgumentError,
      );
    });

    test('is streamed once', () {
      final tailer = FileTailer(File(path.join(tmpDir.path, 'x.txt')));
      tailer.stream();
      expect(tailer.stream, throwsStateError);
    });

    test('tail()', () async {
      final file = await File(path.join(tmpDir.path, 'movies.txt')).create();
      final tailer = FileTailer(file);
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
      final tailer = FileTailer(File(path.join(tmpDir.path, 'nothing.txt')));
      await tailer.cancel().timeout(const Duration(seconds: 1));
    });

    test(
      'starts at the byte offset, or at the end of a shorter file',
      () async {
        final file = _write('offset.txt', 'abcdef\nghij\n');
        expect(await _linesFrom(file, 0), ['abcdef', 'ghij']);
        expect(await _linesFrom(file, 7), ['ghij']);
        expect(await _linesFrom(file, 100), isEmpty);
      },
    );

    test('follows what is appended', () async {
      final file = _write('follow.txt', 'line 1\nline 2\n');
      final tailer = FileTailer(
        file,
        from: 'line 1\n'.length,
        readTimeout: const Duration(milliseconds: 10),
      );
      final received = _lines(tailer);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      file.writeAsStringSync('appended\n', mode: FileMode.append);
      await tailer.cancel(pos: file.lengthSync());
      expect(await received, ['line 2', 'appended']);
    });

    test('waits for a file which does not exist yet', () async {
      final file = File(path.join(tmpDir.path, 'later.txt'));
      final tailer = FileTailer(
        file,
        readTimeout: const Duration(milliseconds: 10),
      );
      final received = _lines(tailer);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      file.writeAsStringSync('created\n');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tailer.cancel(pos: file.lengthSync());
      expect(await received, ['created']);
    });

    test('a slow listener is not held up a poll at a time', () async {
      // Many chunks, each read only after the listener is done with the one
      // before: resumed at once, not after the next poll (a minute here).
      const size = 2 * 1024 * 1024;
      final file = _write('big.txt', 'x' * size);
      final tailer = FileTailer(file, readTimeout: const Duration(minutes: 1));
      var read = 0;
      var chunks = 0;
      await for (final chunk in tailer.stream().timeout(
        const Duration(seconds: 10),
      )) {
        await Future<void>.delayed(Duration.zero);
        read += chunk.length;
        chunks++;
        if (read == size) break;
      }
      expect(read, size);
      expect(chunks, greaterThan(10));
    });

    test('a cancel wakes a waiting tailer at once', () async {
      final file = _write('idle.txt', '');
      final tailer = FileTailer(file, readTimeout: const Duration(minutes: 1));
      final done = tailer.stream().toList();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tailer.cancel().timeout(const Duration(seconds: 5));
      expect(await done, isEmpty);
    });

    test('a later cancel does not put off an earlier one', () async {
      final file = _write('stop.txt', '');
      final tailer = FileTailer(
        file,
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
