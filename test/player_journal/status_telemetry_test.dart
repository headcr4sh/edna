import 'dart:convert';
import 'dart:io';

import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/status/telemetry_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Status sample(final String name) => Status.fromJson(
  jsonDecode(
        File(
          'test/player_journal/testdata/status/$name.json',
        ).readAsStringSync(),
      )
      as Map<String, dynamic>,
);

void main() {
  test('ship status', () {
    final s = sample('ship');
    expect(s.pips!.engines, 8);
    expect(s.pips!.system, 4);
    expect(s.fireGroup, 1);
    expect(s.fuelMain, 12.5);
    expect(s.fuelReservoir, 0.63);
    expect(s.cargoTons, 24);
    expect(s.legalState, LegalState.clean);
    expect(s.balance, 1234567);
    expect(s.destination!.name, 'Hutton Orbital');
    expect(s.destination!.body, 4);
    expect(s.latitude, isNull);
  });

  test('srv status', () {
    final s = sample('srv');
    expect(s.latitude, -12.3456);
    expect(s.heading, 270);
    expect(s.bodyName, 'Alpha Centauri A 1 a');
    expect(s.gravity, 0.12);
    expect(s.destination, isNull);
  });

  test('on foot status', () {
    final s = sample('on_foot');
    expect(s.oxygen, 0.9);
    expect(s.health, 0.75);
    expect(s.temperature, 293);
    expect(s.selectedWeapon, r'$humanoid_fists_name;');
    expect(s.pips, isNull);
  });

  test('game state round trip keeps the telemetry, old messages decode', () {
    final message = GameStateMessage(
      loading: false,
      running: true,
      status: sample('ship'),
      journal: const {},
    );
    final decoded = GameStateMessage.tryDecode(message.encode())!;
    expect(decoded.status.pips!.weapons, 4);
    expect(decoded.status.fuelMain, 12.5);
    expect(decoded.status.destination!.name, 'Hutton Orbital');
    final old = GameStateMessage.tryDecode(
      jsonEncode({
        'type': Protocol.gameStateType,
        'loading': false,
        'running': true,
        'status': {'online': true, 'flags': 1, 'guiFocus': 0},
        'journal': {},
      }),
    )!;
    expect(old.status.extra, isEmpty);
    expect(old.status.pips, isNull);
  });

  testWidgets('pips and fuel are shown', (tester) async {
    final s = sample('ship');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              PipsBar(s.pips!),
              FuelGauge(s, capacity: 25),
              LegalBadge(s.legalState!),
            ],
          ),
        ),
      ),
    );
    expect(find.text('2.0'), findsNWidgets(2));
    expect(find.text('4.0'), findsOneWidget);
    expect(find.text('ENG'), findsOneWidget);
    expect(find.text('12.50 t + 0.63 t'), findsOneWidget);
    expect(find.text('CLEAN'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byKey(const ValueKey('fuel-gauge')),
    );
    expect(bar.value, closeTo(0.5, 1e-9));
    TrLocale.language = 'de';
    addTearDown(() => TrLocale.language = null);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: LegalBadge(LegalState.wanted))),
    );
    expect(find.text('GESUCHT'), findsOneWidget);
  });

  test('a legal state of a newer game is shown as the game wrote it', () {
    expect(
      legalStateText(LegalState.other, raw: 'UnconfirmedBounty'),
      'Unconfirmed Bounty',
    );
    expect(legalStateText(LegalState.other), 'Unknown');
    expect(legalStateText(LegalState.wanted, raw: 'Wanted'), 'Wanted');
  });
}
