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
  <https://github.com/EDCD/EDDN/tree/master/schemas>, with the general
  <https://github.com/EDCD/EDDN/blob/master/schemas/README-EDDN-schemas.md>;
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
`dockinggranted/1`, `dockingdenied/1`.

Only the instance in server mode sends (`ExternalAccess`).

## The rules, and where E.D.N.A. keeps them

### Name the software consistently
*Developers.md.* "You MUST set a unique, and self-consistent, value of
softwareName so that you can be easily identified should any issues be found
with the messages you send."

- `softwareName` is `E.D.N.A.`, `softwareVersion` the version of
  `pubspec.yaml` (`ednaVersion`) - `lib/eddn/eddn_upload.dart`.
- Every request carries `User-Agent: E.D.N.A./<version>`.

### Game version and build from the journal
*Developers.md.* `gameversion` MUST come from `Fileheader` or `LoadGame`;
`gamebuild` from their `build` field, else `""`.

- Taken from `Fileheader`/`LoadGame` (`EddnMessageBuilder`); messages are not
  sent while the game version is unknown.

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

- Debug builds send to `/test` (`EddnUpload.testSchemas`, default
  `kDebugMode`).
- Messages of a beta or of the legacy game are not sent at all.

### Follow the schemas
*Developers.md, schema READMEs.* Every message MUST validate against the
schema its `$schemaRef` names; the location is added (`StarSystem`,
`SystemAddress`, `StarPos`) where the journal event lacks it; markets only
marketable commodities; outfitting only the modules the README lists.

- Messages are built per schema (`EddnMessageBuilder`); events of another
  system than the tracked one, and messages missing their location, are
  dropped.

### Handle the answers
*Developers.md.* `400` - the message is wrong; `426 Upgrade Required` - the
schema version is outdated.

- `200` is taken; `429`, `5xx` and network errors are tried again with a
  pause of 30 s doubling to 15 min; every other status drops the message and
  is logged.

### Only with consent, only what is fresh
- Off until the player switches "Send data to EDDN" on; only events after
  that moment (`eddn.sendDataSince`) and of the last 5 minutes (`maxAge`) -
  what the replay of the journal at start brings is old news.
- The queue (500 messages at most) is kept over a restart.

## Known gaps

Found on 2026-12-09, not fixed yet:

1. **The field rules were written from memory** of the schema READMEs and
   are still to be checked against the repository (see `TASKS.md`).
2. **The age is checked only when a message is queued**: a message kept over
   a restart or a long pause can go out hours later.
3. **Commodities with neither stock nor demand are not filtered** as the
   commodity README asks.
4. **Profile and release builds made for testing** send to the live schemas;
   only debug builds use `/test`.
5. **`softwareVersion` can read `undefined`** when the build has no version
   name (`ednaVersion`).
6. **Every status other than `200`, `429` and `5xx` drops the message**,
   including `403`, `404` and redirects.
7. Not implemented yet: `fsssignaldiscovered`, `fcmaterials_journal`,
   `scanorganic`.

## Changing anything here

Before changing what E.D.N.A. sends to EDDN, read the documents above again -
especially the README of every schema touched - and keep this file up to date.
