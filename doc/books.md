# Books (Status & information > Books)

The books are data, not code: `assets/books/books.json`, read by
`lib/help/books.dart`. To add a book, add an entry there; a test checks
each entry (`test/help/books_test.dart`).

- **Fields:** `title`, `language` (of the title: decides the articles
  left out when sorting, e.g. "The" in English), `author`, `publisher`,
  `published` (ISO 8601 as precise as known: `2014`, `2014-05`,
  `2017-08-18`; never guessed), `pages`, `isbn`
  (ISBN-13 with hyphens, the check digit is tested), `asin` (the Amazon
  item id; for a printed book its ISBN-10), `cover` (an asset in
  `assets/books/` or `null`), `about` and `summary` (texts by language
  code, `en` required; `summary` may be `null`), `source` (where the facts
  were checked).
- **Search and order:** the page searches title, author and ISBN (with or
  without hyphens) and sorts by publication date, title (without a leading
  article) or author (by surname), either way round; ties by title.
- **Only real data:** facts from Open Library (<https://openlibrary.org>) or
  the publisher; a summary only where a description of the book was found,
  written in our words and without the ending.
- **Covers:** from the Covers API of Open Library
  (`https://covers.openlibrary.org/b/id/<id>-M.jpg`) or, where Open Library
  has none, from the publisher's own store; downloaded once, scaled to
  270 pixels high, converted to WebP (quality 85) and bundled, never
  fetched at run time. Not from Amazon:
  its product images may only be used through its Associates program. Credited in `assets/CREDITS.txt`.
- **Links:** `https://www.<store>/dp/<asin>`, the store chosen by the
  region setting of the device (`amazonStore`; no service is asked where
  the player is), `amazon.com` where a country has no store.
- **No affiliate links, ever.** Amazon's Associates Program Policies forbid
  them "on or in connection with any client-side software application"
  other than approved mobile apps
  (<https://affiliate-program.amazon.com/help/operating/policies>), and
  E.D.N.A. uses Frontier's imagery for non-commercial purposes only. Links
  carry no tag or other referral; a test checks it.
