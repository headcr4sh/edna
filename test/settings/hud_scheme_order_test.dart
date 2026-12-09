import 'package:edna/l10n/tr.dart';
import 'package:edna/settings/settings_page.dart'
    show hudSchemeName, hudSchemesInOrder;
import 'package:edna/theme/hud_colors.dart' show HudScheme;
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => TrLocale.language = 'en');

  test('the game first, then by name in the language of the app', () {
    expect(hudSchemesInOrder().map(hudSchemeName), [
      'As in the game',
      'Blue',
      'Brown',
      'Cyan',
      'Elite orange',
      'Green',
      'Magenta',
      'Purple',
      'White',
    ]);
    TrLocale.language = 'de';
    final german = hudSchemesInOrder();
    expect(german.first, HudScheme.game);
    expect(german.skip(1).map(hudSchemeName), [
      'Blau',
      'Braun',
      'Cyan',
      'Elite-Orange',
      'Grün',
      'Lila',
      'Magenta',
      'Weiß',
    ]);
    expect(german, hasLength(HudScheme.values.length));
  });
}
