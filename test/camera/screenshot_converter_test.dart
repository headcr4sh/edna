import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:edna/app_settings.dart';
import 'package:edna/camera/gallery.dart';
import 'package:edna/camera/screenshot_converter.dart';
import 'package:edna/camera/screenshot_format.dart';
import 'package:edna/camera/screenshot_journal.dart';
import 'package:edna/camera/screenshot_metadata.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/secrets/secrets.dart';
import 'package:edna/status/session/game_watch.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../secrets/memory_secret_store.dart';
import 'gallery_test.dart' show bmp;
import '../mock_preferences.dart';

PlayerJournalEventRecord _photo(String file) =>
    PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-12-09T20:12:20Z',
      'event': 'Screenshot',
      'Filename': '\\ED_Pictures\\$file',
      'System': 'Sol',
      'Body': 'Earth',
    });

class _Journal extends PlayerJournalEventRecordSource {
  final events = StreamController<PlayerJournalEventRecord>();

  @override
  Stream<PlayerJournalEventRecord> stream() => events.stream;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final settings = EdnaAppSettings();
  late Directory root;
  late ScreenshotConverter converter;
  final taken = DateTime.utc(2026, 12, 9, 20, 12, 20);
  const stem = '2026-12-09T201220-Earth';
  late int refreshed;

  File file(String name) => File('${root.path}/$name');
  File bitmap(String name, {DateTime? at}) => file(name)
    ..writeAsBytesSync(bmp())
    ..setLastModifiedSync(at ?? taken);

  void record(
    String name, {
    String? body = 'Earth',
    String? system = 'Sol',
    DateTime? at,
    int width = 2,
    String log = 'Journal.2026-12-09T200001.01.log',
  }) {
    final json = {
      ..._photo(name).rawJson,
      'timestamp': (at ?? taken).toIso8601String(),
      'Body': body,
      'System': system,
      'Width': width,
      'Height': 2,
    };
    file(log).writeAsStringSync('${jsonEncode(json)}\n', mode: FileMode.append);
  }

  setUpAll(() {
    Secrets.instance = Secrets(store: MemorySecretStore());
    PlayerJournal();
  });
  setUp(() async {
    root = Directory.systemTemp.createTempSync('edna-camera-');
    mockPreferences({'app.mode': 'server'});
    await settings.initialize();
    refreshed = 0;
    converter = ScreenshotConverter(
      journal: () => root,
      directory: () => root,
      refresh: () async {
        refreshed++;
      },
    );
  });
  tearDown(() => root.deleteSync(recursive: true));

  for (final (format, suffix) in [
    (ScreenshotFormat.png, 'png'),
    (ScreenshotFormat.jpeg, 'jpg'),
    (ScreenshotFormat.webp, 'webp'),
  ]) {
    test(
      'manual $suffix preserves pixels, date and high-res journal metadata',
      () async {
        final when = taken.add(const Duration(seconds: 2));
        const originalName = 'HighResScreenShot_2026-12-09_20-12-22.BMP';
        final original = bitmap(originalName, at: when);
        file('Journal.2026-12-09T200001.01.log').writeAsStringSync(
          '{"event":"Commander","Name":"Étoile & Co"}\n'
          '{"event":"Location","StarSystem":"Sol","SystemAddress":9007199254740993}\n',
        );
        record(originalName);
        settings.screenshotFormat = format;
        expect(settings.convertScreenshots, isFalse);
        await converter.convertExisting();
        expect(converter.progress.value!.converted, 1);
        expect(refreshed, 1);
        expect(original.existsSync(), isFalse);
        expect(file('originals/$originalName').readAsBytesSync(), bmp());
        final target = file('$stem.$suffix');
        expect(target.lastModifiedSync().toUtc(), when);
        final bytes = target.readAsBytesSync();
        final decoded = switch (format) {
          ScreenshotFormat.png => img.decodePng(bytes),
          ScreenshotFormat.jpeg => img.decodeJpg(bytes),
          ScreenshotFormat.webp => img.decodeWebP(bytes),
        };
        expect(decoded, isNotNull);
        expect((decoded!.width, decoded.height), (2, 2));
        final pixel = decoded.getPixel(0, 0);
        final tolerance = format == ScreenshotFormat.jpeg ? 3 : 0;
        expect(pixel.r, closeTo(255, tolerance));
        expect(pixel.g, closeTo(128, tolerance));
        expect(pixel.b, closeTo(0, tolerance));
        final photo = (await scanGallery(root)).single;
        expect(photo.file, '$stem.$suffix');
        expect(photo.at, taken);
        expect((photo.width, photo.height, photo.bytes), (2, 2, bytes.length));
        expect(
          GalleryEntry.tryFromJson(photo.toJson())!.toJson(),
          photo.toJson(),
        );
        expect(photo.caption, 'Earth');
        expect((await readScreenshotMetadata(target))?.highRes, isTrue);
        expect(photo.highRes, isTrue);
        expect(photo.originalFile, originalName);
        expect(photo.commander, 'Étoile & Co');
        expect(photo.systemAddress, '9007199254740993');
        expect(photo.system, 'Sol');
        expect(photo.body, 'Earth');
        expect(galleryFile(root, photo.file)!.path, target.path);
        final preview = await readThumbnail({
          'file': photo.file,
          'width': 64,
        }, directory: root);
        expect(preview, contains('png'));
        // Even a conflicting filename and modification date cannot change XMP.
        target
            .renameSync(file('2024-01-01T120000-Orion.$suffix').path)
            .setLastModifiedSync(DateTime.utc(2025));
        final copy = (await scanGallery(root)).single;
        expect(copy.at, taken);
        expect(copy.highRes, isTrue);
        expect(copy.originalFile, originalName);
        expect(copy.commander, 'Étoile & Co');
        expect(copy.systemAddress, '9007199254740993');
        expect(copy.caption, 'Earth');
        expect(
          latin1.decode(await photoPng(file(copy.file))),
          isNot(contains('edna:Commander')),
        );
      },
    );
  }

  test(
    'only successfully converted originals are archived, even beyond the gallery limit',
    () async {
      final folder = Directory('${root.path}/ED_Pictures')..createSync();
      final good = bitmap('ED_Pictures/ok.bmp');
      final broken = file('incomplete.bmp')
        ..writeAsBytesSync(bmp().sublist(0, 60))
        ..setLastModifiedSync(taken);
      final existing = bitmap('existing.bmp');
      final previous = file('$stem-3.png')..writeAsBytesSync([5, 4, 3]);
      for (final name in ['ok.bmp', 'incomplete.bmp', 'existing.bmp']) {
        record(name);
      }
      for (var i = 0; i < 201; i++) {
        file('thumb$i.png').createSync();
      }
      final seen = <int>[];
      converter.progress.addListener(
        () => seen.add(converter.progress.value!.done),
      );
      await Future.wait([
        converter.convertExisting(),
        converter.convertExisting(),
      ]);
      expect(seen, containsAllInOrder([0, 1, 2, 3]));
      final result = converter.progress.value!;
      expect(result.running, isFalse);
      expect(result.converted, 1);
      expect(result.skipped, 1);
      expect(result.failed, 1);
      expect(result.total, 3);
      expect(good.existsSync(), isFalse);
      expect(File('${folder.path}/originals/ok.bmp').readAsBytesSync(), bmp());
      expect(
        img.decodePng(file('ED_Pictures/$stem.png').readAsBytesSync()),
        isNotNull,
      );
      expect(broken.existsSync(), isTrue);
      expect(file('$stem-2.png').existsSync(), isFalse);
      expect(previous.readAsBytesSync(), [5, 4, 3]);
      expect(existing.readAsBytesSync(), bmp());
      expect(
        root.listSync(recursive: true).where((e) => e.path.contains('.edna-')),
        isEmpty,
      );
      expect(refreshed, 1);
    },
  );

  test(
    'only new journal photos are converted and delayed writes are tolerated',
    () async {
      settings.convertScreenshots = true;
      final old = file('old.bmp')..writeAsBytesSync(bmp());
      await converter.onJournalEvent(_photo('old.bmp')..replayed = true);
      await converter.onJournalEvent(_photo('old.bmp')..endsReplay = true);
      expect(refreshed, 0);
      final fresh = file('new.bmp')..writeAsBytesSync(bmp().sublist(0, 40));
      final pending = converter.onJournalEvent(_photo('new.bmp'));
      await Future<void>.delayed(const Duration(milliseconds: 450));
      expect(fresh.existsSync(), isTrue);
      expect(file('$stem.png').existsSync(), isFalse);
      fresh.writeAsBytesSync(bmp());
      await pending;
      expect(old.existsSync(), isTrue);
      expect(file('old.png').existsSync(), isFalse);
      expect(fresh.existsSync(), isFalse);
      // The replayed shot reserves the first name for a later batch.
      expect(file('$stem.png').existsSync(), isFalse);
      expect(file('$stem-2.png').existsSync(), isTrue);
      expect(converter.progress.value, isNull);
      expect(refreshed, 1);
    },
  );

  test(
    'live conversion deletes the BMP only after creating a new output',
    () async {
      settings.convertScreenshots = true;
      settings.archiveOriginalScreenshots = false;
      settings.screenshotFormat = ScreenshotFormat.webp;
      final original = bitmap('Screenshot_0000.bmp');
      await converter.onJournalEvent(_photo('Screenshot_0000.bmp'));
      final output = file('$stem.webp').readAsBytesSync();
      expect(img.decodeWebP(output), isNotNull);
      expect(original.existsSync(), isFalse);
      expect(Directory('${root.path}/originals').existsSync(), isFalse);

      // The game can reuse the filename while the output already exists.
      bitmap('Screenshot_0000.bmp');
      await converter.onJournalEvent(_photo('Screenshot_0000.bmp'));
      expect(original.readAsBytesSync(), bmp());
      expect(file('$stem.webp').readAsBytesSync(), output);
    },
  );

  test(
    'journal paths only supply a basename inside the pictures folder',
    () async {
      settings.convertScreenshots = true;
      final other = Directory(file('other').path)..createSync();
      final outside = file('other/photo.bmp')..writeAsBytesSync(bmp());
      final local = file('photo.bmp')..writeAsBytesSync(bmp());
      final event = PlayerJournalEventRecord.fromJson({
        'timestamp': '2026-12-09T20:12:20Z',
        'event': 'Screenshot',
        'Filename': outside.path,
      });
      await converter.onJournalEvent(event);
      expect(outside.readAsBytesSync(), bmp());
      expect(other.listSync(), hasLength(1));
      expect(local.existsSync(), isFalse);
      expect(file('2026-12-09T201220-photo.png').existsSync(), isTrue);
    },
  );

  test('Stop leaves untouched originals ready for another batch', () async {
    for (final name in ['a.bmp', 'b.bmp', 'c.bmp']) {
      bitmap(name);
      record(name);
    }
    void stopAfterFirst() {
      if (converter.progress.value?.total == 3) converter.stop();
    }

    converter.progress.addListener(stopAfterFirst);
    await converter.convertExisting();
    converter.progress.removeListener(stopAfterFirst);
    expect(converter.progress.value!.converted, 1);
    expect(converter.progress.value!.running, isFalse);
    await converter.convertExisting();
    expect(converter.progress.value!.converted, 2);
    expect(root.listSync().where((e) => e.path.endsWith('.png')), hasLength(3));
  });

  test(
    'the batch only processes matching game photos, using the closest log entry',
    () async {
      settings.archiveOriginalScreenshots = false;
      bitmap('Photo.bmp');
      bitmap('missing.bmp');
      bitmap('wrong-size.bmp');
      bitmap('outdated.bmp');
      final incomplete = file('incomplete.bmp')
        ..writeAsBytesSync(bmp().sublist(0, 60))
        ..setLastModifiedSync(taken);
      record(
        'Photo.bmp',
        body: 'Earlier',
        at: taken.subtract(const Duration(seconds: 20)),
        log: 'Journal.210103125647.01.log',
      );
      file(
        'Journal.2026-12-09T200001.01.log',
      ).writeAsStringSync('{"event":"Screenshot",}\n');
      record('photo.BMP', body: null, system: 'Phroea Phio RM-U b20-1');
      record('wrong-size.bmp', width: 99);
      record('outdated.bmp', at: DateTime.utc(2021));
      record('incomplete.bmp');
      await converter.convertExisting();
      final result = converter.progress.value!;
      expect((result.converted, result.skipped, result.failed), (1, 3, 1));
      expect(
        file('2026-12-09T201220-Phroea_Phio_RM-U_b20-1.png').existsSync(),
        isTrue,
      );
      expect(file('Photo.bmp').existsSync(), isFalse);
      expect(incomplete.readAsBytesSync(), bmp().sublist(0, 60));
      for (final name in ['missing.bmp', 'wrong-size.bmp', 'outdated.bmp']) {
        expect(file(name).readAsBytesSync(), bmp());
      }
      expect(Directory('${root.path}/originals').existsSync(), isFalse);
      await converter.convertExisting();
      expect(converter.progress.value!.skipped, 3);
    },
  );

  test('unavailable journals leave every BMP untouched', () async {
    final unknown = bitmap('Screenshot_0001.bmp');
    await converter.convertExisting();
    expect(converter.progress.value!.journalError, isTrue);
    expect(unknown.existsSync(), isTrue);
  });

  test(
    'XMP with missing or malformed data never borrows a previous location',
    () async {
      final png = file('photo.png');
      final image = img.encodePng(img.Image(width: 4, height: 3));
      final shot = ScreenshotNames().read(_photo('photo.bmp').rawJson)!;
      writeScreenshot(png, image, ScreenshotFormat.png, shot, 4, 3);
      final first = await scanGallery(root);
      expect(first.single.caption, 'Earth');
      expect(first.single.commander, isNull);
      expect(first.single.systemAddress, isNull);

      final damaged = png.readAsBytesSync();
      damaged[latin1.decode(damaged).indexOf('<x:xmpmeta')] = 0xff;
      // Same filename, size and mtime at a different source.
      final other = Directory('${root.path}/other')..createSync();
      File('${other.path}/photo.png')
        ..writeAsBytesSync(damaged)
        ..setLastModifiedSync(png.lastModifiedSync());
      final latest = (await scanGallery(other, previous: first)).single;
      expect(latest.caption, 'photo.png');
      expect(latest.originalFile, isNull);
      expect(latest.at, latest.modified);
      expect(latest.system, isNull);
      expect(latest.body, isNull);
    },
  );

  test(
    'both WebP encodings preserve transparency when embedding XMP',
    () async {
      final shot = ScreenshotNames().read(_photo('alpha.bmp').rawJson)!;
      final image = img.Image(width: 10, height: 7, numChannels: 4);
      for (final lossless in [true, false]) {
        final output = file('alpha-$lossless.webp');
        writeScreenshot(
          output,
          img.encodeWebP(image, lossless: lossless),
          ScreenshotFormat.webp,
          shot,
          10,
          7,
        );
        final bytes = output.readAsBytesSync();
        expect(bytes[20] & 0x14, 0x14);
        expect(img.decodeWebP(bytes)!.getPixel(0, 0).a, 0);
        expect((await readScreenshotMetadata(output))?.system, 'Sol');
      }
    },
  );

  test(
    'live capture and archive handle duplicate filenames without overwriting',
    () async {
      settings.convertScreenshots = true;
      final folder = Directory('${root.path}/originals')..createSync();
      final previous = File('${folder.path}/Photo.bmp')
        ..writeAsBytesSync([3, 5, 8]);
      for (final name in ['Photo.bmp', 'Second.bmp']) {
        bitmap(name);
        await converter.onJournalEvent(_photo(name));
      }
      expect(previous.readAsBytesSync(), [3, 5, 8]);
      expect(file('originals/$stem-Photo.bmp').readAsBytesSync(), bmp());
      expect(file('originals/Second.bmp').readAsBytesSync(), bmp());
      expect(file('$stem.png').existsSync(), isTrue);
      expect(file('$stem-2.png').existsSync(), isTrue);
    },
  );

  test('portable journal names prefer the body and preserve the UTC time', () {
    final names = ScreenshotNames();
    final shot = names.read({
      ..._photo('photo.bmp').rawJson,
      'Body': r'Vega /\:*?|"<>',
    })!;
    expect(shot.stem, '2026-12-09T201220-Vega__________');
    expect(screenshotTime('${shot.stem}.webp'), taken);
    expect(screenshotTime('2026-02-31T000000-impossible.png'), isNull);
    expect(screenshotTime('Screenshot_0001.bmp'), isNull);
  });

  test('lossy WebP and JPEG use the selected codec qualities', () async {
    settings.archiveOriginalScreenshots = false;
    settings.screenshotWebpLossless = false;
    settings.screenshotWebpQuality = 63;
    settings.screenshotJpegQuality = 42;
    final original = bitmap('lossy.bmp');
    final decoded = img.decodeBmp(original.readAsBytesSync())!;
    record('lossy.bmp');
    final shot = ScreenshotNames().read(_photo('lossy.bmp').rawJson)!;
    final expected = file('expected');
    settings.screenshotFormat = ScreenshotFormat.webp;
    await converter.convertExisting();
    writeScreenshot(
      expected,
      img.encodeWebP(decoded, lossless: false, quality: 63),
      ScreenshotFormat.webp,
      shot,
      2,
      2,
    );
    expect(file('$stem.webp').readAsBytesSync(), expected.readAsBytesSync());
    final metadata = await readScreenshotMetadata(file('$stem.webp'));
    expect(metadata?.body, 'Earth');
    expect(metadata?.highRes, isFalse);
    expect(original.existsSync(), isFalse);
    bitmap('lossy.bmp');
    settings.screenshotFormat = ScreenshotFormat.jpeg;
    await converter.convertExisting();
    writeScreenshot(
      expected,
      img.encodeJpg(decoded, quality: 42),
      ScreenshotFormat.jpeg,
      shot,
      2,
      2,
    );
    expect(file('$stem.jpg').readAsBytesSync(), expected.readAsBytesSync());
    expect(
      (await scanGallery(root)).map((e) => e.file),
      unorderedEquals(['$stem.jpg', '$stem.webp']),
    );
    expect(original.existsSync(), isFalse);
  });

  test('client mode cannot write screenshots', () async {
    mockPreferences({'app.mode': 'client', 'camera.convertScreenshots': true});
    await settings.initialize();
    file('photo.bmp').writeAsBytesSync(bmp());
    await converter.onJournalEvent(_photo('photo.bmp'));
    await converter.convertExisting();
    expect(converter.progress.value, isNull);
    expect(refreshed, 0);
    expect(file('photo.png').existsSync(), isFalse);
  });

  test('missing directory is distinct from an empty directory', () async {
    await converter.convertExisting();
    expect(converter.progress.value!.total, 0);
    expect(converter.progress.value!.directoryError, isFalse);
    final missing = ScreenshotConverter(
      directory: () => Directory('${root.path}/missing'),
      refresh: () async {},
    );
    await missing.convertExisting();
    expect(missing.progress.value!.directoryError, isTrue);
    expect(missing.progress.value!.running, isFalse);
  });

  test(
    'replay supplies capture context but cannot label an untagged file',
    () async {
      final journal = Directory(
        '${root.path}/Saved Games/Frontier Developments/Elite Dangerous',
      )..createSync(recursive: true);
      final pictures = picturesDirectory(journal)!..createSync(recursive: true);
      final old = File('${pictures.path}/old.bmp')..writeAsBytesSync(bmp());
      final fresh = File('${pictures.path}/new.bmp');
      mockPreferences({
        'app.mode': 'server',
        'app.journalDirOverride': journal.path,
        'camera.convertScreenshots': true,
      });
      await settings.initialize();
      expect(picturesDirectory()!.path, pictures.path);
      final session = SessionStorage();
      final source = _Journal();
      final check = GameWatch.processCheck;
      GameWatch.processCheck = () async => true;
      final converting = Completer<void>();
      final observed = Completer<void>();
      void inspect() {
        final shot = session.feed
            .where((e) => e.kind == 'screenshot')
            .lastOrNull;
        if (!converting.isCompleted && shot?.isConvertingScreenshot == true) {
          converting.complete();
        }
        if (!observed.isCompleted &&
            shot?.isConvertingScreenshot == false &&
            session.gallery.any((p) => p.file == '$stem-2.png')) {
          observed.complete();
        }
      }

      addTearDown(() async {
        session.removeListener(inspect);
        session.clear();
        GameWatch.processCheck = check;
        await source.events.close();
      });
      session.listenTo(source);
      session.addListener(inspect);
      for (final fields in [
        {'event': 'Commander', 'Name': 'Test Pilot', 'FID': 'F12345'},
        {
          'event': 'Location',
          'StarSystem': 'Sol',
          'SystemAddress': 10477373803,
        },
      ]) {
        source.events.add(
          PlayerJournalEventRecord.fromJson({
            'timestamp': '2026-12-09T20:12:10Z',
            ...fields,
          })..replayed = true,
        );
      }
      source.events.add(
        _photo('old.bmp')
          ..replayed = true
          ..endsReplay = true,
      );
      await Future<void>.delayed(Duration.zero);
      source.events.add(_photo('new.bmp'));
      await converting.future.timeout(const Duration(seconds: 5));
      final screenshot = session.feed
          .where((e) => e.kind == 'screenshot')
          .single;
      expect(screenshot.isConvertingScreenshot, isTrue);
      fresh.writeAsBytesSync(bmp());
      await observed.future.timeout(const Duration(seconds: 5));
      final finished = session.feed.where((e) => e.kind == 'screenshot').single;
      expect(finished.id, screenshot.id);
      expect(finished.isConvertingScreenshot, isFalse);
      expect(
        session.gallery.map((p) => p.file),
        unorderedEquals(['old.bmp', '$stem-2.png']),
      );
      final tagged = session.gallery.singleWhere(
        (p) => p.file == '$stem-2.png',
      );
      expect(tagged.system, 'Sol');
      expect(tagged.originalFile, 'new.bmp');
      expect(tagged.commander, 'Test Pilot');
      expect(tagged.systemAddress, '10477373803');
      expect(
        latin1.decode(
          File('${pictures.path}/${tagged.file}').readAsBytesSync(),
        ),
        isNot(contains('F12345')),
      );
      final untagged = session.gallery.singleWhere((p) => p.file == 'old.bmp');
      expect(untagged.commander, isNull);
      expect(untagged.system, isNull);
      expect(untagged.body, isNull);
      expect(old.existsSync(), isTrue);
      expect(fresh.existsSync(), isFalse);
    },
  );
}
