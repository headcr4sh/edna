import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/colonisation/plan_editor.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const star = SystemBody(name: 'Test A', id: 0, kind: BodyKind.star);
const moon = SystemBody(
  name: 'Test A 1 a',
  id: 5,
  kind: BodyKind.planet,
  landable: true,
);

Future<BuildContext> host(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: SizedBox()));
  return tester.element(find.byType(SizedBox).first);
}

void main() {
  testWidgets('only landable bodies have editable surface slots', (
    tester,
  ) async {
    final context = await host(tester);
    for (final body in [star, moon]) {
      final result = editBuildSlots(
        context,
        body: body,
        counts: (orbit: 2, surface: 3),
        occupied: (orbit: 1, surface: 0),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Surface slots'),
        body == star ? findsNothing : findsOneWidget,
      );
      final field = find.byType(TextFormField).first;
      for (final bad in ['', '0', '${ColonyPlan.maxSlots + 1}']) {
        await tester.enterText(field, bad);
        await tester.pump();
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
      }
      await tester.enterText(field, '4');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(await result, (orbit: 4, surface: body == star ? 0 : 3));
    }
  });

  testWidgets(
    'orbital suggestions can be changed without overwriting typed names',
    (tester) async {
      final context = await host(tester);
      final result = editPlannedFacility(
        context,
        body: star,
        surface: false,
        takenNames: ['Kaylee’s Rest'],
      );
      await tester.pumpAndSettle();
      String name() =>
          tester.widget<TextField>(find.byType(TextField)).controller!.text;
      final first = name();
      expect(first, isNotEmpty);
      await tester.tap(find.byTooltip('Suggest another name'));
      await tester.pumpAndSettle();
      expect(name(), isNot(first));
      await tester.enterText(find.byType(TextField), ' kaylee’s REST ');
      await tester.pump();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), ' Beacon ');
      await tester.pump();
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      expect(find.text('Planetary port'), findsNothing);
      await tester.tap(find.text('Installation').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Relay').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final site = (await result)!;
      expect(site.name, 'Beacon');
      expect(site.parentId, 0);
      expect(site.type, 'Installation');
      expect(site.subtype, 'Relay');
      expect(site.layout, 'Enodia');
    },
  );

  testWidgets('a surface plan can keep its own name, id and layout', (
    tester,
  ) async {
    final context = await host(tester);
    final plan = PlannedFacility(
      id: 9,
      parentId: 5,
      name: 'Research Base',
      type: 'OnFootSettlement',
      subtype: 'Bio • Medium',
      layout: 'Caerus',
    );
    final result = editPlannedFacility(
      context,
      body: moon,
      surface: true,
      existing: plan,
      takenNames: [plan.name],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    expect(find.text('Coriolis'), findsNothing);
    await tester.tap(find.text('Settlement').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((await result)!.toJson(), plan.toJson());
  });
}
