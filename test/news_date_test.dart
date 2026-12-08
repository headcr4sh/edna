import 'package:edna/news/news_page.dart' show ingameDate, daysSinceLatest;
import 'package:edna/news/article.dart' show Article;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  _days();
  test('the game date is 1286 years ahead', () async {
    await initializeDateFormatting();
    expect(ingameDate(DateTime.utc(2026, 12, 8)), contains('3312'));
  });
}

void _days() {
  test('days since the newest article', () {
    final articles = [
      Article(title: 'a', date: '05 DEC 3312', content: ''),
      Article(title: 'b', date: '01 NOV 3312', content: ''),
    ];
    expect(daysSinceLatest(articles, DateTime.utc(2026, 12, 8)), 3);
  });
}
