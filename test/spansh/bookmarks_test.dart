import 'dart:convert';
import 'dart:io';

import 'package:edna/galaxy_map/bookmarks.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/bookmarks_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

const surface = Bookmark(
  id: '1',
  system: 'Sol',
  comment: 'Crashed ship',
  category: 2,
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

  test('different destinations can share a name', () async {
    final store = BookmarkStore(null);
    for (final id in ['1', '2']) {
      await store.add(Bookmark(id: id, systemAddress: id, customName: 'TEST'));
    }
    expect(store.bookmarks.map((b) => b.customName), ['TEST', 'TEST']);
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
      comment: 'Far',
      systemAddress: '1',
      body: 'Earth',
      latitude: 11,
      longitude: 20,
      planetRadius: 6371000,
    );
    const other = Bookmark(
      id: '3',
      comment: 'Moon',
      systemAddress: '1',
      body: 'Moon',
      latitude: 10,
      longitude: 20,
      planetRadius: 1737000,
    );
    const system = Bookmark(id: '4', system: 'Sol', systemAddress: '1');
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
      const Bookmark(id: 'a', systemAddress: '2', station: 'x').kind,
      BookmarkKind.station,
    );
    expect(
      const Bookmark(id: 'a', systemAddress: '2').kind,
      BookmarkKind.system,
    );
    final back = Bookmark.tryFromJson(
      jsonDecode(jsonEncode(surface.toJson())),
    )!;
    expect(back.latitude, 10);
    expect(back.planetRadius, 6371000);
    expect(
      (back.system, back.comment, back.category),
      ('Sol', 'Crashed ship', 2),
    );
    expect(
      Bookmark.tryFromJson({...surface.toJson(), 'category': 9})!.category,
      0,
    );
    expect(Bookmark.tryFromJson({'id': 1}), isNull);
  });

  test('bookmarks are kept in a file and survive a restart', () async {
    final file = File('${dir.path}/sub/bookmarks.json');
    final store = BookmarkStore(file);
    await store.add(surface);
    await store.add(
      const Bookmark(
        id: '2',
        system: 'Sol',
        systemAddress: '1',
        station: 'Abraham Lincoln',
      ),
    );
    await store.renameCategories(['Work', '', ' Fun ']);
    expect(await store.remove('nope'), isFalse);
    final again = BookmarkStore(file);
    await again.load();
    expect(again.bookmarks.map((b) => b.station ?? b.comment), [
      'Crashed ship',
      'Abraham Lincoln',
    ]);
    expect(again.categories, [
      'Work',
      null,
      'Fun',
      null,
      null,
      null,
      null,
      null,
    ]);
    expect(await again.remove('1'), isTrue);
    final third = BookmarkStore(file);
    await third.load();
    expect(third.bookmarks.single.station, 'Abraham Lincoln');
    File('${dir.path}/broken.json').writeAsStringSync('{{{');
    final broken = BookmarkStore(File('${dir.path}/broken.json'));
    await broken.load();
    expect(broken.bookmarks, isEmpty);
  });

  test('changes asked for at once all count, also after one failed', () async {
    final file = File('${dir.path}/bookmarks.json');
    final store = BookmarkStore(file);
    await store.add(surface);
    // Nothing can be written aside.
    final blocked = Directory('${file.path}.tmp')..createSync();
    await expectLater(store.remove('1'), throwsA(isA<FileSystemException>()));
    blocked.deleteSync();
    await Future.wait([
      for (final id in ['2', '3'])
        store.add(Bookmark(id: id, systemAddress: id)),
      store.update('1', (old) => old.copyWith(comment: 'Moved')),
      store.remove('2'),
    ]);
    expect(await store.update('nope', (old) => old), isFalse);
    final again = BookmarkStore(file);
    await again.load();
    expect(again.bookmarks.map((b) => (b.id, b.comment)), [
      ('1', 'Moved'),
      ('3', null),
    ]);
  });

  test('only the store knows the file, and only the session part the store', () {
    List<String> naming(final String text) => [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            f.readAsStringSync().contains(text))
          f.uri.pathSegments.last,
    ];
    expect(naming("'bookmarks.json'"), ['bookmarks.dart']);
    expect(naming('BookmarkStore('), ['bookmarks.dart']);
    // main.dart tells it where the names of the systems are.
    expect(
      naming('BookmarkStore.instance'),
      unorderedEquals(['main.dart', 'bookmarks_part.dart']),
    );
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
      'systemName': 'Dock',
      'systemAddress': '19919648686512641',
    })!;
    expect(bookmark.systemAddress, '19919648686512641');
    expect(bookmark.toJson(), {
      'id': '1',
      'systemAddress': '19919648686512641',
      'systemName': 'Dock',
    });
  });

  test('bookmarks of before comments find their system and keep a name '
      'of their own as the comment', () async {
    final file = File('${dir.path}/old.json')
      ..writeAsStringSync(
        jsonEncode([
          {'id': 'system:5', 'name': 'Maia', 'systemAddress': '5'},
          {'id': '1', 'name': 'Shinrarta Dezhra', 'systemAddress': '6'},
          {'id': '2', 'name': 'Good spot', 'systemAddress': '6'},
          {'id': '3', 'name': 'Somewhere', 'systemAddress': '7'},
        ]),
      );
    final store = BookmarkStore(file)
      ..systemName = (a) async => a == '6' ? 'Shinrarta Dezhra' : null;
    await store.load();
    expect(store.bookmarks.map((b) => (b.system, b.comment)), [
      ('Maia', null),
      ('Shinrarta Dezhra', null),
      ('Shinrarta Dezhra', 'Good spot'),
      (null, 'Somewhere'),
    ]);
    // Kept in the new form.
    expect(jsonDecode(file.readAsStringSync()), isA<Map<String, Object?>>());
  });

  test(
    'the server adds and removes on request; the section round trips',
    () async {
      final storage = SessionStorage()
        ..bookmarksPart.store = BookmarkStore(File('${dir.path}/b.json'));
      await storage.bookmarksPart.handle(
        const BookmarkRequestMessage(BookmarkOp.add, {
          'systemName': 'Colonia',
          'systemAddress': '3',
          'station': 'Jaques Station',
          'customName': ' My base ',
          'comment': ' Home ',
          'category': 4,
        }),
      );
      await storage.bookmarksPart.handle(
        const BookmarkRequestMessage(BookmarkOp.add, {
          'systemName': 'Nowhere',
          'systemAddress': 'x',
        }),
      );
      expect(storage.bookmarks, hasLength(1));
      final id = storage.bookmarks.single.id;
      expect(
        Bookmark.tryFromJson(storage.bookmarks.single.toJson())!.customName,
        'My base',
      );
      expect(
        (storage.bookmarks.single.comment, storage.bookmarks.single.category),
        ('Home', 4),
      );
      await storage.bookmarksPart.handle(
        BookmarkRequestMessage(BookmarkOp.update, {
          'id': id,
          'customName': '   ',
        }),
      );
      expect(storage.bookmarks.single.customName, 'My base');
      await storage.bookmarksPart.handle(
        BookmarkRequestMessage(BookmarkOp.update, {
          'id': id,
          'customName': 'Main base',
          'comment': '',
          'category': 7,
        }),
      );
      expect(storage.bookmarks.single.customName, 'Main base');
      expect(storage.bookmarks.single.system, 'Colonia');
      expect(
        (storage.bookmarks.single.comment, storage.bookmarks.single.category),
        (null, 7),
      );
      await storage.bookmarksPart.handle(
        const BookmarkRequestMessage(BookmarkOp.categories, {
          'names': ['Stations', ''],
        }),
      );
      expect(storage.bookmarkCategories.take(2), ['Stations', null]);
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
      storage.bookmarksPart.bookmarks = const [];
      StateSections.instance.applyAll(
        GameStateMessage.tryDecode(message.encode())!.sections,
      );
      expect(storage.bookmarks.single.id, id);
      await storage.bookmarksPart.handle(
        BookmarkRequestMessage(BookmarkOp.remove, {'id': id}),
      );
      expect(storage.bookmarks, isEmpty);
      StateSections.instance.applyAll({
        'bookmarks': {
          'bookmarks': [surface.toJson()],
          'categories': ['Wrecks'],
        },
      });
      expect(storage.bookmarks.single.comment, 'Crashed ship');
      expect(storage.bookmarkCategories.first, 'Wrecks');
      StateSections.instance.applyAll(null);
      expect(storage.bookmarks, isEmpty);
    },
  );

  test('the server bookmarks what pages show, one per thing', () async {
    final storage = SessionStorage()
      ..bookmarksPart.store = BookmarkStore(File('${dir.path}/kinds.json'));
    Future<void> add(final Map<String, Object?> p) =>
        storage.bookmarksPart.handle(BookmarkRequestMessage(BookmarkOp.add, p));
    const system = {'systemAddress': '10', 'systemName': 'Sol'};
    await add({...system, 'kind': 'body', 'body': 'Earth', 'bodyId': 3});
    await add({...system, 'kind': 'ring', 'body': 'Saturn A Ring'});
    await add({
      ...system,
      'kind': 'organic',
      'body': 'Earth',
      'bodyId': 3,
      'detail': 'Stratum Tectonicas',
    });
    await add({
      ...system,
      'kind': 'codex',
      'detail': 'Fumarole',
      'lat': 1.5,
      'lon': 2.5,
    });
    await add({
      ...system,
      'kind': 'constructionSite',
      'station': 'Orbital Construction Site: Hope',
      'marketId': 99,
    });
    // The same site again, renamed: replaces it.
    await add({
      ...system,
      'kind': 'constructionSite',
      'station': 'Hope Port',
      'marketId': 99,
      'comment': 'mine',
    });
    await add({
      ...system,
      'kind': 'carrier',
      'station': 'X1X-11X',
      'marketId': 77,
    });
    // Without what the kind needs: nothing.
    await add({...system, 'kind': 'station'});
    await add({...system, 'kind': 'organic', 'body': 'Earth'});
    expect(storage.bookmarks.map((b) => b.kind), [
      BookmarkKind.body,
      BookmarkKind.ring,
      BookmarkKind.organic,
      BookmarkKind.codex,
      BookmarkKind.constructionSite,
    ]);
    final site = storage.bookmarks[4];
    expect(
      (site.station, site.comment, site.id),
      ('Hope Port', 'mine', 'market:99'),
    );
    expect(storage.bookmarks[3].hasPosition, isTrue);
    final back = Bookmark.listFromJson(
      jsonDecode(jsonEncode([for (final b in storage.bookmarks) b.toJson()])),
    );
    expect(back.map((b) => (b.kind, b.marketId, b.bodyId, b.detail)), [
      for (final b in storage.bookmarks)
        (b.kind, b.marketId, b.bodyId, b.detail),
    ]);

    expect(
      Bookmark.tryFromJson({
        'id': 'market:77',
        'type': 'carrier',
        'systemAddress': '10',
        'station': 'X1X-11X',
        'marketId': 77,
      }),
      isNull,
    );
  });

  test('station types', () {
    expect(stationBookmarkKind('FleetCarrier', 'X'), isNull);
    expect(stationBookmarkKind('SquadronCarrier', 'X'), isNull);
    expect(
      stationBookmarkKind('OnFootSettlement', 'X'),
      BookmarkKind.settlement,
    );
    expect(
      stationBookmarkKind('SpaceConstructionDepot', 'X'),
      BookmarkKind.constructionSite,
    );
    expect(
      stationBookmarkKind(null, 'Planetary Construction Site: Y'),
      BookmarkKind.constructionSite,
    );
    expect(
      stationBookmarkKind('Coriolis', 'Jameson Memorial'),
      BookmarkKind.station,
    );
  });

  testWidgets('renamed site toggles by market ID as a finished station', (
    tester,
  ) async {
    final session = SessionStorage()..bookmarksPart.store = BookmarkStore(null);
    const target = (
      kind: BookmarkKind.station,
      label: 'New Port',
      params: <String, Object?>{
        'systemAddress': '10',
        'station': 'New Port',
        'marketId': 99,
      },
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: BookmarkButton(targets: [target])),
      ),
    );
    await session.bookmarksPart.handle(
      BookmarkRequestMessage(BookmarkOp.add, {
        'kind': 'constructionSite',
        'systemAddress': '10',
        'station': 'Old Site',
        'marketId': 99,
        'customName': 'Home',
      }),
    );
    await tester.pump();
    expect(find.byIcon(Icons.bookmark_remove_outlined), findsOneWidget);
    await tester.tap(find.byIcon(Icons.bookmark_remove_outlined));
    await tester.pumpAndSettle();
    expect(session.bookmarks, isEmpty);
    expect(find.byIcon(Icons.bookmark_add_outlined), findsOneWidget);
  });

  testWidgets('the chosen destination determines the action', (tester) async {
    final calls = <(BookmarkOp, Map<String, Object?>)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BookmarksView(
            bookmarks: const [
              Bookmark(id: 'old', systemAddress: '1', customName: 'Home'),
            ],
            here: const [
              (
                kind: BookmarkKind.system,
                label: 'Sol',
                params: {'systemAddress': '1'},
              ),
              (
                kind: BookmarkKind.body,
                label: 'Earth',
                params: {'systemAddress': '1', 'body': 'Earth'},
              ),
            ],
            run: (op, p) async => calls.add((op, p)),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('bookmark-here')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bookmark-name')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bookmark-target-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bookmark-name')), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove Bookmark'));
    await tester.pumpAndSettle();
    expect(calls.single.$1, BookmarkOp.remove);
    expect(calls.single.$2, {'id': 'old'});
  });

  testWidgets('the page lists, searches, filters, adds, edits, removes and '
      'renames categories', (tester) async {
    final calls = <(BookmarkOp, Map<String, Object?>)>[];
    String? shown;
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const home = Bookmark(
      id: '2',
      system: 'Shinrarta Dezhra',
      station: 'Jameson Memorial',
      systemAddress: '2',
    );
    Widget page({
      List<Bookmark> list = const [],
      List<(Bookmark, double)> near = const [],
      List<BookmarkTarget> here = const [],
    }) => MaterialApp(
      home: Scaffold(
        body: BookmarksView(
          bookmarks: list,
          categories: const [null, null, 'Wrecks'],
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
          .widget<IconButton>(
            find.descendant(
              of: find.byKey(const ValueKey('bookmark-here')),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );
    await tester.pumpWidget(
      page(
        list: [surface, home],
        near: [(surface, 1234)],
        here: const [
          (kind: BookmarkKind.system, label: 'Sol', params: {'here': true}),
          (
            kind: BookmarkKind.station,
            label: 'Abraham Lincoln',
            params: {'here': true},
          ),
        ],
      ),
    );
    expect(find.text('Near bookmark: Crashed ship'), findsOneWidget);
    expect(find.text('1,234 m away'), findsOneWidget);
    expect(find.text('Shinrarta Dezhra · Jameson Memorial'), findsOneWidget);

    // Search: by comment, station or category name.
    await tester.enterText(
      find.byKey(const ValueKey('bookmark-search')),
      'jameson',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('bookmark-1')), findsNothing);
    expect(find.byKey(const ValueKey('bookmark-2')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('bookmark-search')),
      'wrecks',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('bookmark-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('bookmark-2')), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('bookmark-search')), '');
    await tester.pump();

    // Filter: hide category #1.
    await tester.tap(find.byKey(const ValueKey('bookmark-filters')));
    await tester.pump();
    expect(find.text('Wrecks'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bookmark-filter-0')));
    await tester.pump();
    expect(find.byKey(const ValueKey('bookmark-2')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('bookmark-filter-0')));
    await tester.pump();

    // Rename categories: an empty name is the default again.
    await tester.tap(find.byKey(const ValueKey('bookmark-categories')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('category-name-0')),
      'Home',
    );
    await tester.enterText(find.byKey(const ValueKey('category-name-2')), '');
    await tester.tap(find.byKey(const ValueKey('categories-save')));
    await tester.pumpAndSettle();
    expect(calls.last.$1, BookmarkOp.categories);
    expect((calls.last.$2['names']! as List).take(3), ['Home', '', '']);

    // Bookmark where I am: cancelled, then saved.
    await tester.tap(find.byKey(const ValueKey('bookmark-here')));
    await tester.pumpAndSettle();
    expect(find.text('Sol'), findsWidgets);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));
    await tester.tap(find.byKey(const ValueKey('bookmark-here')));
    await tester.pumpAndSettle();
    final nameField = find.byKey(const ValueKey('bookmark-name'));
    String name() => tester.widget<TextField>(nameField).controller!.text;
    expect(name(), 'Abraham Lincoln');
    // The most particular is chosen first; the system instead.
    await tester.tap(find.byKey(const ValueKey('bookmark-target-0')));
    await tester.pump();
    expect(name(), 'Sol');
    await tester.enterText(nameField, '   ');
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('bookmark-save')))
          .onPressed,
      isNull,
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(calls, hasLength(1));
    await tester.enterText(nameField, ' Base ');
    await tester.enterText(
      find.byKey(const ValueKey('bookmark-comment')),
      ' Spot ',
    );
    await tester.tap(find.byKey(const ValueKey('bookmark-category-3')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('bookmark-save')));
    await tester.pumpAndSettle();
    expect(calls.last.$1, BookmarkOp.add);
    expect(calls.last.$2, {
      'here': true,
      'kind': 'system',
      'customName': 'Base',
      'comment': 'Spot',
      'category': 3,
    });

    // Edit the comment and the category.
    await tester.tap(find.byKey(const ValueKey('edit-1')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('bookmark-comment')))
          .controller!
          .text,
      'Crashed ship',
    );
    expect(name(), isNotEmpty);
    await tester.enterText(nameField, 'Base');
    await tester.enterText(find.byKey(const ValueKey('bookmark-comment')), '');
    await tester.tap(find.byKey(const ValueKey('bookmark-category-0')));
    await tester.tap(find.byKey(const ValueKey('bookmark-save')));
    await tester.pumpAndSettle();
    expect(calls.last.$1, BookmarkOp.update);
    expect(calls.last.$2, {
      'id': '1',
      'customName': 'Base',
      'comment': '',
      'category': 0,
    });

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
