# edtools.cc (RES Distances Calculator)

The [RES Distances Calculator](https://edtools.cc/res.php) of CMDR VicTic
lists systems with Resource Extraction Sites (RES) and Compromised Nav
Beacons: which kinds of RES are in each system, at which bodies, how far
those are from the arrival star, and notes on stations, repair and rearm.
The author enters it by hand; it says so, and that it is not complete.

On the system map, while the activity is mining, E.D.N.A. shows the RES
systems nearest to the player, with the kinds they choose, and the system they
are in first if it is listed.

What the player's own journal tells goes first. The RES signals of a system
(`FSSSignalDiscovered`, `$MULTIPLAYER_SCENARIO14/77/78/79_TITLE;` - regular,
Low, High and Hazardous, checked against journals) and,
once the player dropped into one (`SupercruiseDestinationDrop`), its ring
(the `SupercruiseExit` that follows, `BodyType` `PlanetaryRing`) are kept in
the `res` table of `galaxy.db` by the journal import on the instance which
reads the journal - also from journals written before, and in multicrew;
see [galaxy-scans.md](galaxy-scans.md) (`ResStore`, `ResSightingTracker`;
the name and place of a system come from its `system` row) - and sent to
its clients, never uploaded. In a system
the journal knows RES of, those replace the list's - the author's notes
stay - and systems the list lacks are added (`withSightings`); the page
marks them as told by the journal.

The links page (Help > Links, `lib/help/links.dart`) points players to the
calculator. This file records how E.D.N.A. uses it and the rules it keeps.

## Registration

None. The data is one public file.

## Where the rules are written down

- **About page** - <https://edtools.cc/res.php?a=about> (read 2026-12-17):
  "You can get the data for your own use as a JSON file", linked to
  `https://edtools.cc/res.json`. Errors in the data go to the author by
  Reddit message (u/cold-n-sour) or by e-mail, both given there.

No terms of use or licence are published (checked 2026-12-17). Should the
author publish rules or ask E.D.N.A. not to use the data, they win: update
this file, or remove the feature.

## What E.D.N.A. asks

Nothing. `res.json` no longer changes (its `Last-Modified` is
2023-09-05), so E.D.N.A. bundles it, unchanged, as `assets/mining/res.json`
(`edtoolsResAsset`, `lib/mining/edtools_res.dart`) and never downloads it.
Every instance, clients and browsers included, reads it from its own
bundle; the player's position never leaves the device.

Nothing is written to edtools.cc.

## Refreshing the bundled file

Should the file change after all, download it again
(`curl -o assets/mining/res.json https://edtools.cc/res.json`), set
`edtoolsResDate` to its new `Last-Modified`, the count in
`test/mining/edtools_res_test.dart` and the dates of its entry in
`assets/CREDITS.txt`.

## The rules E.D.N.A. keeps

- The file is bundled as it was published, not edited; systems with a
  Compromised Nav Beacon only are not shown in the list.
- The panel names CMDR VicTic and the calculator, says the list is entered
  by hand and not complete, gives the date of the file (`edtoolsResDate`)
  and links to the calculator. Bodies and notes are shown as entered, not
  reinterpreted; a distance in ls only where the file has one.
- Credited in `assets/CREDITS.txt`, under Help > Third-party
  (`lib/help/third_party.dart`) and on the links page.

## Known gaps

- `res.json` was last changed on 2023-09-05, while the calculator page is
  v1.6 of 2025-06-19. Whether the page has data the file lacks is not
  known.
- A signal tells the kind of RES, not its ring: only a drop into it does.

## Changing anything here

Before changing how E.D.N.A. uses the data of edtools.cc, read the About
page again and keep this file up to date.
