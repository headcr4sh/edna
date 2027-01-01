import 'dart:convert';
import 'dart:io';

import 'package:edna/data/remote_data.dart';
import 'package:edna/galaxy_map/planned_route.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/network/state_sections.dart';
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/planner_panel.dart';
import 'package:edna/status/session_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

final result = jsonDecode(
  File('test/spansh/testdata/neutron_route.json').readAsStringSync(),
);

Map<String, dynamic> jump(final String system) => {
  'event': 'FSDJump',
  'StarSystem': system,
  'timestamp': '2026-12-08T12:00:00Z',
};

PlannedRoute plotted() =>
    PlannedRoute.fromSpansh(result, range: 30, efficiency: 60)!;

void main() {
  tearDown(() => TrLocale.language = null);

  test('the answer of Spansh becomes waypoints', () {
    final r = plotted();
    expect(r.waypoints, hasLength(8));
    expect(r.waypoints.first.system, 'Sol');
    expect(r.waypoints[1].neutron, isTrue);
    expect(r.waypoints[1].jumps, 27);
    expect(r.totalJumps, 460);
    expect(r.next!.system, 'Col 359 Sector ZZ-P d5-52');
    expect(r.jumpsLeft, greaterThan(27));
    expect(PlannedRoute.fromSpansh('x'), isNull);
  });

  group('PlannedRouteTracker', () {
    late PlannedRouteTracker t;
    late List<String> names;
    setUp(() {
      t = PlannedRouteTracker()..set(plotted());
      names = t.route.waypoints.map((w) => w.system).toList();
    });

    test('jumping to the next waypoint moves on', () {
      expect(t.apply(jump(names[1])), isTrue);
      expect(t.route.position, 1);
      expect(t.route.next!.system, names[2]);
      expect(t.route.deviated, isFalse);
    });

    test('skipping waypoints moves past them', () {
      t.apply(jump(names[4]));
      expect(t.route.position, 4);
      expect(t.route.next!.system, names[5]);
    });

    test(
      'deviating keeps the next waypoint and says so; returning clears it',
      () {
        t.apply(jump(names[1]));
        expect(t.apply(jump('Somewhere Else')), isTrue);
        expect(t.route.deviated, isTrue);
        expect(t.route.position, 1);
        expect(t.apply(jump('Elsewhere Again')), isFalse);
        t.apply(jump(names[2]));
        expect(t.route.deviated, isFalse);
        expect(t.route.position, 2);
      },
    );

    test('going back, arriving, other events', () {
      t.apply(jump(names[3]));
      t.apply(jump(names[1]));
      expect(t.route.position, 1);
      t.apply(jump(names.last));
      expect(t.route.arrived, isTrue);
      expect(t.route.next, isNull);
      expect(t.apply({'event': 'Scan'}), isFalse);
      expect(PlannedRouteTracker().apply(jump('A')), isFalse);
    });
  });

  test('protocol: the planner message and the section round trip', () {
    final m = PlannerRequestMessage(PlannerOp.plot, {
      'to': 'Colonia',
      'range': 30.5,
    });
    final d = PlannerRequestMessage.tryDecode(m.encode())!;
    expect(d.op, PlannerOp.plot);
    expect(d.params['to'], 'Colonia');
    expect(
      PlannerRequestMessage.tryDecode(
        '{"type":"planner","op":"nope","params":{}}',
      ),
      isNull,
    );
    expect(PlannerRequestMessage.tryDecode('{"type":"x"}'), isNull);

    final storage = SessionStorage();
    final message = GameStateMessage(
      loading: false,
      running: true,
      status: Status.fromServer(online: true, flags: 0, flags2: 0, guiFocus: 0),
      journal: const {},
      sections: {
        'plannedRoute': {
          'route': plotted().moved(2, deviated: true).toJson(),
          'error': 'boom',
        },
      },
    );
    StateSections.instance.applyAll(
      GameStateMessage.tryDecode(message.encode())!.sections,
    );
    expect(storage.plannedRoute.position, 2);
    expect(storage.plannedRoute.deviated, isTrue);
    expect(storage.plannerError, 'boom');
    StateSections.instance.applyAll(null);
    expect(storage.plannedRoute.isEmpty, isTrue);
  });

  test('the server plots through Spansh, and clearing forgets', () async {
    final storage = SessionStorage();
    final asked = <Map<String, Object?>>[];
    final old = RemoteData.instance.direct;
    RemoteData.instance.direct = (kind, params) async {
      expect(kind, DataKind.spanshRoute);
      asked.add(params);
      return result;
    };
    addTearDown(() => RemoteData.instance.direct = old);
    await storage.plannerPart.handle(
      PlannerRequestMessage(PlannerOp.plot, {
        'to': 'Colonia',
        'from': 'Sol',
        'range': 30.0,
        'efficiency': 55,
      }),
    );
    final form = asked.single['form']! as Map;
    expect(asked.single['route'], 'neutron');
    expect(form['from'], 'Sol');
    expect(form['efficiency'], 55);
    expect(storage.plannedRoute.waypoints, hasLength(8));
    expect(storage.plannerError, isNull);
    await storage.plannerPart.handle(
      const PlannerRequestMessage(PlannerOp.plot, {
        'from': 'Sol',
        'range': 30.0,
      }),
    );
    expect(storage.plannerError, 'No destination.');
    expect(storage.plannedRoute.waypoints, hasLength(8));
    await storage.plannerPart.handle(
      const PlannerRequestMessage(PlannerOp.clear),
    );
    expect(storage.plannedRoute.isEmpty, isTrue);
  });

  testWidgets('the panel plots, shows progress and copies', (tester) async {
    final calls = <(PlannerOp, Map<String, Object?>)>[];
    final route = plotted().moved(1, deviated: true);
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PlannerPanel(
              route: route,
              jumpRange: 32.5,
              error: 'The jump range is not known.',
              run: (op, p) async => calls.add((op, p)),
            ),
          ),
        ),
      ),
    );
    expect(
      find.text(
        'Next: Col 359 Sector DG-O d6-17 · ${route.jumpsLeft} jumps left',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('planner-deviated')), findsOneWidget);
    expect(find.byKey(const ValueKey('planner-error')), findsOneWidget);
    expect(find.text('32.5'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('planner-to')), 'Colonia');
    await tester.tap(find.byKey(const ValueKey('planner-plot')));
    await tester.tap(find.byKey(const ValueKey('planner-copy')));
    await tester.pump();
    expect(calls[0].$1, PlannerOp.plot);
    expect(calls[0].$2, {'to': 'Colonia', 'range': 32.5, 'efficiency': 60});
    expect(calls[1].$1, PlannerOp.copyNext);
    expect(
      find.textContaining('is on the clipboard of the game PC'),
      findsOneWidget,
    );
    TrLocale.language = 'de';
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PlannerPanel(route: const PlannedRoute(), busy: true),
          ),
        ),
      ),
    );
    expect(find.text('Plane…'), findsOneWidget);
  });
}
