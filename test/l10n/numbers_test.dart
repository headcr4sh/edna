import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => TrLocale.language = null);

  test('numbers are written the way each language writes them', () {
    const expected = {
      'en': ('1,234,567', '1,234.5'),
      'de': ('1.234.567', '1.234,5'),
      'es': ('1.234.567', '1.234,5'),
      'it': ('1.234.567', '1.234,5'),
      'fr': ('1\u202f234\u202f567', '1\u202f234,5'),
    };
    expected.forEach((language, numbers) {
      TrLocale.language = language;
      expect(formatNumber(1234567), numbers.$1, reason: language);
      expect(formatDecimal(1234.5), numbers.$2, reason: language);
    });
  });
}
