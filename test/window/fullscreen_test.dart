import 'package:edna/adaptive_shell.dart';
import 'package:edna/theme/hud_fx.dart' show HudFx, HudVerticalRule;
import 'package:edna/window/fullscreen.dart';
import 'package:edna/window/fullscreen_button.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final calls = <String>[];
  var fullscreen = false;

  setUp(() {
    calls.clear();
    fullscreen = false;
    FullscreenKey.isFullscreen.value = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(FullscreenKey.channel, (call) async {
          calls.add(call.method);
          return fullscreen = !fullscreen;
        });
  });

  tearDown(() {
    FullscreenKey.uninstall();
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(FullscreenKey.channel, null);
  });

  test('toggle asks the runner and tells the new state', () async {
    expect(await FullscreenKey.toggle(), isTrue);
    expect(await FullscreenKey.toggle(), isFalse);
    expect(calls, ['toggleFullscreen', 'toggleFullscreen']);
  });

  test('a runner without the channel is no error', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(FullscreenKey.channel, null);
    expect(await FullscreenKey.toggle(), isNull);
  });

  testWidgets('F11 toggles on Linux and Windows, other keys pass', (
    tester,
  ) async {
    for (final platform in [TargetPlatform.linux, TargetPlatform.windows]) {
      debugDefaultTargetPlatformOverride = platform;
      calls.clear();
      FullscreenKey.install();
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      await tester.sendKeyEvent(LogicalKeyboardKey.f11);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.pump();
      expect(calls, ['toggleFullscreen'], reason: '$platform');
      FullscreenKey.uninstall();
    }
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('macOS keeps F11 to itself', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    FullscreenKey.install();
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    expect(calls, isEmpty);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the button toggles and shows the state, also after F11', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    FullscreenKey.install();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(appBar: AppBar(actions: const [FullscreenButton()])),
      ),
    );
    expect(find.byIcon(Icons.fullscreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fullscreen-button')));
    await tester.pump();
    expect(calls, ['toggleFullscreen']);
    expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    await tester.pump();
    expect(find.byIcon(Icons.fullscreen), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('no button where the window cannot be toggled', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(appBar: AppBar(actions: const [FullscreenButton()])),
      ),
    );
    expect(find.byKey(const ValueKey('fullscreen-button')), findsNothing);
    expect(find.byType(HudVerticalRule), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('one rule separates settings from both view controls', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    Widget bar() => const MaterialApp(
      home: AdaptiveShell(
        title: Text('Title'),
        body: SizedBox(),
        navigation: Drawer(),
        actions: [
          IconButton(
            key: ValueKey('settings'),
            icon: Icon(Icons.settings),
            onPressed: null,
          ),
        ],
      ),
    );
    await tester.pumpWidget(bar());
    final rule = find.byType(HudVerticalRule);
    expect(rule, findsOneWidget);
    // Between the buttons, with room on both sides.
    final settings = tester.getRect(find.byKey(const ValueKey('settings')));
    final maximize = tester.getRect(
      find.byKey(const ValueKey('maximize-content-button')),
    );
    final fullscreen = tester.getRect(
      find.byKey(const ValueKey('fullscreen-button')),
    );
    final between = tester.getRect(rule);
    expect(between.left, greaterThanOrEqualTo(settings.right));
    expect(maximize.left, greaterThanOrEqualTo(between.right));
    expect(maximize.left - settings.right, greaterThanOrEqualTo(16));
    expect(fullscreen.left, greaterThanOrEqualTo(maximize.right));
    // Still: nothing left to settle.
    expect(tester.hasRunningAnimations, isFalse);

    HudFx.still = false;
    addTearDown(() => HudFx.still = true);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(bar());
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the glint runs down all rules at once, whenever shown', (
    tester,
  ) async {
    HudFx.still = false;
    addTearDown(() => HudFx.still = true);
    Widget rules(final int count) => MaterialApp(
      home: Row(
        children: [for (var i = 0; i < count; i++) const HudVerticalRule()],
      ),
    );
    await tester.pumpWidget(rules(1));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(rules(2));
    await tester.pump(const Duration(milliseconds: 300));
    final glints = [
      for (final state in tester.stateList(find.byType(HudVerticalRule)))
        (state as dynamic).debugGlint as double,
    ];
    expect(glints, hasLength(2));
    expect(glints.first, greaterThan(0));
    expect(glints.last, closeTo(glints.first, 0.01));
    await tester.pumpWidget(const SizedBox());
  });
}
