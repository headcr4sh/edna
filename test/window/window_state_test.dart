import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File;

import 'package:edna/preferences.dart';
import 'package:edna/window/fullscreen.dart';
import 'package:edna/window/window_state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../mock_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = DesktopWindow.channel;
  const key = DesktopWindow.preferenceKey;
  const bounds = {'x': -1550, 'y': 41, 'width': 1234, 'height': 678};
  late DesktopWindow window;
  Map<Object?, Object?>? restored;
  String? monitor;

  Future<void> changed(Map<String, Object> values) async {
    final response = await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall('changed', values)),
      null,
    );
    channel.codec.decodeEnvelope(response!);
  }

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    window = DesktopWindow();
    restored = null;
    monitor = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'fullscreenMonitor') return monitor;
      expect(call.method, 'restore');
      restored = call.arguments as Map<Object?, Object?>;
      return restored!['fullscreen'] == true;
    });
  });

  tearDown(() {
    channel.setMethodCallHandler(null);
    messenger.setMockMethodCallHandler(channel, null);
    FullscreenKey.isFullscreen.value = false;
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'a restart in fullscreen keeps the maximized and normal placements',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/preferences.json');
      debugPreferences = await FilePreferences.open(file);
      forgetPreferences();
      await window.restore();
      expect(restored, isEmpty);
      await changed({...bounds, 'maximized': false, 'fullscreen': false});
      await changed({'maximized': true});
      await changed({'fullscreen': true});
      // Close before the debounce timer fires.
      await window.flush();

      debugPreferences = await FilePreferences.open(file);
      forgetPreferences();
      FullscreenKey.isFullscreen.value = false;
      window = DesktopWindow();
      await window.restore();
      expect(restored, {...bounds, 'maximized': true, 'fullscreen': true});
      expect(FullscreenKey.isFullscreen.value, isTrue);
      // GTK briefly drops both flags while leaving fullscreen.
      await changed({
        'x': 0,
        'y': 0,
        'width': 1920,
        'height': 1080,
        'fullscreen': false,
        'maximized': false,
      });
      await changed({'fullscreen': false, 'maximized': true});
      expect(FullscreenKey.isFullscreen.value, isFalse);
      await window.flush();
      expect(jsonDecode(debugPreferences!.getString(key)!), {
        ...bounds,
        'maximized': true,
        'fullscreen': false,
      });
    },
  );

  test('a fullscreen monitor move without a resize survives restart', () async {
    mockPreferences();
    await window.restore();
    monitor = 'DP-1';
    await changed({'fullscreen': true});
    await window.flush();
    expect(jsonDecode(debugPreferences!.getString(key)!), {
      'fullscreen': true,
      'fullscreenMonitor': 'DP-1',
    });

    // Two displays with the same mode. No window event before quitting.
    monitor = 'DP-2';
    await window.flush();
    window = DesktopWindow();
    await window.restore();
    expect(restored, {'fullscreen': true, 'fullscreenMonitor': 'DP-2'});
    monitor = null;
    await window.flush();
    expect(jsonDecode(debugPreferences!.getString(key)!), restored);
  });

  testWidgets('resize events coalesce and keep the last known position', (
    tester,
  ) async {
    mockPreferences({key: jsonEncode(bounds)});
    await window.restore();
    debugDefaultTargetPlatformOverride = null;
    await changed({'width': 920, 'height': 690});
    await tester.pump(const Duration(milliseconds: 200));
    await changed({'width': 960, 'height': 720});
    await tester.pump(const Duration(milliseconds: 200));
    expect(jsonDecode(debugPreferences!.getString(key)!), bounds);
    await tester.pump(const Duration(milliseconds: 200));
    expect(jsonDecode(debugPreferences!.getString(key)!), {
      ...bounds,
      'width': 960,
      'height': 720,
    });
  });

  test('invalid geometry never reaches the native window', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    mockPreferences({
      key: '{"width":-10,"height":3,"x":1,"fullscreen":123,"maximized":true}',
    });
    await window.restore();
    expect(restored, {'maximized': true});
  });

  test('macOS also restores the window', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    mockPreferences({key: jsonEncode(bounds)});
    await window.restore();
    expect(restored, bounds);
  });

  test('mobile does not request desktop placement', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await window.restore();
    expect(restored, isNull);
  });
}
