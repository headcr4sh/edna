import 'dart:async';

import 'package:edna/app_settings.dart';
import 'package:edna/debug/sql/database_panel.dart';
import 'package:edna/debug/sql/sql_history.dart';
import 'package:edna/debug/sql/sql_model.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_loader.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Answers without SQLite, whose isolate does not run in the time of a widget
/// test; see sql_access_test.dart for the real one.
class _Fake implements SqlAccess, SqlConnection {
  final asked = <(String, int)>[];
  Completer<SqlPage>? slow;
  int cancelled = 0;

  @override
  Future<List<SqlDatabaseFile>> databases() async => const [
    SqlDatabaseFile(name: 'galaxy.db', path: '/galaxy.db', bytes: 3 << 30),
    SqlDatabaseFile(name: 'logs.sqlite', path: '/logs', bytes: 4096),
  ];

  @override
  Future<SqlConnection> open(final SqlDatabaseFile file) async => this;

  @override
  Future<List<SqlTable>> tables() async => const [
    SqlTable('ship', [SqlColumn('id', 'INTEGER'), SqlColumn('name', 'TEXT')]),
    SqlTable('star', [SqlColumn('address', 'INTEGER')]),
  ];

  @override
  Future<SqlIssue?> check(final String sql) async => sql.contains('nope')
      ? sqliteIssue(sql, 'no such table: nope', null)
      : refusedSql(sql);

  @override
  Future<SqlPage> run(
    final String sql, {
    final int offset = 0,
    final int limit = 100,
  }) {
    asked.add((sql, offset));
    if (slow case final slow?) return slow.future;
    final count = offset == 0 ? limit : 20;
    return Future.value(
      SqlPage(
        columns: const ['id', 'name'],
        rows: [
          for (var i = 1; i <= count; i++) [offset + i, 'Ship ${offset + i}'],
        ],
        hasMore: offset == 0,
        elapsed: const Duration(milliseconds: 12),
      ),
    );
  }

  @override
  void cancel() {
    cancelled++;
    slow?.completeError(const SqlIssue(SqlIssueKind.cancelled));
  }

  @override
  Future<void> close() async {}
}

void main() {
  late _Fake db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await EdnaAppSettings().initialize();
    SqlHistory.clear('galaxy.db');
    SqlHistory.clear('logs.sqlite');
    db = _Fake();
  });

  Finder key(final String key) => find.byKey(ValueKey(key));

  Future<void> show(
    final WidgetTester tester, {
    final Size size = const Size(900, 800),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: EdnaTheme.darkTheme,
        home: Scaffold(body: DatabasePanel(access: db)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> write(final WidgetTester tester, final String sql) async {
    await tester.tap(find.text('SQL'));
    await tester.pumpAndSettle();
    await tester.enterText(key('sql-query'), sql);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }

  testWidgets('tables: page by page, sorted and filtered', (tester) async {
    await show(tester);
    expect(find.text('galaxy.db (3 GB)'), findsOneWidget);
    // One row: the dropdown and the buttons beside it line up.
    final dropdown = tester.getRect(key('sql-database-galaxy.db'));
    final mode = tester.getRect(key('sql-mode'));
    expect((mode.top, mode.bottom), (dropdown.top, dropdown.bottom));
    expect(find.text('Ship 1'), findsOneWidget);
    expect(find.text('Rows 1 to 100 in 0.012 s'), findsOneWidget);

    await tester.tap(key('sql-next'));
    await tester.pumpAndSettle();
    expect(db.asked.last, ('SELECT * FROM "ship"', 100));
    expect(find.text('Rows 101 to 120 in 0.012 s'), findsOneWidget);

    for (final order in ['', ' DESC']) {
      await tester.tap(key('sql-column-name'));
      await tester.pumpAndSettle();
      expect(db.asked.last, ('SELECT * FROM "ship"\nORDER BY "name"$order', 0));
    }

    await tester.tap(key('sql-filter-add'));
    await tester.pumpAndSettle();
    await tester.enterText(key('sql-filter-value'), '7');
    await tester.tap(key('sql-filter-apply'));
    await tester.pumpAndSettle();
    expect(find.text('id contains 7'), findsOneWidget);
    expect(db.asked.last.$1, contains(r"""WHERE "id" LIKE '%7%' ESCAPE '\'"""));

    // All of a row.
    await tester.tap(key('sql-row-1'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsNWidgets(2));
  });

  testWidgets('a query counts the time it runs and can be cancelled', (
    tester,
  ) async {
    await show(tester);
    await write(tester, 'SELECT 1');
    db.slow = Completer();
    await tester.tap(key('sql-query'));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump(const Duration(milliseconds: 200));
    expect(db.asked.last, ('SELECT 1', 0));
    expect(find.byType(EliteLoader), findsOneWidget);
    expect(find.textContaining('Running for'), findsOneWidget);

    await tester.tap(key('sql-cancel'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(db.cancelled, 1);
    expect(find.byType(EliteLoader), findsNothing);
    expect(find.textContaining('Cancelled after'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(key('sql-run')).enabled, isTrue);
  });

  testWidgets('what is wrong with a query is marked while it is typed', (
    tester,
  ) async {
    await show(tester);
    await write(tester, 'SELECT * FROM nope');
    expect(find.text('no such table: nope'), findsOneWidget);
    final span = tester
        .state<EditableTextState>(find.byType(EditableText))
        .buildTextSpan();
    final marked = <String>[];
    span.visitChildren((final s) {
      if (s is TextSpan &&
          s.style?.decorationStyle == TextDecorationStyle.wavy) {
        marked.add(s.text!);
      }
      return true;
    });
    expect(marked, ['nope']);
    expect(span.toPlainText(), 'SELECT * FROM nope');

    await tester.enterText(key('sql-query'), 'DELETE FROM ship');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(
      find.text('Only SELECT statements can be run here.'),
      findsOneWidget,
    );
    // Seen while typing only, never run.
    expect(db.asked, hasLength(1));
  });

  testWidgets('queries are kept per database and can be taken up again', (
    tester,
  ) async {
    await show(tester);
    for (final sql in ['SELECT 1', 'SELECT 2', 'SELECT 1']) {
      await write(tester, sql);
      await tester.tap(key('sql-run'));
      await tester.pumpAndSettle();
    }
    expect(SqlHistory.of('galaxy.db'), ['SELECT 1', 'SELECT 2']);
    expect(SqlHistory.of('logs.sqlite'), isEmpty);
    SqlHistory.add('logs.sqlite', 'SELECT 3');
    await tester.tap(key('sql-history'));
    await tester.pumpAndSettle();
    expect(find.text('SELECT 3'), findsNothing);
    await tester.tap(key('sql-history-1'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(key('sql-query')).controller!.text,
      'SELECT 2',
    );
    await tester.tap(key('sql-history'));
    await tester.pumpAndSettle();
    await tester.tap(key('sql-history-clear'));
    await tester.pumpAndSettle();
    expect(SqlHistory.of('galaxy.db'), isEmpty);
    expect(SqlHistory.of('logs.sqlite'), ['SELECT 3']);
  });

  testWidgets('fits a phone, upright and on its side', (tester) async {
    for (final size in const [Size(360, 560), Size(640, 260)]) {
      await show(tester, size: size);
      await write(tester, 'SELECT * FROM nope');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
