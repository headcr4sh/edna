import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/navigation.dart' show ActivityMenu, EdnaAppBarTitle;
import 'package:edna/pilot_activity.dart' show PilotActivity;
import 'package:edna/theme/hud_fx.dart' show HudVerticalRule;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../mock_preferences.dart';

void main() {
  testWidgets('the pilot chooses an activity, kept for the next start', (
    tester,
  ) async {
    mockPreferences();
    final settings = await EdnaAppSettings().initialize();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(appBar: AppBar(actions: const [ActivityMenu()])),
      ),
    );
    final menu = find.byType(ActivityMenu);
    expect(settings.pilotActivity, PilotActivity.cruising);

    await tester.tap(menu);
    await tester.pumpAndSettle();
    final labels = find.descendant(
      of: find.byType(PopupMenuItem<PilotActivity>),
      matching: find.byType(Text),
    );
    expect(tester.widgetList<Text>(labels).map((final t) => t.data), [
      'Cruising',
      'Trading',
      'Exploration',
      'Mining',
      'Hunting',
      'Powerplay',
    ]);
    await tester.tap(find.text('Mining'));
    await tester.pumpAndSettle();

    expect(find.text('Mining'), findsNothing);
    expect(
      find.descendant(
        of: menu,
        matching: find.byIcon(PilotActivity.mining.icon),
      ),
      findsOneWidget,
    );
    await EdnaAppSettings().initialize();
    expect(settings.pilotActivity, PilotActivity.mining);
  });

  testWidgets('it is left of the headline, a rule between them', (
    tester,
  ) async {
    mockPreferences();
    await EdnaAppSettings().initialize();
    Widget app(final String page) => MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: EdnaAppBarTitle(page: page)),
      ),
    );
    await tester.pumpWidget(app('colonisation'));
    final rule = find.byType(HudVerticalRule);
    final text = find.descendant(
      of: find.byType(EdnaAppBarTitle),
      matching: find.byType(Text),
    );
    expect(text, findsWidgets);
    expect(
      tester.getRect(rule).left,
      greaterThanOrEqualTo(tester.getRect(find.byType(ActivityMenu)).right),
    );
    expect(
      tester.getRect(text.first).left,
      greaterThanOrEqualTo(tester.getRect(rule).right),
    );

    // No headline: nothing to set apart.
    await tester.pumpWidget(app(''));
    expect(find.byType(ActivityMenu), findsOneWidget);
    expect(rule, findsNothing);
  });
}
