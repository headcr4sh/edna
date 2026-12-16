import 'dart:async';
import 'dart:io';

import 'package:edna/app_mode.dart';
import 'package:edna/app_settings.dart';
import 'package:edna/camera/gallery.dart';
import 'package:edna/camera/screenshot_format.dart';
import 'package:edna/camera/screenshot_journal.dart';
import 'package:edna/camera/screenshot_metadata.dart';
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournal, PlayerJournalEventRecord;
import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, compute;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as path;

/// Progress of an explicit batch, independent of screenshots taken while it runs.
final class ScreenshotProgress {
  const ScreenshotProgress({
    required this.running,
    this.total = 0,
    this.converted = 0,
    this.skipped = 0,
    this.failed = 0,
    this.directoryError = false,
    this.journalError = false,
  });

  final bool running, directoryError, journalError;
  final int total, converted, skipped, failed;
  int get done => converted + skipped + failed;
}

enum _Result { converted, skipped, failed }

typedef _Options = ({
  ScreenshotFormat format,
  bool archive,
  bool lossless,
  int quality,
});

/// The journal and the manual button share one queue. Run one picture at a
/// time in a worker isolate so high-resolution photos don't stall the HUD.
final class ScreenshotConverter {
  ScreenshotConverter({
    required this._refresh,
    this._directory = picturesDirectory,
    this._journal = PlayerJournal.journalDirectory,
  });

  final Future<void> Function() _refresh;
  final Directory? Function() _directory;
  final Directory? Function() _journal;
  final _names = ScreenshotNames();
  final _progress = ValueNotifier<ScreenshotProgress?>(null);
  ValueListenable<ScreenshotProgress?> get progress => _progress;
  Future<void> _tail = Future.value();
  bool _stop = false;

  /// Finish the current file before stopping the manual batch.
  void stop() => _stop = true;

  _Options get _options {
    final settings = EdnaAppSettings();
    final format = settings.screenshotFormat;
    return (
      format: format,
      archive: settings.archiveOriginalScreenshots,
      lossless: settings.screenshotWebpLossless,
      quality: format == ScreenshotFormat.jpeg
          ? settings.screenshotJpegQuality
          : settings.screenshotWebpQuality,
    );
  }

  void clearContext() => _names.clear();

  /// Replay establishes who is flying and where. Returns the completion of a
  /// live conversion when one starts.
  Future<void>? onJournalEvent(
    PlayerJournalEventRecord event, {
    bool loading = false,
  }) {
    final shot = _names.read(event.rawJson);
    if (event.event != 'Screenshot' ||
        loading ||
        event.replayed ||
        event.endsReplay ||
        EdnaAppSettings().mode != EdnaAppMode.server) {
      return null;
    }
    final directory = _directory();
    if (directory == null) return null;
    if (shot != null && EdnaAppSettings().convertScreenshots) {
      return _convertPhoto(directory, shot, _options);
    }
    unawaited(Future<void>.delayed(const Duration(seconds: 3), _refresh));
    return null;
  }

  Future<void> _convertPhoto(
    Directory directory,
    JournalScreenshot shot,
    _Options options,
  ) async {
    // The game can report the capture before it finishes writing the BMP.
    final file = File(path.join(directory.path, shot.file));
    final stat = await _waitForBitmap(file);
    final settings = EdnaAppSettings();
    if (stat != null &&
        settings.mode == EdnaAppMode.server &&
        settings.convertScreenshots) {
      await _enqueue(file, options, shot, expected: stat);
    }
    await _refresh();
  }

  static Future<FileStat?> _waitForBitmap(File file) async {
    for (var attempt = 0; attempt < 30; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      try {
        if (await FileSystemEntity.type(file.path, followLinks: false) !=
            FileSystemEntityType.file) {
          continue;
        }
        final header = await file
            .openRead(0, 6)
            .expand((chunk) => chunk)
            .toList();
        if (header.length != 6) continue;
        final size = _bitmapSize(header);
        final stat = await file.stat();
        if (size >= 14 && stat.size >= size) {
          return stat;
        }
      } on FileSystemException {
        // The game can still hold an exclusive lock on Windows.
      }
    }
    app.log(
      'Screenshot did not finish writing: ${path.basename(file.path)}',
      name: 'Camera',
      level: 900,
    );
    return null;
  }

  /// Match the pictures on disk against all journals independently of
  /// the active session and the gallery's display limit.
  Future<void> convertExisting() async {
    final settings = EdnaAppSettings();
    if (settings.mode != EdnaAppMode.server ||
        _progress.value?.running == true) {
      return;
    }
    _stop = false;
    final options = _options;
    _progress.value = const ScreenshotProgress(running: true);
    final files = <File>[];
    try {
      final dir = _directory();
      if (dir == null) {
        throw const FileSystemException('No screenshots directory');
      }
      for (final folder in galleryDirectories(dir)) {
        await for (final entity in folder.list(followLinks: false)) {
          if (_stop) break;
          if (entity is File &&
              path.extension(entity.path).toLowerCase() == '.bmp' &&
              !path.basename(entity.path).startsWith('.')) {
            files.add(entity);
          }
        }
      }
    } on FileSystemException catch (error) {
      app.log(
        'Could not list screenshots',
        name: 'Camera',
        level: 900,
        error: error,
      );
      _progress.value = const ScreenshotProgress(
        running: false,
        directoryError: true,
      );
      return;
    }

    var history = <String, List<JournalScreenshot>>{};
    if (files.isNotEmpty && !_stop) {
      try {
        final directory = _journal();
        if (directory == null) {
          throw const FileSystemException('No journal directory');
        }
        history = await compute(screenshotHistory, directory);
      } on FileSystemException catch (error) {
        app.log(
          'Could not read screenshot events',
          name: 'Camera',
          level: 900,
          error: error,
        );
        _progress.value = const ScreenshotProgress(
          running: false,
          journalError: true,
        );
        return;
      }
    }

    var converted = 0, skipped = 0, failed = 0;
    void report(bool running) {
      _progress.value = ScreenshotProgress(
        running: running,
        total: files.length,
        converted: converted,
        skipped: skipped,
        failed: failed,
      );
    }

    for (final file in files) {
      if (_stop || settings.mode != EdnaAppMode.server) break;
      report(true);
      final stat = await file.stat();
      final shot = matchScreenshot(
        history[path.basename(file.path).toLowerCase()],
        stat.modified,
      );
      if (shot == null) {
        skipped++;
        continue;
      }
      switch (await _enqueue(file, options, shot, expected: stat)) {
        case _Result.converted:
          converted++;
        case _Result.skipped:
          skipped++;
        case _Result.failed:
          failed++;
      }
    }
    report(false);
    if (converted > 0 || failed > 0) await _refresh();
  }

  Future<_Result> _enqueue(
    File file,
    _Options options,
    JournalScreenshot shot, {
    required FileStat expected,
  }) {
    final next = _tail.then((_) async {
      if (EdnaAppSettings().mode != EdnaAppMode.server) return _Result.skipped;
      try {
        return await compute(_convert, (file.path, options, shot, expected));
      } on Object catch (error, stack) {
        app.log(
          'Could not convert ${path.basename(file.path)}',
          name: 'Camera',
          level: 900,
          error: error,
          stackTrace: stack,
        );
        return _Result.failed;
      }
    });
    _tail = next.then<void>((_) {});
    return next;
  }
}

int _bitmapSize(List<int> bytes) =>
    bytes[2] | bytes[3] << 8 | bytes[4] << 16 | bytes[5] << 24;

/// Keep the original until the entire encoded file is on disk. A matching
/// name alone never proves that an existing photo came from this bitmap.
_Result _convert((String, _Options, JournalScreenshot, FileStat) job) {
  final (filename, options, shot, before) = job;
  final source = File(filename);
  final format = options.format;
  final extension = format == ScreenshotFormat.jpeg ? 'jpg' : format.name;
  final target = File(path.join(source.parent.path, '${shot.stem}.$extension'));
  if (FileSystemEntity.typeSync(filename, followLinks: false) !=
          FileSystemEntityType.file ||
      FileSystemEntity.typeSync(target.path, followLinks: false) !=
          FileSystemEntityType.notFound ||
      !_unchanged(source, before)) {
    return _Result.skipped;
  }
  final bytes = source.readAsBytesSync();
  if (bytes.length < 14 || _bitmapSize(bytes) > bytes.length) {
    throw const FormatException('Incomplete bitmap');
  }
  final image = img.decodeBmp(bytes);
  if (image == null) throw const FormatException('Invalid bitmap');
  if (!shot.matchesSize(image.width, image.height)) return _Result.skipped;
  final encoded = switch (format) {
    ScreenshotFormat.png => img.encodePng(image),
    ScreenshotFormat.jpeg => img.encodeJpg(image, quality: options.quality),
    ScreenshotFormat.webp => img.encodeWebP(
      image,
      lossless: options.lossless,
      quality: options.quality,
    ),
  };
  final staging = source.parent.createTempSync('.edna-');
  try {
    final temp = File(path.join(staging.path, 'photo'));
    writeScreenshot(temp, encoded, format, shot, image.width, image.height);
    temp.setLastModifiedSync(before.modified);
    if (!_unchanged(source, before)) {
      throw const FileSystemException('Bitmap changed during conversion');
    }
    _move(temp, target);
    if (_unchanged(source, before)) {
      if (options.archive) {
        _archive(source, shot);
      } else {
        source.deleteSync();
      }
    }
    return _Result.converted;
  } finally {
    staging.deleteSync(recursive: true);
  }
}

/// Original game filenames are frequently reused after the BMPs move.
void _archive(File source, JournalScreenshot shot) {
  final folder = Directory(path.join(source.parent.path, 'originals'));
  folder.createSync();
  if (FileSystemEntity.typeSync(folder.path, followLinks: false) !=
      FileSystemEntityType.directory) {
    throw const FileSystemException('Invalid originals directory');
  }
  final name = path.basename(source.path);
  var destination = File(path.join(folder.path, name));
  if (destination.existsSync()) {
    destination = File(path.join(folder.path, '${shot.stem}-$name'));
  }
  _move(source, destination);
}

/// Reserve the name exclusively, including against another writer which
/// appeared during encoding. Rename only over our own reservation.
void _move(File file, File target) {
  target.createSync(exclusive: true);
  try {
    file.renameSync(target.path);
  } on FileSystemException {
    target.deleteSync();
    rethrow;
  }
}

bool _unchanged(File source, FileStat before) {
  final now = source.statSync();
  return now.type == FileSystemEntityType.file &&
      now.size == before.size &&
      now.modified == before.modified &&
      now.changed == before.changed;
}
