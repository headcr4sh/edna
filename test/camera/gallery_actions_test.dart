import 'dart:io';
import 'dart:typed_data';

import 'package:edna/app_settings.dart';
import 'package:edna/camera/gallery.dart';
import 'package:edna/camera/gallery_actions.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/secrets/secrets.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../secrets/memory_secret_store.dart';
import 'gallery_test.dart' show bmp;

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
    SharedPreferences.setMockInitialValues({
      'app.mode': 'server',
      'app.journalDirOverride': journal.path,
    });
    await settings.initialize();
    expect(picturesDirectory()!.path, photos.path);
  });
  tearDown(() => root.deleteSync(recursive: true));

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

  test(
    'a stale selection cannot remove a new file, archives or a symlink target',
    () async {
      final originals = Directory('${photos.path}/originals')..createSync();
      final archived = File('${originals.path}/Photo.bmp')
        ..writeAsBytesSync(bmp());
      final photo = File('${photos.path}/Photo.bmp')..writeAsBytesSync(bmp());
      final session = SessionStorage();
      await session.refreshGallery();
      final old = session.gallery.single;
      photo.setLastModifiedSync(DateTime.utc(2019, 2, 1));
      await expectLater(actions.delete(old), throwsStateError);
      expect(photo.existsSync(), isTrue);
      expect(
        await session.deletePhoto({
          'file': 'originals/Photo.bmp',
          'bytes': old.bytes,
          'version': old.modified!.microsecondsSinceEpoch,
        }),
        isFalse,
      );
      await session.refreshGallery();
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

  test(
    'a paired client sends a versioned delete request without caching the result',
    () async {
      SharedPreferences.setMockInitialValues({'app.mode': 'client'});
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
      expect(actions.canDelete, isTrue);
      await actions.delete(photo);
      await expectLater(actions.delete(photo), throwsStateError);
      expect(calls, 2);
    },
  );
}
