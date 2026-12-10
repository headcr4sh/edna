# Podcasts (Links > Podcasts)

The podcasts are data, not code: `assets/podcasts/podcasts.json`, read by
`lib/help/podcasts.dart`. To add a podcast, add an entry there; a test
checks each entry (`test/help/podcasts_test.dart`).

- **Fields:** `name`; `language`, the language it is spoken in (ISO 639-1,
  shown on every podcast, named by `languageName`); `logo` (an asset in
  `assets/podcasts/` or `null`); `about` (texts by language code, `en`
  required); `website`, the podcast's own site, offered first; `links`,
  where else to listen (`"Apple Podcasts"`, `"Spotify"`, ...); `source`,
  where the description was taken from.
- **Logos:** from the podcast's own website or page, downloaded once and bundled,
  never fetched at run time; shown only to identify the podcast next to
  the link to it, credited in `assets/CREDITS.txt`. Should a podcast object,
  remove its logo.
- **Descriptions:** short, in our words, after the podcast's own "about"
  page.
- **Links:** plain links; the feeds are not read (Lave Radio's turns
  programs away).
- **Ended shows** stay listed, under "Ended podcasts" below the active
  ones, marked "Ended" with `ended`, the month of their last episode. A show without a website of its own (Algorab AM) links
  to its main channel instead.
