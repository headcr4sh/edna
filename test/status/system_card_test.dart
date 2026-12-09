import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/system_lookup.dart' show SystemDetails;
import 'package:edna/status/system_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _sol = GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0);
const _target = GalaxySystem(name: 'Jet', x: 0, y: 0, z: 40);

Future<void> _card(
  final WidgetTester tester,
  final SystemDetails? details, {
  final double width = 800,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: SystemCard(
            system: _target,
            from: _sol,
            jumpRange: 50,
            details: Future.value(details),
            onClose: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

String _text(final WidgetTester tester, final String key) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(Text),
      ),
    )
    .map((t) => t.data)
    .join(' ');

void main() {
  testWidgets('lamps for fuel and a neutron star', (tester) async {
    await _card(
      tester,
      const SystemDetails(
        primaryStarType: 'Neutron Star',
        primaryStarScoopable: false,
      ),
    );
    expect(_text(tester, 'card-scoop'), 'Not scoopable');
    expect(_text(tester, 'card-neutron'), 'Neutron star');
    await _card(
      tester,
      const SystemDetails(
        primaryStarType: 'K (Yellow-Orange) Star',
        primaryStarScoopable: true,
      ),
    );
    expect(_text(tester, 'card-scoop'), 'Scoopable');
    expect(_text(tester, 'card-neutron'), 'No neutron star');
  });

  testWidgets('without EDSM the lamps say they do not know', (tester) async {
    await _card(tester, null);
    expect(_text(tester, 'card-scoop'), 'Fuel unknown');
    expect(find.text('Details are not available right now.'), findsOneWidget);
  });

  testWidgets('closer to the centre, farther from the Bubble, side by side '
      'or stacked', (tester) async {
    for (final width in [800.0, 360.0]) {
      await _card(tester, const SystemDetails(), width: width);
      expect(_text(tester, 'card-centre'), startsWith('Galactic centre'));
      expect(_text(tester, 'card-centre'), endsWith('▼ 40 ly'));
      expect(_text(tester, 'card-sol'), 'Bubble (Sol) 40 ly ▲ 40 ly');
      expect(_text(tester, 'card-colonia'), startsWith('Colonia'));
      expect(find.text('in jump range'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
