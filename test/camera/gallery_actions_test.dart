import 'dart:io';
import 'dart:typed_data';

import 'package:edna/app_settings.dart';
import 'package:edna/camera/gallery.dart';
import 'package:edna/camera/gallery_actions.dart';
import 'package:edna/camera/screenshot_format.dart';
import 'package:edna/camera/screenshot_journal.dart';
import 'package:edna/camera/screenshot_metadata.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/secrets/secrets.dart';
import 'package:edna/status/gallery_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../secrets/memory_secret_store.dart';
import 'gallery_test.dart' show bmp;
import '../mock_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const actions = GalleryActions();
  late Directory root, photos;
  final settings = EdnaAppSettings();

  setUpAll(() {
    Secrets.instance = Secrets(store: MemorySecretStore());
    PlayerJournal();
  });

  setUp(() async {
    root = Directory.systemTemp.createTempSync('edna-gallery-actions-');
    final journal = Directory(
      '${root.path}/Saved Games/Frontier Developments/Elite Dangerous',
    )..createSync(recursive: true);
    photos = picturesDirectory(journal)!..createSync(recursive: true);
    mockPreferences({
      'app.mode': 'server',
      'app.journalDirOverride': journal.path,
    });
    await settings.initialize();
    expect(picturesDirectory()!.path, photos.path);
  });
  tearDown(() => root.deleteSync(recursive: true));

  test(
    'desktop file actions pass the unchanged WebP path to the runner',
    () async {
      final folder = Directory('${photos.path}/ED_Pictures')..createSync();
      final webp = File('${folder.path}/Véga #1.webp')
        ..writeAsBytesSync(img.encodeWebP(img.Image(width: 8, height: 4)));
      final bytes = webp.readAsBytesSync();
      final entry = (await scanGallery(photos)).single;
      const channel = MethodChannel('edna/window');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      expect(actions.canUseFiles, isTrue);
      await actions.drag(entry);
      await actions.reveal(entry);
      expect(calls.map((c) => c.method), ['dragFile', 'revealFile']);
      expect(calls.map((c) => c.arguments), everyElement(webp.absolute.path));
      expect(webp.readAsBytesSync(), bytes);

      webp.setLastModifiedSync(DateTime.utc(2019));
      await expectLater(actions.drag(entry), throwsStateError);
      await expectLater(actions.reveal(entry), throwsStateError);
      expect(calls, hasLength(2));
    },
  );

  test('the clipboard receives PNG pixels and no path or text', () async {
    final bitmap = File('${photos.path}/Photo.bmp')..writeAsBytesSync(bmp());
    final entry = (await scanGallery(photos)).single;
    expect(entry.at, bitmap.lastModifiedSync().toUtc());
    const channel = MethodChannel('edna/window');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Uint8List? copied;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'copyImage');
      copied = call.arguments as Uint8List;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await actions.copy(
      entry,
      bitmap,
      () => throw StateError('Unexpected thumbnail request'),
    );
    final image = img.decodePng(copied!)!;
    expect((image.width, image.height), (2, 2));
    expect(image.getPixel(1, 1).g, 128);
    final transferred = copied!;
    copied = null;
    await actions.copy(entry, null, () async => transferred);
    expect(copied, transferred);
  });

  test('a reused name in another folder requires a fresh selection', () async {
    final old = File('${photos.path}/Photo.bmp')..writeAsBytesSync(bmp());
    final session = SessionStorage();
    await session.galleryPart.refresh();
    final selected = session.gallery.single;
    final folder = Directory('${photos.path}/ED_Pictures')..createSync();
    final moved = old.renameSync('${folder.path}/Photo.bmp');
    await expectLater(actions.drag(selected), throwsStateError);
    await session.galleryPart.refresh();
    final refreshed = session.gallery.single;
    expect(refreshed.toJson(), selected.toJson());
    expect(refreshed.currentFile(photos)?.path, moved.path);
  });

  test(
    'a stale selection cannot remove a new file, archives or a symlink target',
    () async {
      final originals = Directory('${photos.path}/originals')..createSync();
      final archived = File('${originals.path}/Photo.bmp')
        ..writeAsBytesSync(bmp());
      final photo = File('${photos.path}/Photo.bmp')..writeAsBytesSync(bmp());
      final session = SessionStorage();
      await session.galleryPart.refresh();
      final old = session.gallery.single;
      photo.setLastModifiedSync(DateTime.utc(2019, 2, 1));
      await expectLater(actions.delete(old), throwsStateError);
      expect(photo.existsSync(), isTrue);
      expect(
        await session.galleryPart.delete({
          'file': 'originals/Photo.bmp',
          'bytes': old.bytes,
          'version': old.modified!.microsecondsSinceEpoch,
        }),
        isFalse,
      );
      await session.galleryPart.refresh();
      final current = session.gallery.single;
      await actions.delete(current);
      expect(photo.existsSync(), isFalse);
      expect(session.gallery, isEmpty);
      expect(archived.readAsBytesSync(), bmp());
      if (!Platform.isWindows) {
        Link(photo.path).createSync(archived.path);
        expect(galleryFile(photos, 'Photo.bmp'), isNull);
        await expectLater(actions.delete(current), throwsStateError);
        expect(archived.existsSync(), isTrue);
      }
    },
  );

  test('a description is kept in the photo and changes nothing else', () async {
    final image = img.Image(width: 9, height: 5);
    for (final pixel in image) {
      pixel.setRgb(pixel.x * 20, pixel.y * 40, 90);
    }
    final encoded = {
      'a.png': (ScreenshotFormat.png, img.encodePng(image)),
      'b.jpg': (ScreenshotFormat.jpeg, img.encodeJpg(image)),
      'c.webp': (ScreenshotFormat.webp, img.encodeWebP(image)),
      'd.webp': (
        ScreenshotFormat.webp,
        img.encodeWebP(image, lossless: false, quality: 80),
      ),
    };
    final shot = ScreenshotNames().read({
      'timestamp': '2026-12-14T15:24:19Z',
      'event': 'Screenshot',
      'Filename': r'\ED_Pictures\Screenshot_0001.bmp',
      'Width': 9,
      'Height': 5,
      'System': 'Sol',
      'Body': 'Earth',
    })!;
    final taken = DateTime.utc(2026, 12, 14, 15, 24, 19, 123, 456);
    final session = SessionStorage();
    GalleryEntry photo(String name) =>
        session.gallery.singleWhere((e) => e.file == name);
    for (final MapEntry(key: name, value: (format, bytes)) in encoded.entries) {
      for (final known in [true, false]) {
        final file = File('${photos.path}/$name');
        if (known) {
          writeScreenshot(file, bytes, format, shot, 9, 5);
        } else {
          file.writeAsBytesSync(bytes);
        }
        file.setLastModifiedSync(taken);
        final original = file.readAsBytesSync();
        final pixels = img.decodeImage(original)!.toUint8List();
        await session.galleryPart.refresh();
        final before = photo(name);
        expect(before.description, isNull);

        const first = 'Größe & <Weite>\n"Véga" 🚀';
        await actions.describe(before, first);
        final after = photo(name);
        expect(after.description, first, reason: '$name $known');
        expect(
          {...after.toJson()}
            ..removeWhere((k, _) => const {'description', 'bytes'}.contains(k)),
          {...before.toJson()}..remove('bytes'),
          reason: '$name $known',
        );
        expect(img.decodeImage(file.readAsBytesSync())!.toUint8List(), pixels);
        // The old selection is of a file which is gone.
        await expectLater(actions.describe(before, 'x'), throwsStateError);

        await actions.describe(after, 'Second');
        expect(photo(name).description, 'Second');
        await actions.describe(photo(name), ' ');
        final cleared = photo(name);
        expect(cleared.description, isNull);
        expect(cleared.system, known ? 'Sol' : null);
        expect(
          (await readScreenshotMetadata(file))?.at,
          known ? shot.at : null,
        );
        await actions.delete(cleared);
      }
    }
    expect(photos.listSync(), isEmpty);
  });

  testWidgets('the description of the open photo is edited in a popup', (
    tester,
  ) async {
    final session = SessionStorage();
    await tester.runAsync(() async {
      File(
        '${photos.path}/a.png',
      ).writeAsBytesSync(img.encodePng(img.Image(width: 8, height: 4)));
      await session.galleryPart.refresh();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: PhotoViewer(
          entry: session.gallery.single,
          source: DefaultPhotoSource(),
        ),
      ),
    );
    Future<void> save(String button, String before, String text) async {
      await tester.tap(find.byTooltip(button));
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        before,
      );
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.text('Save'));
      await tester.runAsync(() async {
        final until = DateTime.now().add(const Duration(seconds: 10));
        while ((session.gallery.single.description ?? '') != text &&
            DateTime.now().isBefore(until)) {
          await tester.pump();
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pump(const Duration(seconds: 1));
    }

    await save('Add description', '', 'First light');
    // Only in the popup, not below the photo.
    expect(find.text('First light'), findsNothing);
    // Written into the file the first one left, not the one opened.
    await save('Edit description', 'First light', 'Second light');
    await save('Edit description', 'Second light', '');
    expect(find.byTooltip('Add description'), findsOneWidget);
  });

  test('a photo stays as it is if its description cannot be written', () async {
    final bitmap = File('${photos.path}/a.bmp')..writeAsBytesSync(bmp());
    final broken = File('${photos.path}/b.png')
      ..writeAsBytesSync(List.filled(64, 7));
    final session = SessionStorage();
    await session.galleryPart.refresh();
    for (final entry in session.gallery) {
      await expectLater(actions.describe(entry, 'text'), throwsA(anything));
    }
    expect(bitmap.readAsBytesSync(), bmp());
    expect(broken.readAsBytesSync(), List.filled(64, 7));
    expect(photos.listSync(), hasLength(2));
  });

  test(
    'a paired client sends a versioned delete request without caching the result',
    () async {
      mockPreferences({'app.mode': 'client'});
      await settings.initialize();
      final modified = DateTime.utc(2024);
      final photo = GalleryEntry(
        file: 'a.png',
        at: modified,
        modified: modified,
        bytes: 19,
      );
      final remote = RemoteData.instance;
      final original = remote.remote;
      addTearDown(() => remote.remote = original);
      var calls = 0;
      remote.remote = (kind, params) async {
        expect(kind, DataKind.deleteScreenshot);
        expect(params, {
          'file': 'a.png',
          'version': modified.microsecondsSinceEpoch,
          'bytes': 19,
        });
        return ++calls == 1;
      };
      expect(actions.canChange, isTrue);
      expect(actions.canUseFiles, isFalse);
      await expectLater(actions.drag(photo), throwsStateError);
      await expectLater(actions.reveal(photo), throwsStateError);
      await actions.delete(photo);
      await expectLater(actions.delete(photo), throwsStateError);
      expect(calls, 2);
    },
  );
}
