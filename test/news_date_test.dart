import 'package:edna/news/news_page.dart' show ingameDate;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  test('the game date is 1286 years ahead', () async {
    await initializeDateFormatting();
    expect(ingameDate(DateTime.utc(2026, 12, 8)), contains('3312'));
  });
}
