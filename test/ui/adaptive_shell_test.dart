import 'package:edna/adaptive_shell.dart';
import 'package:flutter/material.dart';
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
}
