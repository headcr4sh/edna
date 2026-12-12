import 'dart:io' show File;

import 'package:edna/help/books.dart';
import 'package:edna/l10n/tr.dart' show translations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final json = File(booksAsset).readAsStringSync();
  final books = EdnaBook.listFromJson(json);

  test('every book of the asset is complete and checked', () {
    final raw = RegExp(r'"isbn"').allMatches(json).length;
    expect(books, hasLength(raw), reason: 'an entry could not be read');
    expect(books, isNotEmpty);
    for (final b in books) {
      if (b.cover case final cover?) {
        expect(File(cover).existsSync(), isTrue, reason: b.name);
      }
      for (final language in translations.keys) {
        expect(b.about[language], isNotNull, reason: '${b.name} $language');
        if (b.summary.isNotEmpty) {
          expect(b.summary[language], isNotNull, reason: '${b.name} $language');
        }
      }
      final digits = b.isbn.replaceAll('-', '');
      expect(digits, hasLength(13), reason: b.name);
      var sum = 0;
      for (var i = 0; i < 13; i++) {
        sum += int.parse(digits[i]) * (i.isEven ? 1 : 3);
      }
      expect(sum % 10, 0, reason: '${b.name}: check digit');
      // A printed book is sold by its ISBN-10, the same number.
      expect(b.asin, hasLength(10), reason: b.name);
      expect(b.asin.substring(0, 9), digits.substring(3, 12), reason: b.name);
    }
  });

  test('a book links to the store of the region, plainly', () {
    final book = books.first;
    expect(
      amazonLink(book, 'AT').toString(),
      'https://www.amazon.de/dp/${book.asin}',
    );
    expect(amazonLink(book, 'GB').host, 'www.amazon.co.uk');
    expect(amazonLink(book, null).host, 'www.amazon.com');
    expect(amazonLink(book, 'XX').host, 'www.amazon.com');
    // No referral of any kind, in the code or the data.
    for (final country in ['DE', 'GB', 'US', 'FR', 'JP']) {
      expect(amazonLink(book, country).query, isEmpty);
    }
    // Amazon's referral parameter; "tag" alone is a word, Italian "taglia".
    expect(json, isNot(contains(RegExp(r'[?&]tag='))));
  });

  EdnaBook book(
    String title,
    String author,
    String published, {
    String language = 'en',
  }) => EdnaBook(
    name: title,
    author: author,
    publisher: 'P',
    published: published,
    language: language,
    isbn: '978-0-00-000000-2',
    about: const {'en': 'x'},
    asin: '0000000000',
  );

  test('titles sort without their leading article, authors by surname', () {
    final wheel = book('The Wheel', 'John Harper', '2015');
    final apple = book('An Apple', 'Zoe Adams', '2016');
    final ball = book(
      'Ball',
      'Gavin Deas (Gavin G. Smith and Stephen Deas)',
      '2014-05',
    );
    final dino = book('Das Dino', 'Kate Russell', '2014', language: 'de');
    final theEnglish = book(
      'The Dino',
      'A. B. Carter',
      '2017-08-18',
      language: 'de',
    );
    final all = [wheel, apple, ball, dino, theEnglish];
    List<String> names(List<EdnaBook> b) => [for (final x in b) x.name];
    expect(names(sortBooks(all, BookOrder.title)), [
      'An Apple',
      'Ball',
      'Das Dino',
      'The Dino', // "The" is no article in German.
      'The Wheel',
    ]);
    expect(names(sortBooks(all, BookOrder.author)), [
      'An Apple', // Adams
      'The Dino', // Carter
      'Ball', // Deas
      'The Wheel', // Harper
      'Das Dino', // Russell
    ]);
    expect(names(sortBooks(all, BookOrder.published)), [
      'Das Dino', // 2014 before 2014-05
      'Ball',
      'The Wheel',
      'An Apple',
      'The Dino',
    ]);
    expect(
      names(sortBooks(all, BookOrder.published, descending: true)).first,
      'The Dino',
    );
  });

  test('the search finds title, author and ISBN, with or without hyphens', () {
    final premonition = books.last;
    expect(searchBooks(books, 'premonition'), [premonition]);
    expect(searchBooks(books, 'WAGAR').length, 2);
    expect(searchBooks(books, '978-0-9931396-7-3'), [premonition]);
    expect(searchBooks(books, '9780993139673'), [premonition]);
    expect(searchBooks(books, ''), hasLength(books.length));
    expect(searchBooks(books, 'no such book'), isEmpty);
  });

  testWidgets('the books show cover, ISBN, what they are about and a link', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BooksView(books: Future.value(json), country: 'DE'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final b = books.last;
    expect(find.byKey(ValueKey('book-${b.isbn}')), findsOneWidget);
    expect(find.text('ISBN ${b.isbn}'), findsOneWidget);
    expect(find.text(b.summary['en']!), findsOneWidget);
    expect(find.textContaining('E.D.N.A. earns nothing'), findsOneWidget);
    expect(find.text('At www.amazon.de'), findsNWidgets(books.length));
  });
}
