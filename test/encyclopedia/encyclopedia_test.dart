import 'package:edna/encyclopedia/encyclopedia.dart';
import 'package:edna/encyclopedia/encyclopedia_detail_page.dart';
import 'package:edna/encyclopedia/encyclopedia_page.dart';
import 'package:edna/l10n/app_localizations.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/nav_structure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(() => TrLocale.language = 'en');

  test('links go to the article, or to what the wiki search finds', () {
    final url = wikiLink(' Anaconda Mk II ');
    expect(url.host, 'elite-dangerous.fandom.com');
    expect(url.path, '/index.php');
    expect(url.queryParameters, {
      'search': 'Anaconda Mk II',
      'title': 'Special:Search',
      'go': 'Go',
    });
    expect(wikiLink('  ').toString(), wikiHome);
  });

  test('the lists hold every kind, once by name, sorted', () {
    final entries = encyclopediaEntries();
    for (final kind in EncyclopediaKind.listed) {
      expect(entries.where((e) => e.kind == kind), isNotEmpty, reason: '$kind');
    }
    final keys = entries.map((e) => (e.kind, e.id ?? e.name)).toList();
    expect(keys.toSet(), hasLength(keys.length));
    final lasers = searchEncyclopedia(
      entries,
      'pulse laser',
      kinds: {EncyclopediaKind.module},
    ).toList();
    expect(lasers.map((e) => e.name), contains('Pulse Laser'));
    expect(
      searchEncyclopedia(entries, 'ANACONDA').map((e) => e.name),
      contains('Anaconda'),
    );
    expect(
      searchEncyclopedia(entries, 'Painite').single.kind,
      EncyclopediaKind.commodity,
    );
  });

  test('the encyclopedia has a section of its own', () {
    expect(navSectionOf('encyclopedia'), NavSection.encyclopedia);
  });

  Future<List<Uri>> pump(
    WidgetTester tester, {
    List<EncyclopediaNow> now = const [],
  }) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: EncyclopediaView(
            now: now,
            onOpen: (url) async {
              opened.add(url);
              return true;
            },
          ),
        ),
      ),
    );
    return opened;
  }

  testWidgets('what the player deals with links to the wiki', (tester) async {
    final opened = await pump(
      tester,
      now: [
        (
          title: 'This system',
          entry: EncyclopediaEntry.other('Shinrarta Dezhra'),
        ),
      ],
    );
    expect(find.byKey(const ValueKey('encyclopedia-now')), findsOneWidget);
    await tester.tap(find.text('Shinrarta Dezhra'));
    expect(opened.single.queryParameters['search'], 'Shinrarta Dezhra');
  });

  testWidgets('the search narrows the lists and searches the wiki', (
    tester,
  ) async {
    final opened = await pump(tester);
    await tester.enterText(
      find.byKey(const ValueKey('encyclopedia-search')),
      'Painite',
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('encyclopedia-commodity-Painite')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('encyclopedia-search')),
      'Thargoid Titan Maelstrom',
    );
    await tester.pump();
    expect(find.textContaining('Not in these lists'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('encyclopedia-wiki')));
    expect(opened.single.queryParameters['search'], 'Thargoid Titan Maelstrom');
  });

  testWidgets('a kind can be picked', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('encyclopedia-kind-material')));
    await tester.pump();
    expect(find.textContaining('Commodities ·'), findsNothing);
    expect(find.textContaining('Materials ·'), findsWidgets);
  });

  group('stats from coriolis-data', () {
    test('every ship of the game but the newest has stats', () {
      final missing = [
        for (final e in encyclopediaEntries())
          if (e.kind == EncyclopediaKind.ship && !e.hasDetails) e.name,
      ];
      expect(missing.length, lessThan(5), reason: '$missing');
      expect(shipSpecOf('python mk ii')?.manufacturer, 'Faulcon DeLacy');
    });

    test('blueprints name the modules the list has', () {
      final modules = {
        for (final e in encyclopediaEntries())
          if (e.kind == EncyclopediaKind.module) e.name,
      };
      final fsd = blueprintOf('FSD_LongRange')!;
      expect(fsd.modules, contains('Frame Shift Drive'));
      expect(modules, containsAll(fsd.modules));
      expect(fsd.grades.map((g) => g.grade), [1, 2, 3, 4, 5]);
      final optmass = fsd.grades.last.effects['optmass']!;
      expect(optmass.percent, isTrue);
      expect(optmass.good, isTrue);
      expect(fsd.grades.last.effects['mass']!.good, isFalse);
    });

    Future<List<Uri>> show(
      WidgetTester tester,
      EncyclopediaEntry entry, {
      Map<String, int> materials = const {},
    }) async {
      final opened = <Uri>[];
      await tester.binding.setSurfaceSize(const Size(800, 3000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: EncyclopediaDetailPage(
            entry: entry,
            materials: materials,
            onOpen: (url) async {
              opened.add(url);
              return true;
            },
          ),
        ),
      );
      return opened;
    }

    testWidgets('a ship: hull and slots, and the wiki for the latest', (
      tester,
    ) async {
      final opened = await show(
        tester,
        const EncyclopediaEntry(EncyclopediaKind.ship, 'Python Mk II'),
      );
      expect(find.byKey(const ValueKey('encyclopedia-ship-hull')), findsOne);
      expect(find.byKey(const ValueKey('encyclopedia-ship-slots')), findsOne);
      expect(find.text('Faulcon DeLacy'), findsOne);
      expect(find.textContaining('coriolis-data'), findsOne);
      await tester.tap(find.byKey(const ValueKey('encyclopedia-detail-wiki')));
      expect(opened.single.queryParameters['search'], 'Python Mk II');
    });

    testWidgets('a module: its sizes and the blueprints for it', (
      tester,
    ) async {
      await show(
        tester,
        const EncyclopediaEntry(EncyclopediaKind.module, 'Frame Shift Drive'),
      );
      expect(
        find.byKey(const ValueKey('encyclopedia-module-variants')),
        findsOne,
      );
      expect(find.text('Optimal mass (t)'), findsOne);
      expect(
        find.byKey(const ValueKey('encyclopedia-link-FSD_LongRange')),
        findsOne,
      );
    });

    testWidgets('a blueprint: what each grade costs, and what the ship has', (
      tester,
    ) async {
      final grade1 = blueprintOf('FSD_LongRange')!.grades.first;
      final (name, needed) = grade1.materials.entries
          .map((e) => (e.key, e.value))
          .first;
      await show(
        tester,
        const EncyclopediaEntry(
          EncyclopediaKind.engineering,
          'Increased Range',
          '',
          'FSD_LongRange',
        ),
        materials: {name.toLowerCase(): needed + 3},
      );
      expect(find.byKey(const ValueKey('encyclopedia-grade-5')), findsOne);
      expect(find.text('×$needed (you have ${needed + 3})'), findsWidgets);
    });
  });
}
