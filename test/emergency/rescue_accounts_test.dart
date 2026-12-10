import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/emergency/rescue_accounts.dart';
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/settings/settings_page.dart' show SettingsPage;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Outside of the fake time of a widget test: their timers are real ones.
  setUpAll(() {
    PlayerJournal();
    SessionStorage();
  });

  test('derives the nickname the Fuel Rats would', () {
    expect(fuelRatsNickname('CMDR Jean-Luc Picard'), 'JeanLuc_Picard');
    expect(fuelRatsNickname('Zoë St. Clair'), 'Zoe_St_Clair');
    expect(fuelRatsNickname('42 Squeaks'), 'c_42_Squeaks');
    expect(fuelRatsNickname('A' * 40), 'A' * 29);
    expect(fuelRatsNickname('9${'A' * 40}'), 'c_9${'A' * 26}');
    // What is derived passes the check.
    for (final cmdr in ['A' * 40, '9${'B' * 40}', 'CMDR ${'C' * 35}']) {
      expect(nicknameProblem(fuelRatsNetwork, fuelRatsNickname(cmdr)!), isNull);
    }
    expect(fuelRatsNickname('...'), isNull);
  });

  test('checks nicknames by the rules of each group', () {
    expect(nicknameProblem(fuelRatsNetwork, 'Jameson[PC]'), isNull);
    expect(nicknameProblem(fuelRatsNetwork, ''), isNull);
    expect(nicknameProblem(fuelRatsNetwork, 'Jame-son'), isNotNull);
    expect(nicknameProblem(fuelRatsNetwork, 'J' * 29), isNull);
    expect(nicknameProblem(fuelRatsNetwork, 'J' * 30), isNotNull);
    expect(nicknameProblem(hullSealsNetwork, 'Jame-son'), isNull);
    expect(nicknameProblem(hullSealsNetwork, '1Jameson'), isNotNull);
  });

  test('the IRC servers are the documented ones, TLS on 6697', () {
    expect(fuelRatsNetwork.server(null).host, 'irc.fuelrats.com');
    expect(
      fuelRatsNetwork.server('irc.eu.fuelrats.com').host,
      'irc.eu.fuelrats.com',
    );
    expect(fuelRatsNetwork.server('evil.example').host, 'irc.fuelrats.com');
    expect(hullSealsNetwork.server(null).host, 'irc.hullseals.space');
    expect(hullSealsNetwork.server(null).port, 6697);
    expect(hullSealsNetwork.server(null).tls, isTrue);
  });

  testWidgets('the preferences keep the nicknames, never a password', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'app.mode': 'client',
      'app.locale': 'en',
    });
    await EdnaAppSettings().initialize();
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SettingsPage(),
      ),
    );
    await tester.pump();
    // The rescue groups have a category of their own.
    await tester.tap(find.byKey(const ValueKey('prefs-emergency')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('The Hull Seals'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('The Fuel Rats'), findsOneWidget);
    expect(find.text('irc.hullseals.space:6697 (TLS)'), findsOneWidget);

    await tester.tap(find.text('IRC Nickname').first);
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, 'Jame-son');
    await tester.pump();
    expect(
      find.text('Only letters, digits and | { } [ ] ( ) _'),
      findsOneWidget,
    );
    await tester.enterText(field, 'Jameson[PC]');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      EdnaAppSettings().rescueSetting('fuelRats', 'nickname'),
      'Jameson[PC]',
    );
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getKeys().where((k) => k.startsWith('rescue.')),
      everyElement(isNot(contains('password'))),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 5));
  });
}
