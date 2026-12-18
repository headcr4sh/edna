import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/input/x52_display.dart';
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/settings/settings_page.dart' show SettingsPage;
import 'package:edna/settings/x52_lights_editor.dart' show X52LightsEditor;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../mock_preferences.dart';

/// A stick which takes everything, until it is unplugged.
class _FakeX52 implements X52Device {
  bool unplugged = false;

  @override
  void command(final int index, final int value) {
    if (unplugged) throw const X52Exception(X52Status.notFound, 'errno 19');
  }

  @override
  bool get attached => !unplugged;

  @override
  void close() {}
}

void main() {
  // Outside of the fake time of a widget test: their timers are real ones.
  setUpAll(() {
    PlayerJournal();
    SessionStorage();
  });

  testWidgets('the lights are set only while an X52 is connected', (
    tester,
  ) async {
    mockPreferences({
      'app.mode': 'server',
      'app.locale': 'en',
      'input.x52Display': true,
    });
    await EdnaAppSettings().initialize();
    await tester.binding.setSurfaceSize(const Size(1400, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final device = _FakeX52();
    var connected = false;
    final previous = X52Display.instance;
    final x52 = X52Display.instance = X52Display(
      open: () => connected
          ? (device: device, status: X52Status.ready, detail: 'X52 Pro')
          : (device: null, status: X52Status.notFound, detail: null),
      system: () => null,
      danger: () => false,
      changes: ValueNotifier(0),
      retry: const Duration(seconds: 1),
      messageFor: Duration.zero,
    )..configure(enabled: true);
    addTearDown(() {
      x52.configure(enabled: false);
      X52Display.instance = previous;
    });

    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SettingsPage(),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('prefs-hardware')));
    await tester.pumpAndSettle();
    expect(x52.status, X52Status.notFound);
    expect(find.byType(X52LightsEditor), findsNothing);

    // All that it does is told in one place, the stick connected or not.
    await tester.tap(find.byKey(const ValueKey('x52-info')));
    await tester.pumpAndSettle();
    expect(find.text('The X52 with E.D.N.A.'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('The X52 with E.D.N.A.'), findsNothing);

    // Plugged in: found when looked for again, then it can be set.
    connected = true;
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(x52.status, X52Status.ready);
    expect(find.byType(X52LightsEditor), findsOneWidget);

    // Unplugged, with nothing written: gone with it.
    device.unplugged = true;
    connected = false;
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(x52.status, X52Status.notFound);
    expect(find.byType(X52LightsEditor), findsNothing);
  }, skip: !X52Display.supported);
}
