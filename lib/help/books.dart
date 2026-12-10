import 'dart:async' show unawaited;
import 'dart:convert' show jsonDecode;
import 'dart:ui' show PlatformDispatcher;

import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/l10n/texts.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart' show HudCutBorder;
import 'package:edna/widgets/hud_search.dart';
import 'package:edna/widgets/hud_section.dart' show HudSectionHeading;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

/// Where the books are kept: data, not code; see doc/books.md.
const booksAsset = 'assets/books/books.json';

/// A book set in the galaxy of Elite Dangerous, as [booksAsset] lists it.
final class EdnaBook {
  const EdnaBook({
    required this.name,
    required this.author,
    required this.publisher,
    required this.published,
    required this.isbn,
    required this.about,
    required this.asin,
    this.language = 'en',
    this.pages,
    this.cover,
    this.summary = const {},
  });

  final String name;
  final String author;
  final String publisher;

  /// When it came out, ISO 8601 as precise as known: `2014`, `2014-05` or
  /// `2017-08-18`. Sorts as text.
  final String published;

  /// The language of the title, which decides the articles left out when
  /// sorting by title.
  final String language;
  final int? pages;

  /// The ISBN-13, with hyphens.
  final String isbn;

  /// The asset of the cover, if there is one.
  final String? cover;

  /// What it is, by language code; `en` is always there.
  final Map<String, String> about;

  /// What happens in it, without the ending, by language code; empty if no
  /// description of it was found.
  final Map<String, String> summary;

  /// The id of the book at Amazon: for printed books the ISBN-10.
  final String asin;

  static EdnaBook? tryFromJson(final Object? j) {
    if (j is! Map ||
        j['title'] is! String ||
        j['author'] is! String ||
        j['publisher'] is! String ||
        j['published'] is! String ||
        !RegExp(
          r'^\d{4}(-\d{2}(-\d{2})?)?$',
        ).hasMatch(j['published'] as String) ||
        j['isbn'] is! String ||
        j['asin'] is! String) {
      return null;
    }
    final about = textsFromJson(j['about']);
    if (about['en'] == null) return null;
    return EdnaBook(
      name: j['title'] as String,
      author: j['author'] as String,
      publisher: j['publisher'] as String,
      published: j['published'] as String,
      language: j['language'] is String ? j['language'] as String : 'en',
      pages: j['pages'] is int ? j['pages'] as int : null,
      isbn: j['isbn'] as String,
      cover: j['cover'] is String ? j['cover'] as String : null,
      about: about,
      summary: textsFromJson(j['summary']),
      asin: j['asin'] as String,
    );
  }

  /// The books of [json], the text of [booksAsset].
  static List<EdnaBook> listFromJson(final String json) {
    final books = (jsonDecode(json) as Map)['books'];
    return [
      if (books is List)
        for (final b in books) ?EdnaBook.tryFromJson(b),
    ];
  }
}

/// How the books are put in order.
enum BookOrder {
  published,
  title,
  author;

  String get label => switch (this) {
    published => tr('By publication date'),
    title => tr('By title'),
    author => tr('By author'),
  };
}

/// The articles a title in a language does not sort by.
const _articles = {
  'en': ['the', 'a', 'an'],
  'de': ['der', 'die', 'das', 'ein', 'eine'],
  'fr': ['le', 'la', 'les', 'un', 'une'],
};

/// [text] as it sorts: lower case, letters and digits only, umlauts and
/// accents as their plain letters.
String _sortable(final String text) {
  const plain = {
    'ä': 'a',
    'ö': 'o',
    'ü': 'u',
    'ß': 'ss',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'í': 'i',
    'ó': 'o',
    'ô': 'o',
    'ú': 'u',
    'ñ': 'n',
    'ç': 'c',
  };
  final out = StringBuffer();
  for (final c in text.toLowerCase().split('')) {
    final p = plain[c] ?? c;
    if (RegExp(r'^[a-z0-9 ]+$').hasMatch(p)) out.write(p);
  }
  return out.toString().replaceAll(RegExp(' +'), ' ').trim();
}

/// The title of [book] as it sorts: without a leading article of its
/// language - "The Wheel" sorts under W.
String titleSortKey(final EdnaBook book) {
  final words = _sortable(book.name).split(' ');
  final articles = _articles[book.language] ?? const <String>[];
  if (words.length > 1 && articles.contains(words.first)) words.removeAt(0);
  return words.join(' ');
}

/// The author of [book] as it sorts: by surname, then the other names -
/// "Gavin Deas (Gavin G. Smith and Stephen Deas)" sorts as "deas gavin".
String authorSortKey(final EdnaBook book) {
  final names = _sortable(
    book.author.replaceAll(RegExp(r'\(.*\)'), ''),
  ).split(' ');
  return [names.last, ...names.take(names.length - 1)].join(' ');
}

/// [books] in [order]; ties by title. [descending] turns it around.
List<EdnaBook> sortBooks(
  final Iterable<EdnaBook> books,
  final BookOrder order, {
  final bool descending = false,
}) {
  int byTitle(final EdnaBook a, final EdnaBook b) =>
      titleSortKey(a).compareTo(titleSortKey(b));
  int compare(final EdnaBook a, final EdnaBook b) {
    final c = switch (order) {
      BookOrder.published => a.published.compareTo(b.published),
      BookOrder.title => 0,
      BookOrder.author => authorSortKey(a).compareTo(authorSortKey(b)),
    };
    return c != 0 ? c : byTitle(a, b);
  }

  final sorted = books.toList()..sort(compare);
  return descending ? sorted.reversed.toList() : sorted;
}

/// The books of [books] whose title, author or ISBN contains [query], any
/// case; an ISBN with or without hyphens.
Iterable<EdnaBook> searchBooks(
  final Iterable<EdnaBook> books,
  final String query,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return books;
  final digits = q.replaceAll(RegExp('[^0-9x]'), '');
  return books.where(
    (b) =>
        b.name.toLowerCase().contains(q) ||
        b.author.toLowerCase().contains(q) ||
        b.isbn.contains(q) ||
        (digits.length >= 3 &&
            (b.isbn.replaceAll('-', '').contains(digits) ||
                b.asin.toLowerCase().contains(digits))),
  );
}

/// The Amazon store of [country] (ISO 3166, e.g. `AT`), `amazon.com` for a
/// country without a store of its own.
String amazonStore(final String? country) => switch (country?.toUpperCase()) {
  'DE' || 'AT' || 'CH' || 'LI' || 'LU' => 'amazon.de',
  'GB' || 'IE' => 'amazon.co.uk',
  'FR' || 'BE' || 'MC' => 'amazon.fr',
  'IT' || 'SM' || 'VA' => 'amazon.it',
  'ES' || 'AD' => 'amazon.es',
  'NL' => 'amazon.nl',
  'SE' => 'amazon.se',
  'PL' => 'amazon.pl',
  'CA' => 'amazon.ca',
  'MX' => 'amazon.com.mx',
  'BR' => 'amazon.com.br',
  'JP' => 'amazon.co.jp',
  'IN' => 'amazon.in',
  'AU' => 'amazon.com.au',
  _ => 'amazon.com',
};

/// The page of [book] in the Amazon store of [country]: a plain link, never
/// an affiliate link (Amazon does not allow those in installed apps).
Uri amazonLink(final EdnaBook book, final String? country) =>
    Uri.https('www.${amazonStore(country)}', '/dp/${book.asin}');

/// The books of the galaxy, each with its cover, ISBN and what it is about;
/// searched and sorted as the player likes.
class BooksView extends StatefulWidget {
  const BooksView({super.key, this.books, this.country});

  /// The text of [booksAsset], for tests; else read from the asset.
  final Future<String>? books;

  /// The region whose Amazon store the books link to (ISO 3166); the
  /// region setting of the device if not given. Nothing is asked of any
  /// service to learn where the player is.
  final String? country;

  @override
  State<BooksView> createState() => _BooksViewState();
}

class _BooksViewState extends State<BooksView> {
  late final Future<List<EdnaBook>> _books =
      (widget.books ?? rootBundle.loadString(booksAsset)).then(
        EdnaBook.listFromJson,
      );
  final _query = TextEditingController();
  BookOrder _order = BookOrder.published;
  bool _descending = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Widget _controls() {
    final search = HudSearchField(
      key: const ValueKey('books-search'),
      controller: _query,
      hintText: tr('Search title, author or ISBN'),
      onChanged: (_) => setState(() {}),
    );
    final order = HudDropdown<BookOrder>(
      key: const ValueKey('books-order'),
      value: _order,
      items: BookOrder.values,
      labelOf: (final o) => o.label,
      icon: Icons.sort,
      onChanged: (final o) => setState(() => _order = o),
    );
    final direction = HudToolButton(
      key: const ValueKey('books-direction'),
      icon: _descending ? Icons.arrow_downward : Icons.arrow_upward,
      tooltip: switch ((_order, _descending)) {
        (BookOrder.published, false) => tr(
          'Oldest first - show the newest first',
        ),
        (BookOrder.published, true) => tr(
          'Newest first - show the oldest first',
        ),
        (_, false) => tr('A to Z - show Z to A'),
        (_, true) => tr('Z to A - show A to Z'),
      },
      onPressed: () => setState(() => _descending = !_descending),
    );
    return LayoutBuilder(
      builder: (final context, final constraints) => constraints.maxWidth < 480
          ? Column(
              spacing: HudSearch.gap,
              children: [
                search,
                Row(
                  spacing: HudSearch.gap,
                  children: [
                    Expanded(child: order),
                    direction,
                  ],
                ),
              ],
            )
          : Row(
              spacing: HudSearch.gap,
              children: [
                Expanded(child: search),
                SizedBox(width: 270, child: order),
                direction,
              ],
            ),
    );
  }

  @override
  Widget build(final BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: FutureBuilder<List<EdnaBook>>(
        future: _books,
        builder: (final context, final snapshot) {
          final books = sortBooks(
            searchBooks(snapshot.data ?? const <EdnaBook>[], _query.text),
            _order,
            descending: _descending,
          );
          final country =
              widget.country ?? PlatformDispatcher.instance.locale.countryCode;
          return ListView(
            key: const ValueKey('books-list'),
            padding: const EdgeInsets.all(16),
            children: [
              HudSectionHeading(
                icon: Icons.menu_book_outlined,
                title: tr('Books'),
                intro: tr(
                  'Novels set in the galaxy of Elite Dangerous. The links are '
                  'plain links to the shop: E.D.N.A. earns nothing from them.',
                ),
              ),
              _controls(),
              const SizedBox(height: 12),
              if (books.isEmpty && snapshot.hasData)
                Padding(
                  key: const ValueKey('books-none'),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(tr('No book matches the search.')),
                ),
              for (final b in books)
                _BookTile(book: b, link: amazonLink(b, country)),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  tr(
                    'Book data from Open Library (openlibrary.org); covers from '
                    'Open Library and the publishers.',
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _BookTile extends StatelessWidget {
  const _BookTile({required this.book, required this.link});

  final EdnaBook book;
  final Uri link;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    final text = Theme.of(context).textTheme;
    final small = TextStyle(fontSize: 12.5, color: EdnaTheme.label);
    final cover = book.cover;
    final summary = inAppLanguage(book.summary);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        key: ValueKey('book-${book.isbn}'),
        color: accent.withValues(alpha: 0.05),
        shape: HudCutBorder(
          cut: 8,
          side: BorderSide(color: accent.withValues(alpha: 0.3)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 72,
                child: cover == null
                    ? AspectRatio(
                        aspectRatio: 2 / 3,
                        child: ColoredBox(
                          color: accent.withValues(alpha: 0.1),
                          child: Icon(
                            Icons.menu_book_outlined,
                            color: accent.withValues(alpha: 0.6),
                          ),
                        ),
                      )
                    : Image.asset(
                        cover,
                        semanticLabel: tr('Cover of {title}', {
                          'title': book.name,
                        }),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: EdnaTheme.textHighEmphasis,
                      ),
                    ),
                    Text(
                      [
                        book.author,
                        book.publisher,
                        tr('published {date}', {'date': book.published}),
                        if (book.pages case final n?) tr('{n} pages', {'n': n}),
                      ].join(' · '),
                      style: small,
                    ),
                    SelectableText(
                      tr('ISBN {isbn}', {'isbn': book.isbn}),
                      style: small,
                    ),
                    const SizedBox(height: 6),
                    Text(inAppLanguage(book.about)!),
                    if (summary != null) ...[
                      const SizedBox(height: 6),
                      Text(summary, style: text.bodySmall),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: ValueKey('book-link-${book.isbn}'),
                        onPressed: () => unawaited(openLink(link)),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: Text(tr('At {shop}', {'shop': link.host})),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
