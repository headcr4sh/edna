import 'package:edna/codex/canonn_catalogue.dart';
import 'package:edna/codex/codex.dart';
import 'package:edna/codex/codex_detail_page.dart';
import 'package:edna/codex/codex_log.dart';
import 'package:edna/codex/edengineer_catalogue.dart';
import 'package:edna/codex/codex_page.dart';
import 'package:edna/l10n/app_localizations.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/nav_structure.dart';
import 'package:edna/powerplay/powers.dart';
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
    for (final kind in CodexKind.values) {
      if (kind == CodexKind.other) continue;
      expect(entries.where((e) => e.kind == kind), isNotEmpty, reason: '$kind');
    }
    final keys = entries.map((e) => (e.kind, e.id ?? e.name)).toList();
    expect(keys.toSet(), hasLength(keys.length));
    final lasers = searchCodex(
      entries,
      'pulse laser',
    ).where((e) => e.kind == CodexKind.module).toList();
    expect(lasers.map((e) => e.name), contains('Pulse Laser'));
    expect(
      searchCodex(entries, 'ANACONDA').map((e) => e.name),
      contains('Anaconda'),
    );
    expect(searchCodex(entries, 'Painite').single.kind, CodexKind.commodity);
  });

  test('every power has an entry, which opens the wiki', () {
    final entries = codexEntries().where((e) => e.kind == CodexKind.power);
    expect(
      entries.map((e) => e.name),
      unorderedEquals([...powers, ...formerPowers]),
    );
    expect(powers, hasLength(12));
    expect(entries.where((e) => e.hasDetails), isEmpty);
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
      expect(find.textContaining('Stats from coriolis-data'), findsOne);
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
        materials: {ownedKey(name): needed + 3},
      );
      expect(find.byKey(const ValueKey('codex-grade-5')), findsOne);
      expect(find.text('×$needed (you have ${needed + 3})'), findsWidgets);
    });
  });

  group('engineers, on foot and ranks', () {
    test(
      'ship engineers offer blueprints, Odyssey engineers modifications',
      () {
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
        expect(offeredBy('Domino Green'), isEmpty);
        expect(onFootOfferedBy('Domino Green'), isNotEmpty);
        expect(find(CodexKind.engineer, 'Domino Green').hasDetails, isTrue);
        expect(find(CodexKind.onFoot, 'Graphene').detail, 'Component');
        expect(
          find(CodexKind.rank, 'Mostly Harmless').detail,
          'Combat rank 1 of 13',
        );
        expect(
          entries.where((e) => e.kind == CodexKind.rank && e.name == 'None'),
          isEmpty,
        );
      },
    );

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

  group('EDEngineer, Canonn and the terms of the galaxy', () {
    Future<void> show(
      WidgetTester tester,
      CodexEntry entry, {
      Map<String, int> materials = const {},
      CodexLog log = const CodexLog(),
    }) async {
      await tester.binding.setSurfaceSize(const Size(800, 3000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CodexDetailPage(
            entry: entry,
            materials: materials,
            log: log,
            onOpen: (_) async => true,
          ),
        ),
      );
    }

    test('what EDEngineer names, the lists of FDevIDs have', () {
      final entries = codexEntries();
      final names = {for (final e in entries) e.name.toLowerCase()};
      final engineers = {
        for (final e in entries)
          if (e.kind == CodexKind.engineer) e.name,
      };
      for (final r in [...edOnFoot, ...edTechBroker]) {
        expect(
          names,
          containsAll(r.ingredients.keys.map((i) => i.toLowerCase())),
          reason: r.name,
        );
        expect(engineers, containsAll(r.engineers), reason: r.name);
      }
      expect(engineers, containsAll(edUnlocks.keys));
      for (final e in entries) {
        if (e.kind == CodexKind.material || e.kind == CodexKind.onFoot) {
          expect(originOf(e.name), isNotNull, reason: e.name);
        }
      }
    });

    test('the terms of the galaxy and the entries of the codex', () {
      final entries = codexEntries();
      final boom = entries.singleWhere(
        (e) => e.kind == CodexKind.galaxy && e.name == 'Boom',
      );
      expect(boom.detail, 'Faction state');
      expect(boom.hasDetails, isFalse);
      expect(
        entries.where((e) => e.kind == CodexKind.galaxy && e.name == 'None'),
        isEmpty,
      );
      // Since game 4.5, the government Anarchy is called Criminal and the
      // security level Anarchy Un-Policed.
      bool listed(final String name, final String detail) => entries.any(
        (e) =>
            e.kind == CodexKind.galaxy && e.name == name && e.detail == detail,
      );
      expect(listed('Criminal', 'Government'), isTrue);
      expect(listed('Anarchy', 'Government'), isFalse);
      expect(listed('Un-Policed', 'Security'), isTrue);
      expect(listed('High Criminal', 'Security'), isTrue);
      final stratum = entries.singleWhere(
        (e) =>
            e.kind == CodexKind.codex &&
            e.name == 'Stratum Excutitus - Emerald',
      );
      expect(stratum.detail, startsWith('Biology, Stratum'));
      expect(canonnCodex[stratum.entryId]!.value, greaterThan(0));
    });

    test('German names where EDEngineer has them; both are searched', () {
      final entries = codexEntries();
      final graphene = entries.singleWhere(
        (e) => e.kind == CodexKind.onFoot && e.name == 'Graphene',
      );
      expect(graphene.shown, 'Graphene');
      TrLocale.language = 'de';
      expect(graphene.shown, 'Graphen');
      expect(searchCodex(entries, 'graphen'), contains(graphene));
      expect(searchCodex(entries, 'Graphene'), contains(graphene));
    });

    testWidgets('a suit upgrade: each grade at Pioneer Supplies', (
      tester,
    ) async {
      await show(
        tester,
        const CodexEntry(
          CodexKind.onFootEngineering,
          'Artemis',
          '',
          'Suit:Artemis',
        ),
        materials: {ownedKey('Suit Schematic'): 1},
      );
      for (final grade in [2, 3, 4, 5]) {
        expect(find.byKey(ValueKey('codex-on-foot-$grade')), findsOne);
      }
      expect(find.text('Pioneer Supplies'), findsNWidgets(4));
      expect(
        find.byKey(ValueKey('codex-source-${edEngineerSource.name}')),
        findsOne,
      );
      expect(find.text('×1 (you have 1)'), findsWidgets);
      expect(find.textContaining('from EDEngineer by Max'), findsOne);
    });

    testWidgets('a suit modification: its engineers and what it does', (
      tester,
    ) async {
      await show(
        tester,
        const CodexEntry(
          CodexKind.onFootEngineering,
          'Enhanced tracking',
          '',
          'Suit:Enhanced tracking',
        ),
      );
      expect(find.byKey(const ValueKey('codex-on-foot-0')), findsOne);
      expect(find.textContaining('Domino Green'), findsOne);
      expect(find.text('Analysis range'), findsOne);
    });

    testWidgets('a technology broker unlock', (tester) async {
      final r = edTechBroker.firstWhere((r) => r.type == 'Guardian');
      await show(tester, CodexEntry(CodexKind.techBroker, r.name, '', r.name));
      expect(find.text('GUARDIAN TECHNOLOGY BROKER'), findsOne);
      expect(find.text(r.ingredients.keys.first), findsOne);
    });

    testWidgets('a material: where it is found, what needs it', (tester) async {
      await show(
        tester,
        const CodexEntry(CodexKind.material, 'Antimony'),
        materials: {'antimony': 7},
      );
      expect(find.byKey(const ValueKey('codex-origin')), findsOne);
      expect(find.text('Surface prospecting'), findsOne);
      expect(find.text('7'), findsOne);
      expect(find.byKey(const ValueKey('codex-uses')), findsOne);
    });

    testWidgets('an engineer: what unlocks them, their on-foot work', (
      tester,
    ) async {
      await show(tester, const CodexEntry(CodexKind.engineer, 'The Sarge'));
      expect(find.byKey(const ValueKey('codex-engineer-unlock')), findsOne);
      expect(find.text('Aberrant Shield Pattern Analysis'), findsOne);
      await show(tester, const CodexEntry(CodexKind.engineer, 'Domino Green'));
      expect(find.byKey(const ValueKey('codex-engineer-on-foot')), findsOne);
      expect(
        find.byKey(const ValueKey('codex-engineer-blueprints')),
        findsNothing,
      );
    });

    final stratumId = canonnCodex.entries
        .firstWhere((e) => e.value.value != null)
        .key;
    final log = CodexLog({
      stratumId: CodexFind(
        id: stratumId,
        first: DateTime.utc(3311, 5, 4),
        system: 'Colonia',
        regions: const ['Inner Orion Spur'],
        paid: 1234567,
      ),
      42: CodexFind(id: 42, first: DateTime.utc(3310), name: 'Blue Star'),
    });

    testWidgets('a codex entry: what Canonn knows, and the log', (
      tester,
    ) async {
      final ref = canonnCodex[stratumId]!;
      await show(
        tester,
        CodexEntry.codex(ref.name, '', stratumId, null),
        log: log,
      );
      expect(find.byKey(const ValueKey('codex-entry-reference')), findsOne);
      expect(find.text('Colonia'), findsOne);
      expect(find.text('Inner Orion Spur'), findsOne);
      expect(find.textContaining('1,234,567'), findsOne);
      expect(find.textContaining('from the Canonn'), findsOne);
      await show(tester, CodexEntry.codex(ref.name, '', stratumId, null));
      expect(find.textContaining('Not logged by you'), findsOne);
      expect(
        find.byKey(ValueKey('codex-source-${canonnSource.name}')),
        findsOne,
      );
    });

    testWidgets('the list marks what the commander logged', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: CodexView(log: log, onOpen: (_) async => true),
          ),
        ),
      );
      final search = find.byKey(const ValueKey('codex-search'));
      await tester.enterText(search, canonnCodex[stratumId]!.name);
      await tester.pump();
      expect(
        find.widgetWithText(ListTile, canonnCodex[stratumId]!.name),
        findsOne,
      );
      expect(find.textContaining(', logged'), findsOne);
      // Not in Canonn's reference: named as the journal named it.
      await tester.enterText(search, 'Blue Star');
      await tester.pump();
      expect(find.widgetWithText(ListTile, 'Blue Star'), findsOne);
      expect(find.textContaining('· logged'), findsOne);
    });
  });
}
