import 'package:edna/debug/cache_panel.dart';
import 'package:edna/debug/caches.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/response_cache.dart' show CacheUsage;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Fake {
  _Fake(this.id, this.usage, {this.broken = false});

  final String id;
  CacheUsage usage;
  final bool broken;

  AppCache get cache => AppCache(
    id: id,
    name: id.toUpperCase(),
    holds: 'Things',
    usage: () async => usage,
    clear: () async {
      if (broken) throw StateError('locked');
      usage = (entries: 0, bytes: 0);
    },
  );
}

void main() {
  Future<void> show(WidgetTester tester, List<_Fake> fakes) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CachePanel(caches: [for (final f in fakes) f.cache]),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder inTile(String id, String text) => find.descendant(
    of: find.byKey(ValueKey('cache-$id')),
    matching: find.text(text),
  );
  FilledButton button(WidgetTester tester) =>
      tester.widget(find.byKey(const ValueKey('caches-clear')));

  Future<void> clear(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('caches-clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('caches-clear-confirm')));
    await tester.pumpAndSettle();
  }

  testWidgets('shows what each holds and the total; clears once confirmed', (
    tester,
  ) async {
    final a = _Fake('a', (entries: 3, bytes: 2 << 20));
    final b = _Fake('b', (entries: 1500, bytes: 1 << 20));
    await show(tester, [a, b]);
    expect(inTile('a', '2 MB'), findsOneWidget);
    expect(inTile('b', 'Entries: 1,500'), findsOneWidget);
    expect(inTile('total', '3 MB'), findsOneWidget);
    expect(inTile('total', 'Entries: 1,503'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('caches-clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(a.usage.entries, 3);

    await clear(tester);
    expect(inTile('total', 'Entries: 0'), findsOneWidget);
    expect(button(tester).onPressed, isNull, reason: 'nothing left to clear');
  });

  testWidgets('one which fails is named, and the others cleared', (
    tester,
  ) async {
    final a = _Fake('a', (entries: 3, bytes: 5), broken: true);
    final b = _Fake('b', (entries: 4, bytes: 5));
    await show(tester, [a, b]);
    await clear(tester);
    expect(find.textContaining('A: Bad state: locked'), findsOneWidget);
    expect(inTile('a', 'Entries: 3'), findsOneWidget);
    expect(inTile('b', 'Entries: 0'), findsOneWidget);
    expect(button(tester).onPressed, isNotNull);
  });

  testWidgets('fits a narrow phone, in French', (tester) async {
    TrLocale.language = 'fr';
    addTearDown(() => TrLocale.language = null);
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await show(tester, [_Fake('a', (entries: 3, bytes: 5))]);
    expect(tester.takeException(), isNull);
    expect(find.text('Vider tous les caches'), findsOneWidget);
  });
}
