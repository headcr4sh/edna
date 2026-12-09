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
    debugDefaultTargetPlatformOverride = null;
  });
}
