import 'dart:convert';
import 'dart:io';

import 'package:edna/galaxy_map/bookmarks.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/bookmarks_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

const surface = Bookmark(
  id: '1',
  name: 'Crashed ship',
  systemAddress: '1',
  body: 'Earth',
  latitude: 10,
  longitude: 20,
  planetRadius: 6371000,
);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('edna-bookmarks'));
  tearDown(() {
    dir.deleteSync(recursive: true);
    TrLocale.language = null;
  });

  test('great circle distances', () {
    // A quarter of the equator.
    expect(greatCircleMeters(0, 0, 0, 90, 1000), closeTo(1570.8, 0.1));
    expect(greatCircleMeters(10, 20, 10, 20, 6371000), 0);
    // One degree of latitude on Earth is about 111 km.
    expect(greatCircleMeters(0, 0, 1, 0, 6371000), closeTo(111195, 50));
  });

  test('near bookmarks: same body, within range, nearest first', () {
    const far = Bookmark(
      id: '2',
      name: 'Far',
      systemAddress: '1',
      body: 'Earth',
      latitude: 11,
      longitude: 20,
      planetRadius: 6371000,
    );
    const other = Bookmark(
      id: '3',
      name: 'Moon',
      systemAddress: '1',
      body: 'Moon',
      latitude: 10,
      longitude: 20,
      planetRadius: 1737000,
    );
    const system = Bookmark(id: '4', name: 'Sol', systemAddress: '1');
    final list = [far, other, system, surface];
    final near = nearBookmarks(
      list,
      body: 'Earth',
      latitude: 10.01,
      longitude: 20,
      planetRadius: 6371000,
    );
    expect(near.map((e) => e.$1.id), ['1']);
    expect(near.single.$2, closeTo(1112, 5));
    expect(
      nearBookmarks(
        list,
        body: null,
        latitude: 1,
        longitude: 1,
        planetRadius: 1,
      ),
      isEmpty,
    );
    expect(
      nearBookmarks(
        list,
        body: 'Earth',
        latitude: 10.01,
        longitude: 20,
        planetRadius: null,
      ).length,
      1,
    );
  });

  test('kinds and json', () {
    expect(surface.kind, BookmarkKind.surface);
    expect(
      const Bookmark(id: 'a', name: 'n', systemAddress: '2', station: 'x').kind,
      BookmarkKind.station,
    );
    expect(
      const Bookmark(id: 'a', name: 'n', systemAddress: '2').kind,
      BookmarkKind.system,
    );
    final back = Bookmark.tryFromJson(
      jsonDecode(jsonEncode(surface.toJson())),
    )!;
    expect(back.latitude, 10);
    expect(back.planetRadius, 6371000);
    expect(Bookmark.tryFromJson({'id': 1}), isNull);
  });

  test('bookmarks are kept in a file and survive a restart', () async {
    final file = File('${dir.path}/sub/bookmarks.json');
    final store = BookmarkStore(file);
    await store.add(surface);
    await store.add(
      const Bookmark(
        id: '2',
        name: 'Home',
        systemAddress: '1',
        station: 'Abraham Lincoln',
      ),
    );
    expect(await store.remove('nope'), isFalse);
    final again = BookmarkStore(file);
    await again.load();
    expect(again.bookmarks.map((b) => b.name), ['Crashed ship', 'Home']);
    expect(await again.remove('1'), isTrue);
    final third = BookmarkStore(file);
    await third.load();
    expect(third.bookmarks.single.name, 'Home');
    File('${dir.path}/broken.json').writeAsStringSync('{{{');
    final broken = BookmarkStore(File('${dir.path}/broken.json'));
    await broken.load();
    expect(broken.bookmarks, isEmpty);
  });

  test('bookmarks keep the full address and discard old records', () {
    const json = {
      'id': '1',
      'name': 'Dock',
      'system': 'Old name',
      'pos': [45, 8, 91],
    };
    expect(Bookmark.tryFromJson(json), isNull);
    expect(
      Bookmark.tryFromJson({...json, 'systemAddress': '19919648686512641'}),
      isNull,
    );
    final bookmark = Bookmark.tryFromJson({
      'id': '1',
      'name': 'Dock',
      'systemAddress': '19919648686512641',
    })!;
    expect(bookmark.systemAddress, '19919648686512641');
    expect(bookmark.toJson(), {
      'id': '1',
      'name': 'Dock',
      'systemAddress': '19919648686512641',
    });
  });

  test(
    'the server adds and removes on request; the section round trips',
    () async {
      final storage = SessionStorage()
        ..bookmarkStore = BookmarkStore(File('${dir.path}/b.json'));
      await storage.handleBookmark(
        const BookmarkRequestMessage(BookmarkOp.add, {
          'name': 'Colonia',
          'systemAddress': '3',
          'station': 'Jaques Station',
        }),
      );
      await storage.handleBookmark(
        const BookmarkRequestMessage(BookmarkOp.add, {
          'name': '',
          'systemAddress': '4',
        }),
      );
      expect(storage.bookmarks, hasLength(1));
      final id = storage.bookmarks.single.id;
      final decoded = BookmarkRequestMessage.tryDecode(
        const BookmarkRequestMessage(BookmarkOp.remove, {'id': 'x'}).encode(),
      )!;
      expect(decoded.op, BookmarkOp.remove);
      expect(
        BookmarkRequestMessage.tryDecode(
          '{"type":"bookmark","op":"zap","params":{}}',
        ),
        isNull,
      );

      final message = GameStateMessage(
        loading: false,
        running: true,
        status: Status.fromServer(
          online: true,
          flags: 0,
          flags2: 0,
          guiFocus: 0,
        ),
        journal: const {},
        sections: StateSections.instance.produceAll(),
      );
      storage.bookmarks = const [];
      StateSections.instance.applyAll(
        GameStateMessage.tryDecode(message.encode())!.sections,
      );
      // Nothing was in the section after the reset above: it has to be asked again.
      expect(storage.bookmarks, isEmpty);
      await storage.handleBookmark(
        BookmarkRequestMessage(BookmarkOp.remove, {'id': id}),
      );
      expect(storage.bookmarks, isEmpty);
      StateSections.instance.applyAll({
        'bookmarks': [surface.toJson()],
      });
      expect(storage.bookmarks.single.name, 'Crashed ship');
      StateSections.instance.applyAll(null);
      expect(storage.bookmarks, isEmpty);
    },
  );

  testWidgets('the page lists, adds, removes and hints', (tester) async {
    final calls = <(BookmarkOp, Map<String, Object?>)>[];
    String? shown;
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Widget page({
      List<Bookmark> list = const [],
      List<(Bookmark, double)> near = const [],
      String? here,
    }) => MaterialApp(
      home: Scaffold(
        body: BookmarksView(
          bookmarks: list,
          near: near,
          here: here,
          onShow: (b) => shown = b.systemAddress,
          run: (op, p) async => calls.add((op, p)),
        ),
      ),
    );
    await tester.pumpWidget(page());
    expect(find.byKey(const ValueKey('bookmarks-empty')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('bookmark-here')))
          .onPressed,
      isNull,
    );
    await tester.pumpWidget(
      page(list: [surface], near: [(surface, 1234)], here: 'Sol'),
    );
    expect(find.text('Near bookmark: Crashed ship'), findsOneWidget);
    expect(find.text('1,234 m away'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('bookmark-name')), 'Spot');
    await tester.tap(find.byKey(const ValueKey('bookmark-here')));
    await tester.pump();
    expect(calls.single.$1, BookmarkOp.add);
    expect(calls.single.$2, {'name': 'Spot', 'here': true});
    await tester.tap(find.byKey(const ValueKey('bookmark-1')));
    expect(shown, '1');
    await tester.tap(find.byKey(const ValueKey('remove-1')));
    expect(calls.last.$1, BookmarkOp.remove);
    expect(calls.last.$2, {'id': '1'});
    TrLocale.language = 'de';
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(page());
    expect(find.text('Noch keine Lesezeichen.'), findsOneWidget);
  });
}
