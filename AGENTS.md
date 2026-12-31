# Instructions for Coding Agents

E.D.N.A. is written in Dart and uses the Flutter framework.

## Be nice

This rule comes first and overrides every other one.

- **Fit in.** E.D.N.A. is a guest in the Elite Dangerous ecosystem. It looks
  and talks like the game and works alongside the community's other tools
  (EDSM, Inara, EDDN, Spansh, I.N.T.R.A., the Fuel Rats, the Hull Seals). It
  does not try to replace them.
- **Credit others.** When something comes from another person or project
  (data, a service, an image, a font, an idea), name them in the app and in
  `assets/CREDITS.txt`, and link to them. Follow each service's rules, as
  written down in `doc/`: one file per API, community or group, listed in
  `doc/external-services.md`.
- **Show only real data.** Everything shown must come from the game (journal,
  status files, Companion API) or from a named third-party source. Do not
  invent achievements, ratings, statuses, readouts or other "flavour" data.
  An estimate must say that it is one and how it was made.
- **Don't nag.** No pop-ups asking for ratings, donations or sign-ups, no
  repeated warnings, no gamification. Tell the player something once, where
  they will look for it.
- **Don't bully.** Don't hammer other services: keep their rate limits, cache
  what you fetch, and back off when they ask. Upload only what the player
  allowed, and only for the commander whose key it is. Write about other
  players, groups and tools respectfully.

## Code

- Keep it small. Before adding code, look for something that already does
  the job, and remove code that is no longer used.
- User-facing text goes through `tr()`; add the German, French, Spanish and
  Italian translations in `lib/l10n/de/`, `fr/`, `es/` and `it/`, and in the
  `about` texts of the JSON assets. The game has no Italian localisation:
  Italian keeps the game's English terms.
- Only the server instance talks to external services (`ExternalAccess`);
  clients ask their server.
- Only `EdnaDatabase` and `EdnaDatabaseNative` (`lib/data/`) open SQLite
  databases. Stores get their connection from them, everything else goes
  through a store.
- Only `BookmarkStore` reads or writes `bookmarks.json`, and only the
  `BookmarksPart` of the session uses it. Pages and clients go through
  `BookmarkCommands`.
- What the player's own commander is and has comes from the journal and
  the Frontier Companion API. Ask no other site about it, unless it knows
  something neither of them tells (e.g. whose an API key is, or a profile
  picture).
- Run `flutter analyze` and `flutter test` before you finish.
