# EDDN (eddn.edcd.io)

E.D.N.A. shares what the player finds - systems, bodies, signals, markets,
outfitting, shipyards, plotted routes - with the
[Elite Dangerous Data Network](https://github.com/EDCD/EDDN) run by EDCD, if
the player switches it on. EDDN passes it on to Spansh, EDSM, Inara and the
rest of the community's tools. This file records the rules E.D.N.A. must keep
there, where they are written down, and where E.D.N.A. keeps them.

## Registration

None: EDDN takes messages from any software which keeps its rules and names
itself consistently (`softwareName`).

## Where the rules are written down

- **Developer documentation** -
  <https://github.com/EDCD/EDDN/blob/master/docs/Developers.md>: the header,
  test schemas, what must not be sent, status codes.
- **Schemas and their READMEs** -
  <https://github.com/EDCD/EDDN/tree/live/schemas> (the `live` branch is
  what the gateway runs; `master` and `develop` can be ahead), with the
  general
  <https://github.com/EDCD/EDDN/blob/live/schemas/README-EDDN-schemas.md>;
  every schema has a README listing the fields to remove and the filters to
  apply.
- **Live monitor** - <https://eddn.edcd.io/>: what is going through.

When the documents and this file disagree, the documents win: update this
file.

## What E.D.N.A. sends

`POST https://eddn.edcd.io:4430/upload/`, one message per request, to these
schemas (`lib/eddn/eddn_messages.dart`): `journal/1`, `commodity/3`,
`outfitting/2`, `shipyard/2`, `navroute/1`, `fssdiscoveryscan/1`,
`fssallbodiesfound/1`, `fssbodysignals/1`, `scanbarycentre/1`,
`navbeaconscan/1`, `codexentry/1`, `approachsettlement/1`,
`dockinggranted/1`, `dockingdenied/1`, `fsssignaldiscovered/1`,
`fcmaterials_journal/1`.

Only the instance in server mode sends (`ExternalAccess`).

## The rules, and where E.D.N.A. keeps them

### Name the software consistently
*Developers.md.* "You MUST set a unique, and self-consistent, value of
softwareName so that you can be easily identified should any issues be found
with the messages you send."

- `softwareName` is `E.D.N.A.`, `softwareVersion` the version of
  `pubspec.yaml` (`ednaVersion`) - `lib/eddn/eddn_upload.dart`. A build
  without a version says `0.0.0-unknown` and sends to the test schemas.
- The version must go up whenever what E.D.N.A. sends changes.
- Every request carries `User-Agent: E.D.N.A./<version>`.

### Game version and build from the journal
*Developers.md.* `gameversion` MUST come from `Fileheader` or `LoadGame`;
`gamebuild` from their `build` field, else `""`.

- Taken from `Fileheader`/`LoadGame` (`EddnMessageBuilder`); messages are not
  sent while the game version is unknown, nor while it is newer than the one
  E.D.N.A. was checked against (it may write personal fields E.D.N.A. does
  not know to remove); the settings say so.

### A sensible uploaderID, nothing else about the commander
*Developers.md.* Send a sensible `uploaderID` (the relay obfuscates it);
messages MUST NOT contain commander-specific data other than `uploaderID` and
the `horizons`/`odyssey` flags.

- `uploaderID` is a hash of the commander name, never the name itself
  (`EddnUpload.uploaderId`).
- `*_Localised` keys and the personal fields the schema READMEs list
  (`ActiveFine`, `CockpitBreach`, `BoostUsed`, `FuelLevel`, `FuelUsed`,
  `JumpDist`, `Latitude`, `Longitude`, `Wanted`, faction reputation and the
  like) are removed - `lib/eddn/eddn_messages.dart`.

### Test schemas while developing; no beta or legacy data on live schemas
*Developers.md.* Data of a non-live game (alpha, beta) MUST NOT go to the live
schemas; it may go to `<schema>/test`. Senders MUST use the `/test` schemas
whenever they test their EDDN code.

- Builds for testing send to `/test` (`EddnUpload.isTestBuild`): debug and
  profile builds, builds without a version, and builds made with
  `--dart-define=EDNA_EDDN_TEST=true`.
- Messages of a beta or of the legacy game are not sent at all.
- Nor those of an Operation or of CQC (`GameModeChange` of game 4.5 to
  `Operation` or `ProvingGrounds`): instances of their own, not the galaxy.
  The location is forgotten when the mode changes. EDDI does the same.

### Follow the schemas
*Developers.md, schema READMEs.* Every message MUST validate against the
schema its `$schemaRef` names; the location is added (`StarSystem`,
`SystemAddress`, `StarPos`) where the journal event lacks it; markets only
marketable commodities; outfitting only the modules the README lists.

- Messages are built per schema (`EddnMessageBuilder`). The rules of every
  schema were checked against the `live` READMEs on 2026-12-09:
  - commodity: `StationType`, `id`, `Producer`, `Rare` and `Category` are
    removed, non-marketable items skipped; `statusFlags` (`Producer`,
    `Consumer`, `Rare`) is added when there is one. No empty lists.
  - outfitting: only `Hpt_`, `Int_` and `_Armour_` modules, without
    `Int_PlanetApproachSuite`; outfitting and shipyard lists have no
    duplicates.
  - codexentry: `BodyName` and `BodyID` are removed. The README wants them
    only from `Status.json`, checked against the journal, which E.D.N.A.
    does not track.
  - fsssignaldiscovered: a run of `FSSSignalDiscovered` events goes out as
    one message when any other event ends it. A jump or location ending it
    names the system, because Odyssey writes the signals before the jump.
    Signals of another system are dropped, and so is a run containing a
    mission target. `event`, `SystemAddress`, `TimeRemaining` and the
    localised names are removed from each signal.
  - fcmaterials_journal: the content of `FCMaterials.json`, if its
    `MarketID` is the event's.

### Location only from the journal
*Developers.md, every schema README.* `StarPos` and the other location
augmentations come "from the last `FSDJump`, `CarrierJump`, or `Location`
event"; an event's `SystemAddress` and name MUST be cross-checked, and the
message dropped when they do not match. The READMEs name only the game's
own data as a source, so E.D.N.A. never uses EDSM or another service here.

- The builder knows the system the player is in. It also keeps a cache of
  systems whose name, address and position the journal gave: jumps,
  locations and the plotted route (`EddnMessageBuilder.known`).
- The cache covers a sphere of 1,000 ly (`cacheRadius`) around the player,
  plus the systems of the current route. On every jump, systems outside the
  sphere and not on the route are forgotten, so the cache stays small
  wherever the player goes.
- An event naming a system by address is completed from that system,
  whether it is the current one or a cached one. Address and name must both
  match. An event of a system that is not known is dropped: no data is
  better than a wrong position.

### Handle the answers
*Developers.md.* `400` - the message is wrong; `426 Upgrade Required` - the
schema version is outdated: these MUST NOT be retried. `413` - too large.
Retries wait a minute at least, and one bad message must not block the
others. Other statuses are not documented.

- `200` is taken.
- `400`, `413` and `426` drop the message (logged once per schema).
- `408`, `429`, `5xx` and network errors are tried again, after 1 min
  doubling to 15 min.
- Anything else (`403`, `404`, redirects, ...) says nothing about the
  message: it stays queued and EDDN is left alone for an hour
  (`EddnUpload.blockedPause`).

### Only with consent, only what is fresh
- Off until the player switches "Send data to EDDN" on; only events after
  that moment (`eddn.sendDataSince`) and of the last 5 minutes (`maxAge`) -
  what the replay of the journal at start brings is old news. A run of
  signals with replayed ones in it is not sent with the live event ending
  it either.
- The queue (500 messages at most) is kept over a restart. A message whose
  event is more than an hour old when its turn comes (`maxDelay`) is
  dropped, not sent. EDDN sets no limit itself; this is E.D.N.A.'s own
  choice, because what waited that long is old news. Switched off, the
  queue is emptied; a message being sent meanwhile is taken out of it by
  itself, never another in its place.

## Known gaps

The gaps found on 2026-12-09 were fixed the same day; see the rules above.
What remains:

1. **`scanorganic/1`** exists only on the `develop` branch of EDDN. The live
   gateway does not accept it yet, so E.D.N.A. does not send it.
2. **`codexentry/1` goes without a body**, until E.D.N.A. tracks the body of
   `Status.json` as the README describes.

## Changing anything here

Before changing what E.D.N.A. sends to EDDN, read the documents above again -
especially the README of every schema touched - and keep this file up to date.
