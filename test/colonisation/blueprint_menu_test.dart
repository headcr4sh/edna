import 'package:edna/colonisation/blueprint_menu.dart';
import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final saved = SavedPlan(id: 5, name: 'Trade', updated: DateTime.utc(2026));
  const preview = ColonyPlan(
    preview: LoadPreview(
      stations: 2,
      sites: 1,
      builds: 3,
      demolitions: 4,
      conflicts: [PlanConflict(name: 'Relay', parentId: 0, reason: 'slots')],
      token: 'preview-1',
    ),
  );
  final calls = <Map<String, Object?>>[];
  setUp(calls.clear);

  Future<void> open(
    WidgetTester tester, {
    bool active = true,
    bool dirty = true,
    String revision = 'r1',
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BlueprintMenu(
            plan: ColonyPlan(
              savedPlans: [saved],
              activeId: active ? saved.id : null,
              dirty: dirty,
              revision: revision,
            ),
            bodies: const [
              SystemBody(name: 'Test A', id: 0, kind: BodyKind.star),
            ],
            request: (params) async {
              calls.add(params);
              return params['blueprint'] == 'preview' ? preview : null;
            },
          ),
        ),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> select(WidgetTester tester, String item) async {
    await tap(tester, find.byIcon(Icons.folder_open));
    await tap(tester, find.text(item));
  }

  testWidgets('saving without an active plan requires a unique name', (
    tester,
  ) async {
    await open(tester, active: false);
    await select(tester, 'Save plan');
    await tester.enterText(find.byType(TextFormField), ' trade ');
    await tester.pumpAndSettle();
    expect(
      find.text('This name is already in use in this system.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Save'))
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextFormField), ' New ');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Save'));
    expect(calls.single, {
      'blueprint': 'save',
      'revision': 'r1',
      'name': 'New',
    });
  });

  testWidgets('save replaces only the active plan, save as creates a new one', (
    tester,
  ) async {
    await open(tester);
    await select(tester, 'Save plan');
    expect(calls.single, {'blueprint': 'save', 'revision': 'r1', 'id': 5});
    await select(tester, 'Save plan as…');
    await tester.enterText(find.byType(TextFormField), 'Industry');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Save'));
    expect(calls.last, {
      'blueprint': 'save',
      'revision': 'r1',
      'name': 'Industry',
    });
  });

  testWidgets('load shows conflicts and warns before losing unsaved changes', (
    tester,
  ) async {
    await open(tester);
    await select(tester, 'Load plan…');
    await tap(tester, find.text('Trade'));
    expect(calls.single, {'blueprint': 'preview', 'revision': 'r1', 'id': 5});
    expect(find.text('Unsaved changes will be lost.'), findsOneWidget);
    expect(find.text('Relay · Test A'), findsOneWidget);
    expect(
      find.text('No free build slot. This facility will be skipped.'),
      findsOneWidget,
    );
    expect(find.text('Planned demolitions'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(calls, hasLength(1));

    await select(tester, 'Load plan…');
    await tap(tester, find.text('Trade'));
    await open(tester, revision: 'r2');
    await tap(tester, find.widgetWithText(TextButton, 'Load plan'));
    expect(calls.last, {
      'blueprint': 'load',
      'revision': 'r1',
      'id': 5,
      'token': 'preview-1',
    });
  });

  testWidgets('reset asks for confirmation and only warns when dirty', (
    tester,
  ) async {
    await open(tester);
    await select(tester, 'Reset planning');
    expect(find.text('Unsaved changes will be lost.'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(calls, isEmpty);
    await open(tester, dirty: false);
    await select(tester, 'Reset planning');
    expect(find.text('Unsaved changes will be lost.'), findsNothing);
    await tap(tester, find.widgetWithText(TextButton, 'Reset planning'));
    expect(calls.single, {'blueprint': 'reset', 'revision': 'r1'});
  });

  testWidgets('managing saved plans renames and confirms deletion', (
    tester,
  ) async {
    await open(tester);
    await select(tester, 'Manage plans…');
    await tap(tester, find.byTooltip('Rename'));
    await tester.enterText(find.byType(TextFormField), 'Tourism');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Rename'));
    expect(calls.single, {
      'blueprint': 'rename',
      'revision': 'r1',
      'id': 5,
      'name': 'Tourism',
    });
    await select(tester, 'Manage plans…');
    await tap(tester, find.byTooltip('Delete'));
    expect(calls, hasLength(1));
    expect(find.text('Delete saved plan “Trade”?'), findsOneWidget);
    await tap(tester, find.widgetWithText(TextButton, 'Delete'));
    expect(calls.last, {'blueprint': 'delete', 'revision': 'r1', 'id': 5});
  });
}
