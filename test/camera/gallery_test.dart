import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:edna/camera/gallery.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/camera_suite_page.dart';
import 'package:edna/status/gallery_page.dart';
import 'package:edna/status/session_storage.dart';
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
  Future<Uint8List> thumbnail(final String name, final int width) async {
    asked.add(name);
    throw StateError('no server');
  }
}

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('edna-gallery'));
  tearDown(() {
    root.deleteSync(recursive: true);
    TrLocale.language = null;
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
    'Screenshot events are noted; the converted file wins over the bmp',
    () async {
      final notes = GalleryNotes();
      expect(
        notes.apply({
          'event': 'Screenshot',
          'Filename': r'\ED_Pictures\Screenshot_0001.bmp',
          'System': 'Sol',
          'Body': 'Earth',
        }),
        isTrue,
      );
      expect(notes.apply({'event': 'FSDJump'}), isFalse);
      File('${root.path}/Screenshot_0001.png').writeAsBytesSync([1]);
      Directory('${root.path}/ED_Pictures').createSync();
      File(
        '${root.path}/ED_Pictures/Screenshot_0001.bmp',
      ).writeAsBytesSync([1]);
      File(
        '${root.path}/ED_Pictures/Screenshot_0002.bmp',
      ).writeAsBytesSync([1]);
      File('${root.path}/notes.txt').writeAsStringSync('x');
      final list = await scanGallery(root, notes);
      expect(list.map((e) => e.file).toSet(), {
        'Screenshot_0001.png',
        'Screenshot_0002.bmp',
      });
      final one = list.firstWhere((e) => e.file == 'Screenshot_0001.png');
      expect(one.system, 'Sol');
      expect(one.body, 'Earth');
      expect(await scanGallery(Directory('${root.path}/none'), notes), isEmpty);
      expect((await scanGallery(root, notes, limit: 1)), hasLength(1));
    },
  );

  test('only plain photo names are read', () {
    File('${root.path}/a.png').writeAsBytesSync([1]);
    expect(galleryFile(root, 'a.png'), isNotNull);
    expect(galleryFile(root, '../a.png'), isNull);
    expect(galleryFile(root, 'sub/a.png'), isNull);
    expect(galleryFile(root, '.hidden.png'), isNull);
    expect(galleryFile(root, 'a.txt'), isNull);
    expect(galleryFile(root, 'missing.png'), isNull);
  });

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

  testWidgets('the grid shows photos and opens the viewer', (tester) async {
    final file = File('${root.path}/a.png')..writeAsBytesSync(bmp());
    final entries = [
      GalleryEntry(
        file: 'a.png',
        at: DateTime.utc(2026, 1, 1),
        system: 'Sol',
        body: 'Earth',
      ),
      GalleryEntry(file: 'b.png', at: DateTime.utc(2026, 1, 2)),
    ];
    final source = _Source(file: file);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalleryView(entries: entries, source: source),
        ),
      ),
    );
    expect(find.text('Sol · Earth'), findsOneWidget);
    expect(find.text('b.png'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('photo-a.png')));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewer), findsOneWidget);
    expect(find.textContaining('reduced size'), findsNothing);
  });

  testWidgets('clients ask the server; empty and German', (tester) async {
    final source = _Source();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalleryView(
            entries: [GalleryEntry(file: 'x.png', at: DateTime.utc(2026))],
            source: source,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(source.asked, ['x.png']);
    expect(find.byIcon(Icons.broken_image), findsOneWidget);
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

  testWidgets('the camera suite page builds', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: CameraSuitePage())),
    );
    expect(tester.takeException(), isNull);
  });
}
