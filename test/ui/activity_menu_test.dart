import 'dart:io' show File;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxyMap, GalaxySystem;
import 'package:edna/navigation.dart' show ActivityMenu, EdnaAppBarTitle;
import 'package:edna/pilot_activity.dart' show PilotActivity;
import 'package:edna/ship/activity_fit.dart' show activityModel;
import 'package:edna/ship/activity_model.dart' show ActivityModel;
import 'package:edna/ship/ship_model.dart';
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/theme/hud_fx.dart' show HudVerticalRule;
import 'package:edna/widgets/pilot_widgets.dart' show GaugeCircle;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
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
      'Colonisation',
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

  testWidgets('the tooltip tells how the ship suits the activity', (
    tester,
  ) async {
    mockPreferences();
    final settings = await EdnaAppSettings().initialize();
    settings.pilotActivity = PilotActivity.mining;
    activityModel.value = ActivityModel.fromJson(
      File('assets/activities-model.json').readAsStringSync(),
    );
    addTearDown(() {
      activityModel.value = null;
      SessionStorage().ship = null;
      SessionStorage().galaxyMap = null;
    });
    SessionStorage().ship = const ShipLoadout(
      ship: 'python',
      cargoCapacity: 96,
      maxJumpRange: 20,
      modules: [ShipModule(slot: '1', item: 'hpt_mininglaser_fixed_medium')],
    );
    SessionStorage().galaxyMap = const GalaxyMap(
      current: GalaxySystem(name: 'Far', x: 0, y: 0, z: 60500),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(appBar: AppBar(actions: const [ActivityMenu()])),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(ActivityMenu)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Current activity'), findsOneWidget);
    final chosen = tester.widget<Text>(find.text('Mining'));
    expect(chosen.style?.fontWeight, FontWeight.bold);
    expect(find.byType(GaugeCircle), findsOneWidget);
    expect(find.text('Fit a refinery'), findsOneWidget);
    expect(find.text('Location'), findsOneWidget);
    expect(find.textContaining(' from Colonia, about '), findsOneWidget);
    expect(find.textContaining('Estimated by E.D.N.A.'), findsOneWidget);
  });
}
