import 'package:edna/adaptive_shell.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget app() => MaterialApp(
    home: AdaptiveShell(
      appBar: AppBar(title: const Text('t')),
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

  // Linux lays out the first frame in a hidden 1×1 px view, before the window
  // gets its size; the toolbar must not overflow there.
  testWidgets('a view too small for anything shows nothing', (tester) async {
    tester.view.physicalSize = const Size(1, 1);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: AdaptiveShell(
          appBar: AppBar(
            title: const Text('t'),
            actions: [
              IconButton(icon: const Icon(Icons.info), onPressed: () {}),
              IconButton(icon: const Icon(Icons.settings), onPressed: () {}),
            ],
          ),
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
