import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/system_map/station_glyph.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'a demolition badge takes precedence over pause until cancelled',
    (tester) async {
      final paused = ConstructionDepot(
        marketId: 55,
        updated: DateTime.utc(2026),
        enabled: false,
      );
      Future<Object> show(bool demolition) async {
        final marker = FacilityMarker(
          site: paused,
          demolition: demolition,
          onTap: null,
          onHover: (_) {},
          selected: false,
          hovered: false,
        );
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(child: marker),
          ),
        );
        return marker.spriteKey;
      }

      final glyph = find.byType(StationGlyph);
      final cross = paints
        ..line(color: EdnaTheme.danger)
        ..line(color: EdnaTheme.danger);
      final pause = paints
        ..rect(color: EdnaTheme.orange)
        ..rect(color: EdnaTheme.orange);
      final key = await show(false);
      expect(glyph, pause);
      expect(await show(true), isNot(key));
      expect(glyph, cross);
      expect(glyph, isNot(pause));
      expect(await show(false), key);
      expect(glyph, pause);
      expect(glyph, isNot(cross));
    },
  );
}
