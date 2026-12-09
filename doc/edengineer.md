# EDEngineer

A tool of the community which tracks the materials of the engineers, by Max
(msarilar) and contributors: <https://github.com/msarilar/EDEngineer>.
E.D.N.A. ships some of its data; it fetches nothing from it at run time.

## EDEngineer's data in the Codex

From the files in `EDEngineer/Resources/Data` of the repository:

- `blueprints.json`: the engineering of suits and weapons on foot
  (modifications, and the upgrades of grades at Pioneer Supplies), what the
  technology brokers want for Guardian and human technology, and what the
  engineers want to be unlocked, as far as it is materials.
- `entryData.json`: where materials, data, goods carried on foot and the
  commodities of engineering are found, in which buildings and containers of
  settlements, and what goods sell for.
- `localization.json`: German names, shown in the Codex to players who read
  German (the wiki is still searched by the English name).

How E.D.N.A. uses it:

- **Licence:** MIT, Copyright (c) 2016 Max. E.D.N.A. credits it
  (`lib/help/third_party.dart`, `assets/CREDITS.txt`, the foot of the Codex
  and every page which shows it) and keeps the licence notice in the
  generated file.
- **Generated, not fetched:** `tool/update_edengineer.dart` turns a checkout
  of the repository into `lib/codex/edengineer_catalogue.dart` when a release
  is made; the commit and its date are written into the file and shown with
  the data (`edEngineerAsOf`).
- **Known flaws of the data:** `localization.json` is not valid JSON (quotes
  missing), so the script reads it line by line; `Manticore Opressor` is
  spelled `Manticore Oppressor`; things listed twice in `entryData.json` are
  merged.
- **Stale data:** the repository was last changed in March 2024. Every page
  says from when the data is and links to the wiki for the latest.
