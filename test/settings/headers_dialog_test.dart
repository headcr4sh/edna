import 'package:edna/settings/headers_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Map<String, String>? result;
  Future<void> open(
    final WidgetTester tester,
    final Map<String, String> headers, {
    final double width = 800,
  }) async {
    result = null;
    await tester.binding.setSurfaceSize(Size(width, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await showHeadersDialog(context, headers),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder at(final String key) => find.byKey(ValueKey(key));
  Future<void> save(final WidgetTester tester) async {
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  }

  testWidgets('headers are edited, added and removed in a table', (
    tester,
  ) async {
    await open(tester, {'Authorization': 'Bearer abc', 'X-Old': '1'});
    bool hidden() => tester.widget<TextField>(at('header-value-0')).obscureText;
    expect(hidden(), isTrue);
    await tester.tap(at('headers-show'));
    await tester.pump();
    expect(hidden(), isFalse);

    await tester.enterText(at('header-value-0'), 'Bearer x,y=z');
    await tester.tap(at('header-remove-1'));
    await tester.pump();
    await tester.tap(at('header-add'));
    await tester.pump();
    await tester.enterText(at('header-key-1'), ' X-Org ');
    await tester.enterText(at('header-value-1'), '42');
    // A row left empty is none.
    await tester.tap(at('header-add'));
    await tester.pump();
    await save(tester);
    expect(result, {'Authorization': 'Bearer x,y=z', 'X-Org': '42'});
  });

  testWidgets('what HTTP does not allow cannot be saved', (tester) async {
    await open(tester, {}, width: 360);
    expect(tester.takeException(), isNull);
    await tester.tap(at('header-add'));
    await tester.pump();
    for (final (key, value, other) in [
      ('', 'x', ''),
      ('two words', 'x', ''),
      ('X-Org', 'ü', ''),
      ('X-Org', 'x', 'x-org'),
    ]) {
      await tester.enterText(at('header-key-0'), key);
      await tester.enterText(at('header-value-0'), value);
      await tester.enterText(at('header-key-1'), other);
      await tester.pump();
      await save(tester);
      expect(find.text('Save'), findsOneWidget, reason: '$key $value $other');
    }
    await tester.tap(at('header-remove-1'));
    await tester.pump();
    await save(tester);
    expect(result, {'X-Org': 'x'});
  });
}
