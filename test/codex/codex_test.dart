import 'package:edna/codex/codex.dart';
import 'package:edna/codex/codex_detail_page.dart';
import 'package:edna/codex/codex_page.dart';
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
    final entries = codexEntries();
    for (final kind in CodexKind.listed) {
      expect(entries.where((e) => e.kind == kind), isNotEmpty, reason: '$kind');
    }
    final keys = entries.map((e) => (e.kind, e.id ?? e.name)).toList();
    expect(keys.toSet(), hasLength(keys.length));
    final lasers = searchCodex(
      entries,
      'pulse laser',
      kinds: {CodexKind.module},
    ).toList();
    expect(lasers.map((e) => e.name), contains('Pulse Laser'));
    expect(
      searchCodex(entries, 'ANACONDA').map((e) => e.name),
      contains('Anaconda'),
    );
    expect(searchCodex(entries, 'Painite').single.kind, CodexKind.commodity);
  });

  test('the codex has a section of its own', () {
    expect(navSectionOf('codex'), NavSection.codex);
  });

  Future<List<Uri>> pump(
    WidgetTester tester, {
    List<CodexNow> now = const [],
  }) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CodexView(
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
        (title: 'This system', entry: CodexEntry.other('Shinrarta Dezhra')),
      ],
    );
    expect(find.byKey(const ValueKey('codex-now')), findsOneWidget);
    await tester.tap(find.text('Shinrarta Dezhra'));
    expect(opened.single.queryParameters['search'], 'Shinrarta Dezhra');
  });

  testWidgets('the search narrows the lists and searches the wiki', (
    tester,
  ) async {
    final opened = await pump(tester);
    await tester.enterText(
      find.byKey(const ValueKey('codex-search')),
      'Painite',
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('codex-commodity-Painite')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('codex-search')),
      'Thargoid Titan Maelstrom',
    );
    await tester.pump();
    expect(find.textContaining('Not in these lists'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('codex-wiki')));
    expect(opened.single.queryParameters['search'], 'Thargoid Titan Maelstrom');
  });

  testWidgets('a kind can be picked', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('codex-kind-material')));
    await tester.pump();
    expect(find.textContaining('Commodities ·'), findsNothing);
    expect(find.textContaining('Materials ·'), findsWidgets);
  });

  group('stats from coriolis-data', () {
    test('every ship of the game but the newest has stats', () {
      final missing = [
        for (final e in codexEntries())
          if (e.kind == CodexKind.ship && !e.hasDetails) e.name,
      ];
      expect(missing.length, lessThan(5), reason: '$missing');
      expect(shipSpecOf('python mk ii')?.manufacturer, 'Faulcon DeLacy');
    });

    test('blueprints name the modules the list has', () {
      final modules = {
        for (final e in codexEntries())
          if (e.kind == CodexKind.module) e.name,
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
      CodexEntry entry, {
      Map<String, int> materials = const {},
    }) async {
      final opened = <Uri>[];
      await tester.binding.setSurfaceSize(const Size(800, 3000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CodexDetailPage(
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
        const CodexEntry(CodexKind.ship, 'Python Mk II'),
      );
      expect(find.byKey(const ValueKey('codex-ship-hull')), findsOne);
      expect(find.byKey(const ValueKey('codex-ship-slots')), findsOne);
      expect(find.text('Faulcon DeLacy'), findsOne);
      expect(find.textContaining('coriolis-data'), findsOne);
      await tester.tap(find.byKey(const ValueKey('codex-detail-wiki')));
      expect(opened.single.queryParameters['search'], 'Python Mk II');
    });

    testWidgets('a module: its sizes and the blueprints for it', (
      tester,
    ) async {
      await show(
        tester,
        const CodexEntry(CodexKind.module, 'Frame Shift Drive'),
      );
      expect(find.byKey(const ValueKey('codex-module-variants')), findsOne);
      expect(find.text('Optimal mass (t)'), findsOne);
      expect(find.byKey(const ValueKey('codex-link-FSD_LongRange')), findsOne);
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
        const CodexEntry(
          CodexKind.engineering,
          'Increased Range',
          '',
          'FSD_LongRange',
        ),
        materials: {name.toLowerCase(): needed + 3},
      );
      expect(find.byKey(const ValueKey('codex-grade-5')), findsOne);
      expect(find.text('×$needed (you have ${needed + 3})'), findsWidgets);
    });
  });

  group('engineers, on foot and ranks', () {
    test('ship engineers offer blueprints, Odyssey engineers do not', () {
      final entries = codexEntries();
      CodexEntry find(CodexKind kind, String name) =>
          entries.firstWhere((e) => e.kind == kind && e.name == name);
      expect(find(CodexKind.engineer, 'Felicity Farseer').hasDetails, isTrue);
      expect(
        offeredBy('Felicity Farseer').map((o) => o.$1.id),
        contains('FSD_LongRange'),
      );
      // Spelled differently in coriolis-data, mapped by the generator.
      expect(offeredBy("Tod 'The Blaster' McQuinn"), isNotEmpty);
      expect(find(CodexKind.engineer, 'Domino Green').hasDetails, isFalse);
      expect(find(CodexKind.onFoot, 'Graphene').detail, 'Component');
      expect(
        find(CodexKind.rank, 'Mostly Harmless').detail,
        'Combat rank 1 of 13',
      );
      expect(
        entries.where((e) => e.kind == CodexKind.rank && e.name == 'None'),
        isEmpty,
      );
    });

    testWidgets('an engineer: the blueprints and the highest grade', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(800, 3000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CodexDetailPage(
            entry: const CodexEntry(CodexKind.engineer, 'Felicity Farseer'),
            materials: const {},
            onOpen: (_) async => true,
          ),
        ),
      );
      expect(find.byKey(const ValueKey('codex-engineer-blueprints')), findsOne);
      expect(find.byKey(const ValueKey('codex-link-FSD_LongRange')), findsOne);
    });
  });
}
