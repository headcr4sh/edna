import 'package:edna/adaptive_shell.dart';
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/feed/feed_toasts.dart';
import 'package:edna/preferences.dart' show forgetPreferences;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../mock_preferences.dart';

void main() {
  Widget app() => MaterialApp(
    home: AdaptiveShell(
      title: const Text('t'),
      body: const Text('page'),
      navigation: Builder(
        builder: (c) => Drawer(
          child: ListTile(
            title: const Text('nav-item'),
            onTap: () => Scaffold.maybeOf(c)?.closeDrawer(),
          ),
        ),
      ),
    ),
  );

  testWidgets('narrow screens get a drawer', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    expect(find.text('nav-item'), findsNothing);
    await tester.tap(find.byType(DrawerButton));
    await tester.pumpAndSettle();
    expect(find.text('nav-item'), findsOneWidget);
  });

  testWidgets('wide screens show the navigation permanently', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    expect(find.text('nav-item'), findsOneWidget);
    expect(find.byType(DrawerButton), findsNothing);
    await tester.tap(find.text('nav-item'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('both bars slide out, stay hidden on restart and slide back', (
    tester,
  ) async {
    mockPreferences();
    await EdnaAppSettings().initialize();
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const side = ValueKey('side');
    const bottom = ValueKey('bottom');
    const page = ValueKey('content');
    const shell = MaterialApp(
      home: AdaptiveShell(
        title: Text('title'),
        navigation: SizedBox.expand(key: side),
        bottomNavigationBar: SizedBox(key: bottom, height: 60),
        body: SizedBox.expand(key: page),
      ),
    );
    Rect rect(Key key) => tester.getRect(find.byKey(key));
    await tester.pumpWidget(shell);
    final element = tester.element(find.byKey(page));
    final normal = rect(page);
    expect(
      tester.getRect(find.byType(FeedToasts)).topCenter,
      const Offset(640, 0),
    );
    expect(normal.left, 320);
    expect(normal.bottom, 740);
    await tester.tap(find.byIcon(Icons.open_in_full));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    expect(rect(side).left, inExclusiveRange(-320, 0));
    expect(rect(bottom).top, inExclusiveRange(740, 800));
    expect(rect(page).left, closeTo(rect(side).right, 0.01));
    expect(rect(page).bottom, closeTo(rect(bottom).top, 0.01));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.element(find.byKey(page)), same(element));
    expect(rect(page).left, 0);
    expect(rect(page).bottom, 800);
    expect(find.byKey(side), findsNothing);
    expect(find.byKey(bottom), findsNothing);

    await tester.pumpWidget(const SizedBox());
    forgetPreferences();
    await EdnaAppSettings().initialize();
    await tester.pumpWidget(shell);
    expect(rect(page).left, 0);
    expect(rect(page).bottom, 800);
    await tester.tap(find.byIcon(Icons.close_fullscreen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    expect(rect(side).left, inExclusiveRange(-320, 0));
    expect(rect(bottom).top, inExclusiveRange(740, 800));
    await tester.pump(const Duration(milliseconds: 200));
    expect(rect(page), normal);
    expect(EdnaAppSettings().contentMaximized, isFalse);
  });

  // Linux lays out the first frame in a hidden 1×1 px view, before the window
  // gets its size; the toolbar must not overflow there.
  testWidgets('a view too small for anything shows nothing', (tester) async {
    tester.view.physicalSize = const Size(1, 1);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: AdaptiveShell(
          title: const Text('t'),
          actions: [
            IconButton(icon: const Icon(Icons.info), onPressed: () {}),
            IconButton(icon: const Icon(Icons.settings), onPressed: () {}),
          ],
          body: const Text('page'),
          navigation: const Drawer(),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('page'), findsNothing);
    tester.view.physicalSize = const Size(400, 800);
    await tester.pump();
    expect(find.text('page'), findsOneWidget);
  });
}
