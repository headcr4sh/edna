import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:edna/camera/gallery.dart';
import 'package:edna/camera/gallery_actions.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart'
    show galaxyMapFocus, galleryFocus, pageRequest, systemMapFocus;
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/gallery_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 2x2, 24 bit BMP.
Uint8List bmp() {
  final b = BytesBuilder();
  void le(final int v, final int n) {
    for (var i = 0; i < n; i++) {
      b.addByte((v >> (8 * i)) & 0xff);
    }
  }

  b.add([0x42, 0x4d]);
  le(70, 4);
  le(0, 4);
  le(54, 4);
  le(40, 4);
  le(2, 4);
  le(2, 4);
  le(1, 2);
  le(24, 2);
  le(0, 4);
  le(16, 4);
  le(2835, 4);
  le(2835, 4);
  le(0, 4);
  le(0, 4);
  for (var row = 0; row < 2; row++) {
    for (var px = 0; px < 2; px++) {
      b.add([0, 128, 255]);
    }
    b.add([0, 0]);
  }
  return b.toBytes();
}

class _Source implements PhotoSource {
  _Source({this.file});
  final File? file;
  final asked = <String>[];
  @override
  File? localFile(final String name) => file;
  @override
  Future<Uint8List> thumbnail(final GalleryEntry entry, final int width) async {
    asked.add(entry.file);
    throw StateError('no server');
  }
}

class _Actions implements GalleryActions {
  final copied = <String>[], deleted = <String>[];
  final dragged = <String>[], revealed = <String>[];
  bool failDelete = false;

  @override
  bool canUseFiles = true;

  @override
  Future<void> drag(GalleryEntry entry) async => dragged.add(entry.file);

  @override
  Future<void> reveal(GalleryEntry entry) async => revealed.add(entry.file);

  @override
  bool get canChange => true;

  @override
  Future<void> copy(
    GalleryEntry entry,
    File? localFile,
    Future<Uint8List> Function() thumbnail,
  ) async {
    copied.add(localFile!.path);
  }

  final described = <String>[];

  @override
  Future<void> describe(GalleryEntry entry, String text) async {
    described.add('${entry.file}: $text');
  }

  @override
  Future<void> delete(GalleryEntry entry) async {
    if (failDelete) throw StateError('Delete failed');
    deleted.add(entry.file);
  }
}

void main() {
  late Directory root;
  // Its timer belongs to no test.
  setUpAll(() => PlayerJournal());
  setUp(() => root = Directory.systemTemp.createTempSync('edna-gallery'));
  tearDown(() {
    root.deleteSync(recursive: true);
    TrLocale.language = null;
  });

  test(
    'external changes refresh both gallery directories without journal events',
    () async {
      final updates = StreamController<List<String>>();
      final changes = StreamIterator(updates.stream);
      final watcher = GalleryWatcher(root, () async {
        final entries = await scanGallery(root);
        updates.add([for (final entry in entries) entry.file]);
      });
      addTearDown(() async {
        watcher.dispose();
        await changes.cancel();
        await updates.close();
      });

      Future<void> check(List<String> expected) async {
        expect(
          await changes.moveNext().timeout(const Duration(seconds: 5)),
          isTrue,
        );
        expect(changes.current, expected);
      }

      final temp = File('${root.path}/incoming.tmp')..writeAsBytesSync(bmp());
      final photo = temp.renameSync('${root.path}/first.bmp');
      await check(['first.bmp']);
      final renamed = photo.renameSync('${root.path}/second.bmp');
      await check(['second.bmp']);
      renamed.deleteSync();
      await check([]);
      final legacy = Directory('${root.path}/ED_Pictures')..createSync();
      final copy = File('${legacy.path}/copy.BMP')..writeAsBytesSync(bmp());
      await check(['copy.BMP']);
      copy.deleteSync();
      await check([]);
    },
  );

  test('first capture creates the missing pictures directory', () async {
    final photos = Directory('${root.path}/Pictures');
    final seen = Completer<String>();
    final watcher = GalleryWatcher(photos, () async {
      final entries = await scanGallery(photos);
      if (!seen.isCompleted) seen.complete(entries.single.file);
    });
    addTearDown(watcher.dispose);
    photos.createSync();
    File('${photos.path}/first.bmp').writeAsBytesSync(bmp());
    expect(await seen.future.timeout(const Duration(seconds: 8)), 'first.bmp');
  });

  test('the pictures directory is next to Saved Games', () {
    final dir = picturesDirectory(
      Directory(
        '/prefix/users/steamuser/Saved Games/Frontier Developments/Elite Dangerous',
      ),
    );
    expect(
      dir!.path,
      '/prefix/users/steamuser/Pictures/Frontier Developments/Elite Dangerous',
    );
  });

  test(
    'untagged files do not borrow location from a matching game filename',
    () async {
      File('${root.path}/Screenshot_0001.png').writeAsBytesSync([1]);
      Directory('${root.path}/ED_Pictures').createSync();
      File(
        '${root.path}/ED_Pictures/Screenshot_0001.bmp',
      ).writeAsBytesSync([1]);
      File(
        '${root.path}/ED_Pictures/Screenshot_0002.bmp',
      ).writeAsBytesSync([1]);
      File('${root.path}/notes.txt').writeAsStringSync('x');
      final list = await scanGallery(root);
      expect(list.map((e) => e.file).toSet(), {
        'Screenshot_0001.png',
        'Screenshot_0002.bmp',
      });
      final one = list.firstWhere((e) => e.file == 'Screenshot_0001.png');
      expect(one.system, isNull);
      expect(one.body, isNull);
      expect(await scanGallery(Directory('${root.path}/none')), isEmpty);
      expect((await scanGallery(root, limit: 1)), hasLength(1));
    },
  );

  test('only plain photo names are read', () {
    File('${root.path}/a.png').writeAsBytesSync([1]);
    expect(galleryFile(root, 'a.png'), isNotNull);
    expect(galleryFile(root, '../a.png'), isNull);
    expect(galleryFile(root, r'..\a.png'), isNull);
    expect(galleryFile(root, 'sub/a.png'), isNull);
    expect(galleryFile(root, '.hidden.png'), isNull);
    expect(galleryFile(root, 'a.txt'), isNull);
    expect(galleryFile(root, 'missing.png'), isNull);
  });

  test(
    'high-res metadata and original BMP names survive a gallery round trip',
    () async {
      const highResBmp = 'HighResScreenShot_2026-12-14_15-24-21.BMP';
      File('${root.path}/$highResBmp').writeAsBytesSync(bmp());
      File('${root.path}/Screenshot_0052.bmp').writeAsBytesSync(bmp());
      final gallery = {
        for (final entry in await scanGallery(root)) entry.file: entry,
      };
      expect(gallery[highResBmp]!.highRes, isTrue);
      expect(gallery['Screenshot_0052.bmp']!.highRes, isFalse);
      final legacy = GalleryEntry.tryFromJson({
        'file': 'copied.webp',
        'at': '2026-12-14T15:24:19Z',
        'originalFile': highResBmp,
      })!;
      expect(legacy.highRes, isTrue);
      final tagged = {...legacy.toJson(), 'file': 'renamed.webp'}
        ..remove('originalFile');
      expect(GalleryEntry.tryFromJson(tagged)!.highRes, isTrue);
      expect(
        GalleryEntry.tryFromJson({
          ...legacy.toJson(),
          'highRes': false,
        })!.highRes,
        isFalse,
      );
    },
  );

  test('the filename dates a converted photo even if copied later', () async {
    final old = File('${root.path}/2026-02-14T215912-Sol_1.bmp')
      ..writeAsBytesSync(bmp());
    final current = File('${root.path}/Screenshot_0001.bmp')
      ..writeAsBytesSync(bmp());
    old.setLastModifiedSync(DateTime.utc(2026, 12, 14));
    current.setLastModifiedSync(DateTime.utc(2026, 4, 20));
    final entries = await scanGallery(root);
    expect(entries.first.at, DateTime.utc(2026, 4, 20));
    final converted = GalleryEntry.tryFromJson(entries.last.toJson())!;
    expect(converted.at, DateTime.utc(2026, 2, 14, 21, 59, 12));
    expect(converted.modified, DateTime.utc(2026, 12, 14));
    expect(converted.caption, converted.file);
    expect(converted.system, isNull);
    expect(converted.body, isNull);
    expect((converted.width, converted.height, converted.bytes), (2, 2, 70));
  });

  test(
    'a reused screenshot number gets a fresh thumbnail on clients',
    () async {
      var fetched = 0;
      final data = RemoteData(persist: false)
        ..remote = (kind, params) async => {
          'png': base64Encode([++fetched]),
        };
      final source = DefaultPhotoSource(data: data);
      GalleryEntry shot(int day) => GalleryEntry(
        file: 'Screenshot_0001.bmp',
        at: DateTime.utc(2026, 1, day),
        modified: DateTime.utc(2026, 1, day),
      );
      expect(await source.thumbnail(shot(1), 480), [1]);
      expect(await source.thumbnail(shot(1), 480), [1]);
      expect(await source.thumbnail(shot(2), 480), [2]);
    },
  );

  testWidgets('a thumbnail is made as PNG for clients', (tester) async {
    File('${root.path}/Screenshot_0001.bmp').writeAsBytesSync(bmp());
    final answer =
        await tester.runAsync(
              () => readThumbnail({
                'file': 'Screenshot_0001.bmp',
                'width': 64,
              }, directory: root),
            )
            as Map;
    final png = base64Decode(answer['png'] as String);
    expect(png.sublist(1, 4), [0x50, 0x4e, 0x47]);
    await expectLater(
      readThumbnail({'file': '../etc/passwd'}, directory: root),
      throwsStateError,
    );
  });

  test('gallery section round trip; the data kind is known', () {
    final entry = GalleryEntry(
      file: 'a.png',
      at: DateTime.utc(2026, 1, 1),
      system: 'Sol',
    );
    final storage = SessionStorage();
    final message = GameStateMessage(
      loading: false,
      running: true,
      status: Status.fromServer(online: true, flags: 0, flags2: 0, guiFocus: 0),
      journal: const {},
      sections: {
        'gallery': [entry.toJson()],
      },
    );
    StateSections.instance.applyAll(
      GameStateMessage.tryDecode(message.encode())!.sections,
    );
    expect(storage.gallery.single.system, 'Sol');
    StateSections.instance.applyAll(null);
    expect(storage.gallery, isEmpty);
    expect(
      DataRequestMessage.tryDecode(
        DataRequestMessage('1', DataKind.screenshot, {
          'file': 'a.png',
        }).encode(),
      )!.kind,
      DataKind.screenshot,
    );
  });

  testWidgets('photos are grouped using the same clock as the viewer', (
    tester,
  ) async {
    final old = timeDisplay;
    addTearDown(() => timeDisplay = old);
    timeDisplay = TimeDisplay.game;
    final file = File('${root.path}/a.png')..writeAsBytesSync(bmp());
    final entries = [
      GalleryEntry(
        file: 'a.png',
        at: DateTime.utc(2026, 1, 2, 1),
        originalFile: 'Screenshot_0042.bmp',
        commander: 'Avery',
        system: 'Sol',
        systemAddress: '18446744073709551615',
        body: 'Earth',
        width: 2560,
        height: 1440,
        bytes: 11059254,
      ),
      GalleryEntry(file: 'b.png', at: DateTime.utc(2026, 1, 2)),
      GalleryEntry(
        file: 'c.png',
        at: DateTime.utc(2026, 1, 1, 23, 59, 58),
        system: 'Vega',
      ),
    ];
    final source = _Source(file: file);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalleryView(entries: entries, source: source),
        ),
      ),
    );
    expect(find.text('Earth'), findsOneWidget);
    expect(find.text('b.png'), findsOneWidget);
    expect(find.text('Vega'), findsOneWidget);
    expect(find.text('Sol'), findsNothing);
    expect(find.textContaining(RegExp(r'\d\d:\d\d')), findsNothing);
    expect(find.text('3312-01-02'), findsOneWidget);
    expect(find.text('3312-01-01'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('3312-01-01')).dy,
      greaterThan(tester.getTopLeft(find.text('b.png')).dy),
    );
    await tester.tap(find.byKey(const ValueKey('photo-a.png')));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewer), findsOneWidget);
    expect(find.text('2560 × 1440 px · 11.06 MB'), findsOneWidget);
    expect(find.text('Date and time'), findsOneWidget);
    expect(find.text('3312-01-02 01:00:00'), findsOneWidget);
    expect(find.text('Original filename'), findsOneWidget);
    expect(find.text('Screenshot_0042.bmp'), findsOneWidget);
    expect(find.text('Commander'), findsOneWidget);
    expect(find.text('Avery'), findsOneWidget);
    expect(find.text('System'), findsOneWidget);
    expect(find.text('Sol'), findsOneWidget);
    expect(find.text('System address'), findsOneWidget);
    expect(find.text('18446744073709551615'), findsOneWidget);
    expect(find.text('Body'), findsOneWidget);
    expect(find.text('Earth'), findsOneWidget);
    expect(find.textContaining('reduced size'), findsNothing);
  });

  testWidgets('hover shows capture details or the actual file timestamp', (
    tester,
  ) async {
    final old = timeDisplay;
    addTearDown(() => timeDisplay = old);
    timeDisplay = TimeDisplay.game;
    const name = '2026-01-02T010000-Long_filename_without_metadata.png';
    const converted = '2026-01-02T010203-Phroea_Phio_RM-U_b20-1_A_1.png';
    await tester.binding.setSurfaceSize(const Size(1000, 620));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final entries = [
      GalleryEntry(
        file: converted,
        at: DateTime.utc(2026, 1, 2, 1, 2, 3),
        originalFile: 'Screenshot_0042.bmp',
        highRes: true,
        commander: 'Avery',
        system: 'Sol',
        systemAddress: '18446744073709551615',
        body: 'Earth',
      ),
      GalleryEntry(
        file: name,
        at: DateTime.utc(2026, 1, 2, 1),
        modified: DateTime.utc(2026, 3, 4, 5, 6, 7),
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalleryView(entries: entries, source: _Source()),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    Future<void> hover(String file) async {
      await mouse.moveTo(tester.getCenter(find.byKey(ValueKey('photo-$file'))));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
    }

    Finder showing(String text) =>
        find.textContaining(text, findRichText: true);
    expect(showing('Avery'), findsNothing);
    expect(find.text('HI-RES'), findsOneWidget);
    await hover(converted);
    expect(find.text('High-resolution screenshot'), findsOneWidget);
    expect(showing('3312-01-02 01:02:03'), findsOneWidget);
    expect(showing('Screenshot_0042.bmp'), findsOneWidget);
    expect(showing('Avery'), findsOneWidget);
    expect(showing('Sol'), findsOneWidget);
    expect(showing('18446744073709551615'), findsOneWidget);
    expect(showing('Earth'), findsNWidgets(2)); // Caption and tooltip.
    final scroll = find.ancestor(
      of: find.text('Avery'),
      matching: find.byWidgetPredicate(
        (w) =>
            w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
      ),
    );
    expect(tester.getSize(scroll).width, greaterThan(400));
    for (final content in [converted, 'Original filename', 'Avery']) {
      final text = tester.widget<Text>(find.text(content));
      expect(text.softWrap, isFalse);
      expect(text.maxLines, 1);
    }
    await mouse.moveTo(Offset.zero);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    await hover(name);
    expect(showing(name), findsNWidgets(2));
    expect(showing('3312-03-04 05:06:07'), findsOneWidget);
    expect(showing('3312-01-02 01:00:00'), findsNothing);
    expect(showing('Avery'), findsNothing);
    await mouse.moveTo(Offset.zero);
    await tester.binding.setSurfaceSize(const Size(320, 620));
    await tester.pumpAndSettle();
    await hover(converted);
    expect(tester.getSize(scroll).width, lessThan(320));
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: scroll, matching: find.byType(Scrollable)),
    );
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    await mouse.moveTo(tester.getCenter(scroll));
    await tester.pumpAndSettle();
    expect(scroll, findsOneWidget);
    final titleLeft = tester.getTopLeft(find.text(converted)).dx;
    await tester.drag(scroll, const Offset(-160, 0));
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, greaterThan(0));
    expect(tester.getTopLeft(find.text(converted)).dx, lessThan(titleLeft));
    expect(tester.takeException(), isNull);
    await mouse.removePointer();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
  });

  testWidgets('system, body and place of an open photo lead to their pages', (
    tester,
  ) async {
    addTearDown(() {
      pageRequest.value = null;
      systemMapFocus.value = null;
      galaxyMapFocus.value = null;
    });
    final entry = GalleryEntry(
      file: 'a.png',
      at: DateTime.utc(2026, 1, 2, 1),
      system: 'Sol',
      systemAddress: '18446744073709551615',
      body: 'Earth',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalleryView(entries: [entry], source: _Source()),
        ),
      ),
    );
    Future<void> follow(Finder target) async {
      await tester.tap(find.byKey(const ValueKey('photo-a.png')));
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(find.byType(PhotoViewer), findsNothing);
    }

    const address = '18446744073709551615';
    expect(find.byTooltip('Show on the galaxy map'), findsNothing);
    await follow(find.text('Sol'));
    expect(pageRequest.value, 'system_map');
    expect(systemMapFocus.value, (
      name: 'Sol',
      address: address,
      body: null,
      bodyId: null,
      marketId: null,
      position: null,
    ));
    await follow(find.text('Earth').last);
    expect(systemMapFocus.value, (
      name: 'Sol',
      address: address,
      body: 'Earth',
      bodyId: null,
      marketId: null,
      position: null,
    ));
    await follow(find.byTooltip('Show on the galaxy map'));
    expect(pageRequest.value, 'galaxy_map');
    expect(galaxyMapFocus.value, (name: 'Sol', address: address));
  });

  testWidgets('the gallery opens on the photos of a system', (tester) async {
    final session = SessionStorage()..clear();
    GalleryEntry shot(int day, String address) => GalleryEntry(
      file: '$day.png',
      at: DateTime.utc(2026, 1, day),
      system: 'System $address',
      systemAddress: address,
    );
    addTearDown(() => session.galleryPart.gallery = const []);
    await tester.pumpWidget(const MaterialApp(home: GalleryPage()));
    // The page has looked for photos, of which there are none here.
    await tester.pump();
    session.galleryPart.gallery = [shot(9, '1'), shot(6, '2'), shot(3, '2')];
    galleryFocus.value = '2';
    await tester.pump();
    Finder photo(int day) => find.byKey(ValueKey('photo-$day.png'));
    expect(galleryFocus.value, isNull);
    expect(photo(6), findsOneWidget);
    expect(photo(3), findsOneWidget);
    expect(photo(9), findsNothing);
    expect(find.text('System: System 2'), findsOneWidget);
    await tester.tap(find.text('Show all'));
    await tester.pump();
    expect(photo(9), findsOneWidget);
    expect(find.text('Show all'), findsNothing);

    // The only one is opened, also from a gallery already shown.
    galleryFocus.value = '1';
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.widget<PhotoViewer>(find.byType(PhotoViewer)).entry.file,
      '9.png',
    );
    session.galleryPart.gallery = [shot(6, '2')];
    session.notifyListeners();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewer), findsNothing);
    expect(photo(6), findsOneWidget);
  });

  testWidgets('a filename alone supplies no system or body details', (
    tester,
  ) async {
    const name = '2026-01-02T010000-Sol_1.png';
    await tester.pumpWidget(
      MaterialApp(
        home: PhotoViewer(
          entry: GalleryEntry(file: name, at: DateTime.utc(2026, 1, 2, 1)),
          source: _Source(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(name), findsOneWidget);
    expect(find.text('Date and time'), findsOneWidget);
    expect(find.text('Original filename'), findsNothing);
    expect(find.text('Commander'), findsNothing);
    expect(find.text('System'), findsNothing);
    expect(find.text('System address'), findsNothing);
    expect(find.text('Body'), findsNothing);
    expect(find.text('Sol 1'), findsNothing);
    expect(find.byTooltip('Show on the galaxy map'), findsNothing);
  });

  testWidgets('drag files and open their folder from either view', (
    tester,
  ) async {
    final file = File('${root.path}/a.webp')..writeAsBytesSync(bmp());
    final actions = _Actions();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalleryView(
            entries: [GalleryEntry(file: 'a.webp', at: DateTime.utc(2026))],
            source: _Source(file: file),
            actions: actions,
          ),
        ),
      ),
    );
    final tile = find.byKey(const ValueKey('photo-a.webp'));
    Future<void> drag(Finder target) async {
      final mouse = await tester.startGesture(
        tester.getCenter(target),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 600));
      await mouse.moveBy(const Offset(35, 18));
      await mouse.moveBy(const Offset(32, 24));
      await mouse.up();
      await mouse.removePointer();
      await tester.pumpAndSettle();
    }

    Future<void> reveal(Finder target) async {
      await tester.tap(
        target,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open containing folder'));
      await tester.pumpAndSettle();
    }

    await drag(tile);
    expect(actions.dragged, ['a.webp']);
    expect(find.byType(PhotoViewer), findsNothing);
    await reveal(tile);
    expect(actions.revealed, ['a.webp']);
    await tester.tap(tile, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    final photo = find.byType(InteractiveViewer);
    await drag(photo);
    expect(actions.dragged, ['a.webp', 'a.webp']);
    await reveal(photo);
    expect(actions.revealed, ['a.webp', 'a.webp']);
    expect(actions.copied, isEmpty);
    expect(actions.deleted, isEmpty);

    final controller = tester
        .widget<InteractiveViewer>(photo)
        .transformationController!;
    controller.value = Matrix4.diagonal3Values(2, 2, 1)
      ..setTranslationRaw(-200, -100, 0);
    await tester.pumpAndSettle();
    final before = controller.value.clone();
    await drag(photo);
    expect(actions.dragged, hasLength(2));
    expect(controller.value, isNot(before));
  });

  testWidgets(
    'the same photo menu copies, confirms and deletes in both views',
    (tester) async {
      final file = File('${root.path}/a.png')..writeAsBytesSync(bmp());
      final actions = _Actions();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GalleryView(
              entries: [GalleryEntry(file: 'a.png', at: DateTime.utc(2026))],
              source: _Source(file: file),
              actions: actions,
            ),
          ),
        ),
      );
      final tile = find.byKey(const ValueKey('photo-a.png'));
      await tester.tap(
        tile,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(actions.copied, [file.path]);
      expect(find.byType(PhotoViewer), findsNothing);

      Future<void> deleteFrom(Finder photo, {bool cancel = false}) async {
        await tester.longPress(photo);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(find.textContaining('a.png', findRichText: true), findsWidgets);
        expect(actions.deleted, isEmpty);
        await tester.tap(find.text(cancel ? 'Cancel' : 'Delete'));
        await tester.pumpAndSettle();
      }

      await deleteFrom(tile, cancel: true);
      expect(actions.deleted, isEmpty);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      actions.failDelete = true;
      await deleteFrom(find.byType(InteractiveViewer));
      expect(find.byType(PhotoViewer), findsOneWidget);
      expect(actions.deleted, isEmpty);
      actions.failDelete = false;
      await deleteFrom(find.byType(InteractiveViewer));
      expect(actions.deleted, ['a.png']);
      expect(find.byType(PhotoViewer), findsNothing);
    },
  );

  testWidgets('clients ask the server; empty and German', (tester) async {
    final source = _Source();
    final actions = _Actions()..canUseFiles = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalleryView(
            entries: [GalleryEntry(file: 'x.png', at: DateTime.utc(2026))],
            source: source,
            actions: actions,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(source.asked, ['x.png']);
    expect(find.byIcon(Icons.broken_image), findsOneWidget);
    final tile = find.byKey(const ValueKey('photo-x.png'));
    await tester.drag(tile, const Offset(50, 0), kind: PointerDeviceKind.mouse);
    expect(actions.dragged, isEmpty);
    await tester.tap(
      tile,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Open containing folder'), findsNothing);
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    TrLocale.language = 'de';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalleryView(entries: const [], source: source),
        ),
      ),
    );
    expect(find.textContaining('Keine Fotos gefunden'), findsOneWidget);
  });
}
