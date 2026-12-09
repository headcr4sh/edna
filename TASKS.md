# E.D.N.A. work plan: closing the gap to EDDI

This plan lists what E.D.N.A. lacks compared to
[EDDI](https://github.com/EDCD/EDDI), the Elite Dangerous companion for
Windows, and breaks that into tasks. Each task should fit one coding agent in
one session.

**Out of scope, at the user's request:** VoiceAttack and all speech output
(TTS, voice personalities, spoken responses, lexicons, Amazon Polly or Azure
voices). Where an EDDI feature exists mainly to feed speech, it is either
dropped with a one-line reason (see "Not planned") or replaced by something
visual (see T06 and T21).

**Done since this plan was written:**

- **Cargo** (`lib/cargo/`, `lib/status/cargo_page.dart`): the hold from
  `Cargo`/`Loadout` events and `Cargo.json`, plus selling prices in the
  current system from `Market.json` (live) and EDSM station markets (cached,
  at most 4 markets per system, fleet carriers skipped). The hold reaches
  clients as the `cargo` field of `GameStateMessage`. Tasks marked "depends on:
  Cargo (done)" can start.
- **API key checks** (`lib/commander_match.dart`, `lib/edsm/edsm_account.dart`,
  `lib/inara/inara.dart`): an EDSM API key setting (`edsm.apiKey`). Both the
  EDSM key and the Inara key are checked against the commander of the journal
  before anything is shared: EDSM via `api-commander-v1/get-credits`
  (`msgnum` 100 = match), Inara via an anonymous `getCommanderProfile` (the
  account's `commanderName`). A mismatch, or an Inara account without a
  commander name, holds all data back and warns the player in a snackbar and
  in the preferences. An Inara account without a commander name gets its own
  warning, asking the player to set the name at inara.cz. The check runs as
  soon as the journal names the commander, even with uploads switched off.
  Any new upload (T17, T18, T25) must check `EdsmAccount.mayShare` /
  `Inara.commanderMatch` first.
- **No key, no upload:** `EdnaAppSettings.edsmSendData` and `inaraSendData`
  read `false` while the matching API key is empty, and their switches in the
  preferences cannot be turned on without one. EDDN takes no key.
- **EDSM rate limits** (`lib/edsm/edsm_throttle.dart`): every request to
  edsm.net (system and galaxy maps, cargo prices, search, commander look-ups,
  key check, journal upload) goes through one `EdsmThrottle`:
  - at least 1 s between requests;
  - spread out once `X-Rate-Limit-Remaining` falls to 20;
  - after a 429, no requests at all until `Retry-After` or the reset; without
    either, a pause that doubles from 1 min up to 30 min;
  - a request that would have to wait longer than 15 s fails at once, and the
    caller falls back to its cache.

  Further cuts:
  - a failed key check is retried after 5 min at the earliest; before, it was
    retried on every journal event;
  - upload batches are at least 10 s apart, and nothing is sent during the
    backoff;
  - no look-ups for the systems the start replays of the journal passes.

  New EDSM code has to use `EdsmClient`.
- **I.N.T.R.A. bounty hunting** (`lib/intra/`,
  `lib/status/bounty_hunting_page.dart`): a "Bounty Hunting" page asking the
  I.N.T.R.A. API (`POST https://iniv.space/intra/api/`, version 1) for Shops
  (mission-giving factions) and Arenas (pirates at Compromised Nav Beacons and
  RES sites) around the player's position. Modes Shop & Arena / Shops /
  Arenas, a range of 25 to 200 ly or anywhere, and an optional "Compromised Nav
  Beacon" filter. The server fetches (`DataKind.intraSearch`, cached for an
  hour); clients ask the server. Not yet used: the Shop faction minima by
  allegiance, the Powerplay/owner/present-faction/population filters and the
  `cnb3` (Elite 3.8) data; a follow-up could expose them, and could hand the
  chosen Shop/Arena to the galaxy map or a route plotter (T12).
- **State sections (T01, done)** and the **mission monitor (T07, done)**, see
  those tasks.
- **Commander details in comms** (`lib/status/commander_details_page.dart`,
  `lib/chat/commander_info.dart`): tapping the head of a message (the
  commander who wrote it, or the one it was written to) opens their details:
  all EDSM ranks with progress, where they were last seen
  (`api-logs-v1/get-position`, `DataKind.edsmCommanderPosition`, cached 5
  minutes; system, station, time, distance from the player, ship, EDSM
  profile link to copy) with a jump to the galaxy map, and what they said in
  this session. Back returns to the chat as it was; "Show in comms" returns
  with the chat filtered to the commander. A button next to the chat search
  looks up any commander by name. The player's own EDSM key is only sent for
  the player's own commander, and only once it is confirmed theirs. Older
  servers do not know the position request; clients then show "does not
  share their position".
- **Wing** (`lib/wing/wing_model.dart`, `lib/status/wing_page.dart`):
  `WingJoin`/`WingAdd`/`WingInvite`/`WingLeave` and the wing channel are
  folded as before; names from the wing channel are now cleaned
  (`$cmdr_decorate:#name=...;`, `CMDR ...`). The `InWing` flag of the live
  Status.json corrects the journal: a wing joined before the log began shows
  up (marked "members unknown"), and a wing which ended without `WingLeave`
  goes away. The flag is ignored for 10 s after a wing event, because the two
  files are written separately. Each wing mate shows their EDSM combat, trade
  and exploration ranks, where they were last seen and how far that is, and
  when they last wrote in the wing channel. Tapping a mate, an invitee or a
  line of the wing channel opens the commander details. "Show in comms"
  there goes to the comms page filtered to them (`showMessagesInComms`). The
  ship status page has a wing line that leads to the wing page, and the app
  bar shows the number of wing mates and since when.
  **Limits:** the journal does not tell when another commander leaves, so
  they stay listed until the player leaves. EDSM only knows commanders who
  share their profile.
- **Clean start:** pages of the game are no longer shown before their state is
  known. `SessionStorage.isLoading` now lasts until the journal replay has
  been quiet for 500 ms (or ended in `Shutdown`), not until its first
  `Commander` event; no journal at all means no game. Until then the app shows
  a spinner (`_startingPage`); a client shows it until its server answered or
  failed, instead of "connection lost".
- **Crashed games:** a session ending without `Shutdown` (crash, kill) is
  over once the game process is gone (`/proc` on Linux, `tasklist` on
  Windows, `lib/player_journal/game_process.dart`) and Status.json is older
  than a minute - checked when the replay settles and every 15 s while the
  game runs. Otherwise the game counts as offline only once Status.json is
  older than `Status.staleAfter` (5 min, was 60 s): a game which freezes for
  a while is not taken for gone.
  `test/status/game_start_stop_test.dart` plays app-first, game-first,
  restart, crash and missing-directory orders with real log files.
- **Steam journal on Linux** (`lib/player_journal/steam_journal.dart`):
  without an override (setting or `EDNA_JOURNAL_DIR`/`ED_JOURNAL_DIR`), the
  journal is looked for in the Proton prefix of the Steam library that holds
  app 359320, per `libraryfolders.vdf` of native, Flatpak or Snap Steam (or an
  `appmanifest_359320.acf`); once per start, falling back to
  `~/.local/share/Steam`.
- **Operating system of devices:** servers announce `os` in their mDNS TXT
  record; pairing and the `deviceName` message carry it both ways, so older
  pairings learn it on the next connection (`lib/network/device_os.dart`,
  `PairedPeer.os`). The preferences show it for paired clients, paired
  servers and servers found in the network.

Sources: the EDDI README, the wiki (Monitors, Ship Monitor, Material Monitor,
Routing functions, events list) and the repository layout on the `develop`
branch (`*Monitor`, `*Responder`, `EddiSpanshService`, `NavigationService/QueryType.cs`,
`EDDNResponder/Schemas`). The E.D.N.A. inventory comes from reading `lib/`
as of commit `2d12bb6`, plus the uncommitted galaxy-map work.

---

## Summary: EDDI vs. E.D.N.A.

| Feature area | EDDI | E.D.N.A. today | Status |
|---|---|---|---|
| Journal tailing and event parsing | ~300 typed events | Robust tailing (crash recovery, malformed lines, both file-name formats); catalogue of 277 events (`journal_event_catalogue.dart`), about 55 dedicated records, the rest generic typed records; unknown names flagged | done (see T00) |
| Status.json monitor | All fields (fuel, pips, legal state, destination, lat/long, on-foot vitals) | Only `Flags`, `Flags2`, `GuiFocus` (`lib/player_journal/status.dart`) | partial |
| Commander (ranks, progress, statistics) | Yes, plus home system/station and reputation | All eight ranks with EDDI's names and progress, superpower reputation, credits/loan/wealth, ship, game mode, Powerplay, squadron, engineers, statistics by category (`lib/commander/`, `pilot_information_page.dart`) | present (no home system/station, female Empire titles, Frontier-API squadron details) |
| Ship monitor (loadout, modules, fleet, stored modules) | Yes, plus Coriolis export | Fleet list (type, name, ident, location, value) from CAPI; no loadouts or stored modules | partial (see T13) |
| Cargo monitor | Owned, stolen and mission cargo | Cargo page: hold, mission/stolen cargo, sell prices in the current system | present |
| Material monitor (ship materials, thresholds) | Yes, with min/desired/max levels | Only Odyssey backpack counts (`BackpackMaterials`) | partial |
| Odyssey ShipLocker and suits | Ship locker events | Backpack summary only | partial |
| Mission monitor | Missions, destinations, expiry | Missions page: by destination, countdown, reward, cargo/passengers/targets, wing, failed/complete/hand-in states, jump to the galaxy map (`lib/missions/`); feed entries | present |
| Crime and bounty monitor | Fines, bounties, factors search | Vouchers & Legal page: bounty vouchers, combat bonds, fines and bounties on you per faction, crimes of the session (`lib/crime/`) | present (no factors search, see T11) |
| Plotted route (NavRoute) | Route inspection | Route page (jumps left, distance, star classes, scoopable stars, warning before 3+ jumps without one) and the remaining route drawn on the galaxy map (`lib/galaxy_map/nav_route.dart`) | present |
| Route planning (neutron, carrier, galaxy plotter) | Via Spansh | None | missing |
| Nearest services (factors, material trader, tech broker, scoopable star) | Query types `nearest`, `facilitator`, `scoop`, `encoded`/`raw`/`manufactured`, `guardian`, `human` | EDSM sphere lookup of nearby systems only | missing |
| Bookmarks and points of interest | Yes (Navigation monitor, EDAstro) | None | missing |
| Star system and body data | EDSM plus Spansh | EDSM system, bodies, nearby systems; journal scans merged (`system_map/`, `galaxy_map/`) | present |
| Exploration value and exobiology | Body scanned/mapped events, organic scans | Bodies shown; no value, mapping or organic tracking | partial |
| Commodity market data | Market events, EDDN | Cargo sell prices from Market.json and EDSM markets; no full market view | partial |
| Fleet carrier monitor | Carrier state and events | Fleet & Carrier page from CAPI: system, tritium, balance, free space, docking access; journal carrier events refresh it | partial (no carrier cargo/orders, see T22) |
| Galnet | News monitor | Galnet page (`news/`) | present |
| Chat and comms | Message received/sent events | Chat page; commander details (EDSM ranks with progress, last known position, session messages) from any message or by name | present |
| Wing | Wing events | Wing page: members linked to EDSM ranks/position and commander details; Status.json `InWing` corrects the journal | present |
| Ship controls from another device | No (VoiceAttack instead) | Key bindings sent from clients (`input/`) | E.D.N.A. only |
| EDSM travel log upload | EDSM responder | Opt-in journal upload to the EDSM travel log, key checked first (`lib/edsm/edsm_journal_upload.dart`) | present |
| Inara sync | Many events | Ranks, statistics, FSD jump, dock, location (`inara/inara.dart`) | partial |
| EDDN uploads | ~17 schemas | Opt-in upload of 14 schemas: journal, commodity, outfitting, shipyard, navroute, FSS/codex/settlement/docking schemas (`lib/eddn/`) | present (no fsssignaldiscovered, fcmaterials, scanorganic) |
| Frontier Companion API | Profile, market, shipyard, fleet carrier | Profile (fleet, credits), market of the docked station, fleet carrier, community goals (`lib/frontier/capi*.dart`); no shipyard | present |
| Event feed and notifications | Via speech responder | Feed page and toasts on every device, per-device category settings (`lib/feed/`) | present (visual replacement) |
| Scripting responder (Cottle) | Yes | n/a | replaced by visual rules (T21) |
| Mining (prospector, refined) | Events | Mining page: last prospector in large type, highlighted materials per device, motherlode, tons refined per commodity and per hour, limpets; feed entry for motherlodes (`lib/mining/`) | present (no ring hotspots) |
| Community goals | Events | Joined goals from the journal on the Galnet page (tier progress, contribution, percentile, reward, time left; `lib/community/`); CAPI goals on the Fleet & Carrier page | present |
| Powerplay and factions (BGS) | Events | Pledge, merits of the session, Powerplay state of the current system, factions and conflicts (`lib/powerplay/`, `powerplay_page.dart`) | present |
| Colonisation | Events | Claim, beacon, construction sites with what they need, hold, trips and docked-market prices, kept between runs (`lib/colonisation/`, `colonisation_page.dart`) | present |
| Emergency services | No | Fuel Rats and Hull Seals with what the ship needs, logos cached for a day, IRC account preferences (`lib/emergency/`, `emergency_page.dart`) | E.D.N.A. only |
| Session earnings | No | Earnings page: credits per activity and per hour, expenses, latest payments, rebuy warning for unsold data (`lib/earnings/`) | E.D.N.A. only |
| VoiceAttack, TTS, personalities | Yes | Excluded | excluded |

---

## Conventions every task follows

- **Server is the only reader and the only one online.** Journal events and
  companion files are read only where the journal lives (server or standalone).
  Clients get state through `GameStateMessage` (`lib/network/protocol.dart`),
  which `WebsocketServer._currentGameState()` (`lib/network/websocket_server.dart`)
  builds and `SessionStorage.applyServerState()` applies. External APIs are
  called only via `ExternalAccess.require()`. Clients ask with
  `DataRequestMessage` / `DataKind` and the server answers through
  `RemoteData` (`lib/data/remote_data.dart`, `lib/data/direct_fetchers.dart`).
- **Two ways to carry state:**
  1. *Latest event wins* (e.g. `Loadout`, `Missions`): add the record to
     `SessionStorage._store` / `stateRecords`. It then reaches clients through
     the `journal` map automatically.
  2. *Folded state* (counts changed by many events, e.g. materials): write a
     tracker class like `WingTracker` or `SystemTracker` with `apply(event)`,
     `toJson()` and `tryFromJson()`, and register a `StateSection` with
     `StateSections.instance` (`lib/network/state_sections.dart`), as
     `SessionStorage` does for `missions`. Do not add new named fields to
     `GameStateMessage`; `wing`, `system`, `galaxy`, `cargo` and `cmdr` are
     older and stay for compatibility.
- **New journal events** get a record in `lib/player_journal/event_record/`
  and a `case` in `PlayerJournalEventRecord._createFromJson`. Add a test log
  under `test/player_journal/testdata/events/<Event>/` and a parse test.
- **New pages** must be registered in `_pages`, `_serverPages` and (if they
  need a running game) `_statusPages` in `lib/app.dart`, in the drawer of
  `lib/app.dart`, in `lib/web_client/web_app.dart`, and in `appBarText` /
  page titles in `lib/navigation.dart`. Framed blocks use `EdnaPanel`
  (`lib/widgets/edna_panel.dart`); numbers, credits and durations use
  `formatNumber` / `formatCredits` / `formatDuration`
  (`lib/l10n/numbers.dart`). To send the player to another page (for
  example the galaxy map on a system), use `pageRequest` /
  `showSystemOnGalaxyMap` in `lib/navigation.dart`.
- **Strings** go through `tr()` (`lib/l10n/tr.dart`). Every new string gets a
  German entry in the matching `lib/l10n/de/*.dart` map (add a new map to
  `de/all.dart` for a new area). Extend `test/l10n_german_test.dart` or add an
  equivalent check for the new page.
- **Tests** live under `test/` and mirror `lib/` (`test/<area>/..._test.dart`),
  plus widget tests under `test/ui/`. Every task needs parser tests,
  tracker/fold tests, a `GameStateMessage` encode/decode round-trip test for
  new sections (see `test/network/game_state_message_test.dart`), and at least
  one widget test.
- **Privacy:** nothing leaves the machine unless the player opts in. Every
  upload (Inara, EDSM, EDDN) has its own off-by-default setting in
  `EdnaAppSettings`, like `inara.sendData`. API keys never reach clients.

---

## Tasks

Ordered by value and dependency. "Depends on" lists hard prerequisites only.

### T00: Journal tailing and event parsing (done)

- **Done:** `LocalPlayerJournalEventRecordSource` replays the newest log,
  follows it, and moves on after `Shutdown`/`Continued` or when a newer log
  appears without them (crash). Malformed lines and non-UTF-8 bytes are
  skipped; partial lines wait for their newline. Both file-name formats are
  ordered by parsed time (`JournalLogFileName`). `FileTailer` polls, supports
  `lines`/`bytes` positioning, and no longer touches the file before
  streaming. `journalEventCatalogue` lists 277 events in 12 categories (EDDI
  `JournalMonitor` plus Frontier docs, legacy ones flagged). Catalogued events
  without a class become `PlayerJournalGenericEventRecord`; unknown names
  become `PlayerJournalUnknownEventRecord` (`isKnown == false`), logged once
  per name. Every record has safe getters (`string`, `integer`, `decimal`,
  `boolean`, `list`, `map`, `localised`). Dedicated records were added for
  LoadGame, Reputation, Promotion, Powerplay, SquadronStartup, Loadout,
  ShipyardSwap, Missions, Mission{Accepted,Completed,Failed,Abandoned},
  Bounty, CommitCrime, NavRoute, MarketBuy/Sell, MaterialCollected,
  Materials, FSDTarget, StartJump, SupercruiseEntry/Exit, ApproachBody,
  Touchdown, Liftoff, Died, Resurrect, Interdicted, HullDamage, ShieldState,
  FuelScoop, RefuelAll and Repair; Rank/Progress gained Soldier/Exobiologist.
- **Follow-up:** dedicated records for further events as features need them
  (Scan signals, Cargo, ShipLocker, Backpack, CarrierJumpRequest, PowerplayMerits,
  Colonisation*). Recheck the catalogue against each new game update.

### T01: Companion-file watcher and state-section plumbing (done)

- **Done:** `CompanionFiles`
  (`lib/player_journal/companion_files.dart`) reads the announced file when
  `Market`, `NavRoute`, `ModuleInfo`, `Outfitting`, `Shipyard`, `Backpack`,
  `ShipLocker`, `FCMaterials` or `Cargo` (without `Inventory`) arrives,
  retries while the file is older or half written (event-before-file race),
  never attaches a newer file to a replayed event, attaches the content as
  `record.companion` (`rawJson` unchanged) and exposes the latest content per
  file as a `ValueListenable`. `Status.json` is still watched by `JsonFile`.
  `CargoTracker` now takes `Cargo.json`/`Market.json` from `record.companion`
  instead of reading the files itself.
  `GameStateMessage.sections` carries blocks registered in
  `StateSections.instance` (`lib/network/state_sections.dart`): a name, a
  server-side `produce` and a client-side `apply`. The server puts
  `produceAll()` into every game state; `SessionStorage.applyServerState`
  hands them to `applyAll` (`null` for missing blocks, so an old server
  clears them). Blocks without data are left out; messages without
  `sections` still decode. The named fields (cargo, cmdr, ...) stay for
  compatibility. The first section is `missions`.
  **Size:** 20 missions (the game's maximum) are about 8.4 KB. A 300-jump
  NavRoute would be about 40 KB, estimated at ~130 bytes per jump (not
  measured with a real route). Both are well under the ~256 KB budget, so
  there are no deltas.
- **Follow-up:** new monitors should register a section instead of adding a
  field; moving the existing named fields into sections needs a protocol
  version bump and is not worth it alone.

- **Why:** Most monitors below read a companion file and push a new block of
  state to clients. Doing this once avoids copy-paste and a growing,
  hand-edited `GameStateMessage`.
- **Data source:** `NavRoute.json`, `ModulesInfo.json`, `Market.json`,
  `Outfitting.json`, `Shipyard.json`, `ShipLocker.json`, `Backpack.json`,
  `FCMaterials.json` in the journal directory. Each one is rewritten when
  its matching journal event (`NavRoute`, `ModuleInfo`, `Market`, ...)
  appears.
- **Where:** generalize `JsonFile` (`lib/player_journal/json_file.dart`) and
  how `PlayerJournal._attachStatusFile` attaches it into a
  `CompanionFiles` registry, keyed by file name and exposed as
  `ValueListenable`s. Reuse whatever the cargo work added for `Cargo.json` and
  `Market.json`; read that code first and fold it in rather than duplicating it.
  In `GameStateMessage`, add a generic `sections: Map<String, Object?>` that
  monitors register into (name, then a `toJson` producer and a client-side
  `applyJson`). Keep the existing named fields for compatibility.
- **Server/client:** files are only read where the journal is. Sections are
  broadcast with the game state. `_broadcastGameState` already skips unchanged
  messages. Measure message size with a large NavRoute (about 300 jumps) and
  a full Materials list. If a message exceeds ~256 KB, document the limit
  instead of adding deltas now.
- **Acceptance:** a test writes a companion file to a temp dir and observes the
  update. The event-before-file race is handled (the journal event can arrive
  before the file is flushed, so re-read on the event). A round-trip test
  covers a registered section. An old-format message still decodes.
- **Depends on:** Cargo (done) has landed.

### T02: Full Status.json telemetry (done)

- **Done:** `Status.extra` keeps the telemetry fields of `Status.json`
  (typed getters: `pips`, `fuelMain`, `legalState`, `destination`,
  `latitude`, `oxygen`, ...) and travels in the `status.extra` map of
  `GameStateMessage`; old servers/clients ignore or omit it. Widgets in
  `lib/status/telemetry_widgets.dart` are used on the ship controls page
  (telemetry panel), SRV page, on-foot page and as a destination line on the
  system map. Tests: `test/player_journal/status_telemetry_test.dart`.

- **Why:** The live numbers players glance at on a second screen: fuel,
  power distribution, legal state, cash, the current target, and on-foot
  vitals. They are cheap to add because Status.json is already watched.
- **Data source:** `Status.json` fields `Pips`, `FireGroup`, `Fuel.FuelMain`,
  `Fuel.FuelReservoir`, `Cargo`, `LegalState`, `Balance`, `Destination`
  (`System`, `Body`, `Name`), `Latitude`, `Longitude`, `Altitude`, `Heading`,
  `BodyName`, `PlanetRadius`, `Oxygen`, `Health`, `Temperature`,
  `SelectedWeapon`, `Gravity`.
- **Where:** `Status.fromJson` / `Status.fromServer` in
  `lib/player_journal/status.dart`. Extend the `status` block of
  `GameStateMessage` with an optional `extra` map, so older clients ignore it.
  Show it on `ship_controls_page.dart` (pips bar, fuel gauge, legal state
  badge), `srv_page.dart` and `on_foot_page.dart` (lat/long/heading,
  oxygen/health/temperature), and in a destination line on the system map.
- **Server/client:** all of it travels in the status block. No external access.
- **Acceptance:** parser tests with real Status.json samples for ship, SRV and
  on foot (add them to `test/player_journal/testdata/`). A protocol round-trip
  test. Widget tests check the pips and fuel display. German strings are added.
- **Depends on:** none.

### T03: Ship monitor: current ship and loadout (done)

- **Done:** `ShipTracker` (`lib/ship/ship_tracker.dart`) folds `Loadout`,
  `LoadGame`, `ShipyardSwap`, `SetUserShipName`, `HullDamage`, `Repair`,
  `RepairAll`, `AfmuRepairs` and `ModuleInfo` (power draw from the
  companion file) into a `ShipLoadout`; sent as the `ship` section.
  `LoadoutPanel` is the top block of the ship status page, grouped by slot
  class with health bars. Names: `lib/ship/module_names.dart` (core, common
  optional and weapon tables, fallback to the symbol; German via `tr`).
  Not done: `RefuelAll`/`Resupply` (fuel level is in Status.json, T02).
  Tests: `test/ship/ship_test.dart`.

- **Why:** EDDI's most-used monitor. It shows what ship you fly, its modules,
  module health (EDDI's "damage report"), rebuy cost, jump range and cargo and
  fuel capacity.
- **Data source:** journal `Loadout` (Ship, ShipID, ShipName, ShipIdent,
  HullValue, ModulesValue, HullHealth, Rebuy, MaxJumpRange, FuelCapacity,
  CargoCapacity, `Modules[]` with Slot, Item, Health, Power, Priority,
  Engineering), `LoadGame` (Ship, ShipName, Credits), `ShipyardSwap`,
  `ShipyardNew`, `SetUserShipName`, `ModuleInfo` with `ModulesInfo.json`
  (power draw/priority), `HullDamage`, `RepairAll`, `Repair`, `AfmuRepairs`,
  `RefuelAll`, `Resupply`.
- **Where:** new `lib/ship/ship_model.dart` (`ShipLoadout`, `ShipModule`) and
  `ShipTracker`. Add a `ship` section (T01). Replace or extend
  `lib/status/ship_status_page.dart`. It currently shows only location and
  backpack, so add a "Loadout" panel grouped by slot class (hardpoints,
  utility, core, optional) with a health bar per module. Translate symbols
  like `int_hyperdrive_size5_class5` into readable names with a small static
  table in `lib/ship/module_names.dart` (core modules first; unknown names fall
  back to the symbol). Add German names for the table.
- **Server/client:** loadout state is folded on the server and sent as a
  section.
- **Acceptance:** parse tests for `Loadout` including engineering blocks.
  Tracker tests for swap, rename and repair. A widget test of the loadout
  panel. German strings.
- **Depends on:** T01.

### T04: Ship materials monitor (raw, manufactured, encoded) (done)

- **Done:** `MaterialTracker` (`lib/materials/material_tracker.dart`) folds
  `Materials`, `MaterialCollected`, `MaterialDiscarded`, `MaterialTrade`,
  `EngineerCraft`, `Synthesis`, `TechnologyBroker`, `MissionCompleted`
  (`MaterialsReward`), `ScientificResearch` and `EngineerContribution`;
  the `shipMaterials` section carries the stacks. `MaterialsPage`
  (`lib/status/materials_page.dart`) has tabs, search and cap bars, in the
  vehicle section of the navigation. The new navigation section
  "Activities" now holds Mining and Hunting.
  **Limits:** the catalogue (`material_catalogue.dart`) has all 137 ship
  materials with grade and English name from EDCD's FDevIDs (checked
  2026-12-08); only the 28 raw ones have German names. Without a German name the journal's own
  (`Name_Localised`, in the language of the game) is shown; materials the
  catalogue does not know show no grade and no cap bar. The list sorts by
  grade, name or fill level, kept per device (`materials.sort`). Events
  without a category (crafting, synthesis) find it from the stacks held.

- **Why:** Engineering is a material grind. Seeing counts against grade caps
  on the phone is EDDI's material monitor without the speech.
- **Data source:** `Materials` (Raw/Manufactured/Encoded at login),
  `MaterialCollected`, `MaterialDiscarded`, `MaterialTrade`,
  `EngineerCraft` (Ingredients), `Synthesis` (Materials), `TechnologyBroker`
  (Materials), `MissionCompleted` (`MaterialsReward`), `ScientificResearch`,
  `EngineerContribution`. Grade caps: raw/manufactured/encoded G1 to G5 =
  300/250/200/150/100. Grade per material comes from a static table.
- **Where:** new `lib/materials/material_tracker.dart` (fold, like
  `WingTracker`) and `lib/materials/material_catalogue.dart` (symbol to
  category, grade, English name, German name). Add a page
  `lib/status/materials_page.dart` with tabs Raw/Manufactured/Encoded, sorted
  by grade, a cap bar per material, and a search field.
  `PlayerJournalEngineerCraftEventRecord` and `...SynthesisEventRecord`
  already exist; extend them to expose ingredients.
- **Server/client:** `materials` section (T01).
- **Acceptance:** fold tests replaying a journal with Materials, then
  collects, crafts and trades, checking the final counts. Cap clamping. A widget
  test. German names for the categories and the page.
- **Depends on:** T01.

### T05: Plotted route (NavRoute) (done)

- **Done:** `lib/galaxy_map/nav_route.dart` (`RouteStop`, `NavRoute`,
  `NavRouteTracker`): `NavRoute` plots from `NavRoute.json` (the companion
  file) or the event's own `Route`, `NavRouteClear` clears, `FSDJump`/
  `CarrierJump`/`Location` move the player along it (or off it). Scoopable =
  K, G, B, F, O, A, M and their giants. `route` section. Route page
  (`lib/status/route_page.dart`): destination, jumps and light years left,
  every stop with star class and a fuel badge, a warning when the next 3+
  jumps have no star to scoop at, tap a stop for the galaxy map. The galaxy
  map draws the remaining route dashed, scoopable stops green. Tests:
  `test/galaxy_map/nav_route_test.dart`. Not done: fuel-based warning (needs
  T02 fuel data).

- **Why:** Show the plotted route on the phone: jumps left, star classes,
  scoopable stars, and stretches without a scoopable star. EDDI calls this
  "route inspection".
- **Data source:** `NavRoute.json` (`Route[]` with StarSystem, SystemAddress,
  StarPos, StarClass), journal `NavRoute`, `NavRouteClear`, `FSDTarget`
  (`RemainingJumpsInRoute`), `StartJump` (StarClass), `FSDJump` (to advance).
- **Where:** new `lib/galaxy_map/nav_route.dart` (`NavRoute`, `NavRouteTracker`).
  Draw the remaining route as a polyline in `lib/status/galaxy_map_page.dart`
  (the uncommitted galaxy-map work is in this file, so coordinate). Add a
  "Route" list panel with each jump, star class, scoopable badge (KGBFOAM),
  distance, and a warning when the next N jumps have no scoopable star. Use
  T02 fuel data when present.
- **Server/client:** `route` section.
- **Acceptance:** tracker tests: plot, jump along, clear, re-plot. Scoopable
  classification tests. A widget test of the list. German strings.
- **Depends on:** T01. Fuel warning is better with T02, but not required.

### T06: Event feed and on-screen notifications (visual replacement for speech) (done)

- **Done:** `FeedTracker` (`lib/feed/feed_tracker.dart`) maps the whole
  catalogue below, plus `Loadout` (tank size for "fuel full"), the rising
  edges of the Status.json flags `IsInDanger`/`BeingInterdicted`/`LowFuel`,
  and missions with less than an hour left (checked once a minute, told once
  per mission), into `FeedEntry`s (`lib/feed/feed_model.dart`). Each entry
  has an id, time, kind, category, severity and args. There is no text in
  it: `feedText` (`lib/feed/feed_text.dart`) words it on each device in that
  device's language. `UnderAttack` and the heat events are told at most once
  per 30 s. The ring buffer holds 200 entries; the `feed` state section
  carries the newest 100 (ids keep counting across `clear`).
  `FeedPage` (`lib/status/feed_page.dart`) shows the entries newest first,
  with category chips. `FeedToasts` (`lib/feed/feed_toasts.dart`), wrapped
  around every page by `AdaptiveShell`, shows up to three toasts for entries
  above the highest id seen that are less than 2 minutes old: no toasts for
  the replay or for the feed a client gets on connecting. Danger toasts stay
  10 s, others 6 s; tapping a toast opens the feed. Per device and category:
  "toast" and "in feed" (`EdnaAppSettings.feedNoToast` / `feedHidden`, set
  from the feed page's tune button). The web client now initializes
  `EdnaAppSettings` for this. Tests: `test/feed/feed_test.dart`.
- **Open:** later monitors add their own kinds (T09 crime is in). Settings for
  thresholds (hull %, fuel) could follow.


- **Why:** EDDI's main output is spoken reactions to events. The visual
  equivalent is a readable feed of notable events plus a toast on every
  client. This also replaces the raw log for normal players.
- **Data source:** the journal stream on the server. First catalogue:
  `Interdicted`, `UnderAttack`, `HullDamage`, `ShieldState`, `HeatWarning`,
  `HeatDamage`, `CockpitBreached`, `Died`, `FuelScoop` (full),
  `Status.json` `IsInDanger`/`BeingInterdicted`/`LowFuel`, `DockingGranted`,
  `DockingDenied`, `DockingTimeout`, `MissionAccepted`/`Completed`/`Failed`,
  `Bounty`, `CommitCrime`, `Promotion`, `EngineerProgress`,
  `FSSAllBodiesFound`, `SAAScanComplete`, `ReceiveText` (direct only),
  `CarrierJumpRequest`, `CommunityGoal`. Each maps to a category, severity
  and a `tr()` text with arguments.
- **Where:** new `lib/feed/feed_model.dart` (`FeedEntry`: time, category,
  severity, text key and args, so clients translate in their own language),
  `lib/feed/feed_tracker.dart` (ring buffer of ~200 entries), and
  `lib/status/feed_page.dart`. Toast overlay in `lib/adaptive_shell.dart`.
  Settings per category ("show toast", "show in feed") in
  `settings_page.dart` / `EdnaAppSettings`. Settings are per device, since a
  phone and a desktop may want different toasts.
- **Server/client:** `feed` section carrying the latest entries. The client
  shows a toast for entries newer than the last one it saw. Severity
  "danger" uses `HudColors` red.
- **Acceptance:** mapping tests for every catalogue event. Ring-buffer tests.
  A test that a client in German renders German text from the same entry. A
  widget test for the toast. German strings.
- **Depends on:** T01. Later monitors add their own entries.

### T07: Mission monitor (done)

- **Done:** `MissionTracker` (`lib/missions/mission_tracker.dart`) folds
  `MissionAccepted` (origin from the last `Location`/`FSDJump`/`Docked`),
  `MissionRedirected` (new destination, "hand in"), `CargoDepot`
  (delivered/total), `Passengers`, `MissionFailed` (kept as failed),
  `MissionCompleted`/`MissionAbandoned` (removed), and `Missions` at login
  (drops missions it does not list, adds unknown ones with expiry =
  timestamp + `Expires`). Missions reach clients as the `missions` state
  section. `MissionsPage` groups by destination system, counts down on the
  client every second (red below one hour), shows reward, cargo, passengers
  (VIP/wanted), targets, a wing badge and failed/complete/hand-in/expired
  states. Each destination opens on the galaxy map (`showSystemOnGalaxyMap`:
  `pageRequest` plus `galaxyMapFocus` in `lib/navigation.dart`; unknown
  systems are asked at EDSM, else left in the search). Tests:
  `test/missions/missions_test.dart`.
- **Feed (T06):** accepted, completed, failed, redirected, and "expires in
  under an hour" are feed entries.
  Mission names from the `Missions` event are only made readable from the
  internal name (`Mission_Delivery_name` becomes "Delivery") until the
  journal replays the `MissionAccepted`.


- **Why:** Players juggle up to 20 missions. Seeing destinations, rewards
  and time left on a second screen is a big win, and EDDI shows exactly this.
- **Data source:** `Missions` (Active/Failed/Complete at login),
  `MissionAccepted` (Name, LocalisedName, Faction, DestinationSystem,
  DestinationStation, Expiry, Reward, Commodity, Count, Passenger*, Wing,
  Influence, Reputation), `MissionCompleted`, `MissionFailed`,
  `MissionAbandoned`, `MissionRedirected`, `CargoDepot`, `Passengers`.
  Expiry is computed against the journal timestamp.
- **Where:** new `lib/missions/mission_model.dart` and `mission_tracker.dart`.
  Add `lib/status/missions_page.dart` with a list grouped by destination
  system, countdown, reward, and cargo/passenger requirement. Tapping a
  destination opens it on the galaxy map (`SystemLookup` /
  `galaxy_map_page.dart`). Feed entries (T06) for "expires in < 1 h" and
  redirects.
- **Server/client:** `missions` section. The countdown is computed on the
  client from the expiry timestamp.
- **Acceptance:** fold tests: accept, redirect, complete, fail, abandon, and
  re-login with `Missions` pruning stale ones. Countdown formatting tests. A
  widget test. German strings.
- **Depends on:** T01. T06 is optional for the warnings.

### T08: Odyssey ship locker and backpack detail (done)

- **Done:** `LockerTracker` (`lib/materials/locker_tracker.dart`) takes the
  content of `ShipLocker.json` / `Backpack.json` (companion of the
  `ShipLocker` / `Backpack` events) and folds `BackpackChange`,
  `CollectItems`, `DropItems`, `UseConsumable`, `TransferMicroResources`,
  `TradeMicroResources`, `BuyMicroResources` and `SellMicroResources`; sent
  as the `locker` section. `LockerPage` (vehicle section of the navigation)
  has tabs for locker and backpack, grouped by kind, with search. Not done:
  `UpgradeSuit`/`UpgradeWeapon` (the next `ShipLocker` event corrects the
  counts). Item names are the game's `Name_Localised` where given, else the
  journal name made readable. Tests: `test/materials/locker_test.dart`.

- **Why:** The backpack panel only shows category counts today. On-foot
  players need item-level lists (components, goods, data, consumables) for
  engineering suits and weapons.
- **Data source:** `ShipLocker.json` and journal `ShipLocker`
  (Items/Components/Consumables/Data), `Backpack.json` and journal `Backpack`,
  `BackpackChange` (Added/Removed), `CollectItems`, `DropItems`,
  `UseConsumable`, `TransferMicroResources`, `TradeMicroResources`,
  `BuyMicroResources`, `SellMicroResources`, `UpgradeSuit`, `UpgradeWeapon`.
- **Where:** extend the existing `PlayerJournalBackpack*EventRecord`s.
  New `lib/materials/locker_tracker.dart`. Add a tab to the materials page
  (T04), or extend `ship_status_page.dart`'s "Ship & Backpack Inventory"
  panel.
- **Server/client:** `locker` section.
- **Acceptance:** fold tests with `BackpackChange` sequences. Parse tests on a
  sample `ShipLocker.json`. A widget test. German strings.
- **Depends on:** T01. T04 if it shares the page.

### T09: Crime and bounty monitor (done)

- **Done:** `CrimeTracker` (`lib/crime/crime_tracker.dart`) folds `Bounty`
  (each of `Rewards[]`, or the single `Faction`/`Reward` of a skimmer),
  `FactionKillBond`/`CapShipBond` (combat bonds per awarding faction),
  `RedeemVoucher` (per faction via `Factions[]` or `Faction`, partial amounts;
  without a faction, all of that type), `Died` (unredeemed vouchers and bonds
  are lost; fines and bounties stay), `CommitCrime` (fine or bounty per
  faction, plus the last 50 crimes), `PayFines`/`PayBounties` (one faction or
  `AllFines`) and `PayLegacyFines`. Faction symbols (`$faction_Empire;`) are
  shown by name. It reaches clients as the `crime` state section. The new
  "Vouchers & Legal" page (`lib/status/crime_page.dart`) shows bounty
  vouchers, combat bonds, fines and bounties on you, per faction with totals,
  plus the crimes of the session in words (`crimeName`). Feed entries: crime
  committed (T06), vouchers redeemed, fines and bounties paid. Tests:
  `test/crime/crime_test.dart`.
- **Open:** the legal-state badge needs Status.json `LegalState` (T02).
  Vouchers from before the newest log are unknown, because nothing is
  persisted across sessions. Persisting the sheet on the server would fix
  that.


- **Why:** Players need to know which bounty vouchers are unredeemed (and
  worth how much, per faction) and which fines or bounties they carry before
  docking. EDDI's crime monitor does this.
- **Data source:** `Bounty` (Rewards[] per faction, TotalReward),
  `FactionKillBond`, `RedeemVoucher` (Type, Factions), `CapShipBond`,
  `CommitCrime` (CrimeType, Faction, Fine, Bounty), `PayFines`,
  `PayBounties`, `PayLegacyFines`, `Died` (vouchers lost), `Resurrect`,
  Status.json `LegalState` (T02).
- **Where:** new `lib/crime/crime_tracker.dart` (per faction: unredeemed
  bounties, combat bonds, fines, bounties on you). Add a "Vouchers & Legal"
  panel on `pilot_information_page.dart`, or a new page. Feed entries (T06)
  for crimes committed.
- **Server/client:** `crime` section.
- **Acceptance:** fold tests including death wiping unredeemed vouchers and
  partial redemption per faction. A widget test. German strings.
- **Depends on:** T01. T02 for the legal state badge.

### T10: Spansh data provider on the server (done)

- **Done:** `DataKind.spanshStations`, `spanshSystems` and `spanshRoute`;
  `DirectFetchers` posts station and system searches (JSON) and runs route
  jobs (form POST to `/api/route` neutron, `/api/generic/route` galaxy,
  `/api/fleetcarrier/route` carrier, then polls `/api/results/{job}` until
  `result` appears, with a timeout). The answers are cached by `RemoteData`
  (TTL 30 min / 1 day / 6 hours); no new table was needed. Only servers call
  Spansh (`ExternalAccess.require('Spansh')`).
  **Checked against the live API on 2026-12-08:** station search and system
  search (`filters`, `sort`, `size`, `page`, `reference_system`; the answer
  has `count`, `reference`, `results`), the neutron job (`from`, `to`,
  `range`, `efficiency`; the result has `every_jump`) and the carrier job
  (`source`, `destinations`, `capacity_used`, `calculate_starting_fuel`).
  The galaxy plotter answered "ship details are invalid" without ship
  fields; its form fields (`source`, `destination`, ship mass, tank and
  boost values) are still unchecked - verify them in T12.
  Tests: `test/spansh/spansh_test.dart`.

- **Why:** EDSM lacks station services, market and route plotting at the
  level players expect. EDDI uses Spansh for station and system queries and
  route plotting (`EddiSpanshService`: `GalaxyPlotter`, `CarrierRouter`,
  `SpanshQuickStation`, `SpanshTypeAhead`). This task adds the plumbing only.
- **Data source:** Spansh API (unofficial and undocumented; verify each before
  use): station search `POST https://spansh.co.uk/api/stations/search`,
  system search `POST https://spansh.co.uk/api/systems/search`, route jobs
  `POST https://spansh.co.uk/api/route` (neutron), `.../api/generic/route`
  (galaxy plotter), `.../api/fleetcarrier/route`, polled via
  `GET https://spansh.co.uk/api/results/{job}`.
- **Where:** add `DataKind.spanshStations`, `spanshSystems`, `spanshRoute`
  to `lib/network/protocol.dart`. Add fetchers in `DirectFetchers` (POST
  support, a `User-Agent` without personal data, polling with timeout).
  TTL in `dataTtl`. Cache via `ResponseCache` (new table) like `EdsmCache`.
- **Server/client:** only the server talks to Spansh (`ExternalAccess.require
  ('Spansh')`). Clients use `DataRequestMessage`.
- **Acceptance:** fetcher tests with a fake `http.Client` (see how
  `test/frontier/fake_frontier.dart` fakes HTTP). A test that a client
  instance throws `ExternalAccessDenied`. A protocol test for the new kinds.
- **Depends on:** none.

### T11: Nearest services finder (done)

- **Done:** `lib/galaxy_map/service_search.dart` builds the Spansh request
  for nearest station, Interstellar Factors, material traders (raw,
  manufactured, encoded), technology brokers (human, guardian), large pad
  and scoopable main star (systems search), limited to 10,000 Ls from the
  star, and parses and sorts the answer. `service_search_sheet.dart` is the
  "Find nearest…" sheet (button on the galaxy map; a result opens its
  system on the map) and the crime page offers "Nearest Interstellar
  Factors" while fines or bounties are carried. Filter names were checked
  against live Spansh answers (2026-12-08); the star subtypes other than K
  and G are from memory. Recorded answers are in `test/spansh/testdata/`.
  Not done: results are not drawn on the map, only the chosen system is
  shown. Tests: `test/spansh/service_search_test.dart`.

- **Why:** "Where is the nearest Interstellar Factors / material trader /
  technology broker / scoopable star / station with a large pad?" comes up
  constantly. EDDI's query types cover `nearest`, `facilitator`, `encoded`,
  `manufactured`, `raw`, `guardian`, `human`, `scoop`.
- **Data source:** T10 station search, filtered by service (Interstellar
  Factors Contact, Material Trader + type, Technology Broker + type, pad size,
  distance to arrival < 10,000 Ls as EDDI does), with the reference system
  taken from `SessionStorage` location. Scoopable star from EDSM
  `sphere-systems` (already in `edsm_api.dart`) plus `showPrimaryStar`.
- **Where:** new `lib/galaxy_map/service_search.dart` and a "Find nearest…"
  sheet on `galaxy_map_page.dart` that lists results and highlights them on
  the map. A crime monitor shortcut (T09): "nearest factors" when fines or
  bounties are carried.
- **Server/client:** works the same on clients via data requests.
- **Acceptance:** filter and sort tests on recorded Spansh responses (store
  them as test data). A widget test. German service names.
- **Depends on:** T10.

### T12: Route plotter (neutron and galaxy plotter) with waypoint copy (done, neutron only)

- **Done:** `PlannedRoute` / `PlannedRouteTracker`
  (`lib/galaxy_map/planned_route.dart`) hold a neutron route plotted at
  Spansh and move along it with `FSDJump`/`CarrierJump`/`Location`: a jump
  to a waypoint ahead moves on (also past skipped ones), a jump back moves
  back, any other system marks a deviation. The plan lives on the server
  (`SessionStorage.handlePlanner`) and reaches clients as the `plannedRoute`
  section. Clients send `PlannerRequestMessage` (`plot`, `clear`,
  `copyNext`; routed by `PlannerCommands`) - the server puts the next
  waypoint on its own clipboard. The panel is on the Route page
  (`lib/status/planner_panel.dart`): destination, range (default: the
  ship's `MaxJumpRange`), efficiency, waypoint list. The neutron job form
  (`from`, `to`, `range`, `efficiency`) and its answer (`system_jumps`) were
  checked against the live API on 2026-12-08; a recorded answer is in
  `test/spansh/testdata/neutron_route.json`.
- **Not done:** the galaxy plotter. Spansh answered "ship details are
  invalid" to every combination of the form fields I tried (form and JSON);
  its fields remain unknown, so the data kind is there but no UI. Tests:
  `test/spansh/planner_test.dart`.

- **Why:** Long trips need a Spansh neutron or galaxy-plotter route, and the
  next waypoint needs to get into the game. EDDI plots and copies the next
  system to the clipboard.
- **Data source:** T10 route kinds, jump range from `Loadout.MaxJumpRange`
  (T03), current system. `FSDJump` advances the route.
- **Where:** new `lib/galaxy_map/planned_route.dart` (route plus progress
  tracker). UI on `galaxy_map_page.dart`: destination search (reuse
  `system_lookup.dart`), efficiency and range fields, and a list of waypoints.
  "Copy next waypoint" copies it on the server desktop: add a new client
  request message (like `KeyPressMessage`) so a phone can put the name on the
  game PC's clipboard (`Clipboard.setData` on the server). Copying on the phone
  itself is useless.
- **Server/client:** the plan is kept on the server, which advances it on
  jumps. A `plannedRoute` section goes to clients. The clipboard action is
  executed only on the server.
- **Acceptance:** progress tests (jump to waypoint, skip a waypoint, deviate).
  A protocol test for the new message. Widget test. German strings.
- **Depends on:** T10, T03. T05 is useful for showing both routes.

### T13: Fleet, stored ships and stored modules (done)

- **Why:** "Where did I leave my Anaconda, and what's stored where?" EDDI's
  ship monitor lists the whole fleet.
- **Data source:** `StoredShips` (ShipsHere/ShipsRemote with StarSystem,
  Value, Hot, InTransit), `StoredModules`, `ShipyardTransfer`,
  `ShipyardSell`, `ShipyardBuy`, `SellShipOnRebuy`, `FetchRemoteModule`,
  `ModuleStore`, `ModuleRetrieve`, `ModuleSellRemote`, `MassModuleStore`.
  Optionally Frontier CAPI `/profile` (T20) for ships the journal has not
  described.
- **Where:** `lib/ship/fleet_tracker.dart`, plus a "Fleet" tab on the ship
  page (T03) with distance from the current system (coordinates via EDSM
  search cache) and transfer ETA.
- **Server/client:** `fleet` section.
- **Acceptance:** fold tests. A widget test. German strings.
- **Depends on:** T03.
- **Done:** `lib/fleet/fleet_tracker.dart` (`StoredShips`, `StoredModules`,
  `ShipyardSell`, `SellShipOnRebuy`, `ShipyardTransfer`), `fleet` section,
  "Stored ships" and "Stored modules" panels on the Fleet page, transfer
  time shown. Tests: `test/fleet/fleet_test.dart`. Not done: distance from
  the current system, transfer ETA countdown, `FetchRemoteModule` and
  `ModuleStore`/`ModuleRetrieve` single-module updates (the next
  `StoredModules` replaces the list). Tracker state is empty after a restart
  until the journal holds a `StoredShips` event again. The journal field
  names are from memory of the journal manual; no sample was available.

### T14: Station outfitting and shipyard view (done)

- **Why:** At a station, check whether it sells the module or ship you want
  and what it costs, from the phone. EDDI also reports cheaper module swaps.
- **Data source:** `Outfitting.json` / `Outfitting` event,
  `Shipyard.json` / `Shipyard` event.
- **Where:** `lib/station/outfitting.dart`, `lib/station/shipyard.dart`. Add
  a "Station" page (or a tab next to the market of the cargo work) visible
  while docked, with search and a marker for modules matching the current
  loadout's slots (T03). Reuse the module-name table from T03.
- **Server/client:** `station` section (only while docked; clear on
  `Undocked`).
- **Acceptance:** parse tests with samples. A widget test. German strings.
- **Depends on:** T01, T03.
- **Done:** `lib/station/station_services.dart` (`Outfitting`/`Shipyard` with
  the companion files, cleared on `Undocked`, `FSDJump`, `Location` while
  not docked), `station` section, Station page in the Nav section with
  search. Tests: `test/station/station_test.dart`. Not done: marking modules
  that fit the current loadout, cheaper-swap hints. Could not verify: the
  field names of `Outfitting.json` and `Shipyard.json` are from memory of the
  journal manual; no sample was at hand.

### T15: Full market view and best nearby sell price (done)

- **Why:** This builds on the cargo display. It shows the whole market of the
  docked station, and for cargo on board, where nearby it sells best.
- **Data source:** `Market.json` (Items[] with BuyPrice, SellPrice,
  MeanPrice, Stock, Demand, Category), Spansh station search with a market
  filter (T10), or EDSM `GET https://www.edsm.net/api-system-v1/stations/market?marketId=`.
- **Where:** extend whatever page and model the cargo work adds. Add a
  "Nearby" column per cargo line.
- **Server/client:** market data goes via the section the cargo work defines.
  Nearby prices go via data requests.
- **Acceptance:** sorting and filtering tests. Tests on recorded responses.
  A widget test. German category names.
- **Depends on:** Cargo (done), T10.
- **Done:** the `Market` event (with `Market.json`) fills `StationServices.market`
  (`lib/station/station_services.dart`); the Station page shows it with
  search (name or category) and sorting (name, sells for, costs, versus the
  mean price). `lib/cargo/nearby_prices.dart` asks Spansh's station search
  with a market filter where a commodity sells best; the Cargo page has a
  "Best price nearby" button per commodity (on demand, cached 30 min by the
  server). Fleet carriers are left out. Tests: `test/station/market_test.dart`,
  recorded answer `test/spansh/testdata/commodity_sell.json`. Not done:
  buy-side "cheapest nearby", EDSM as a second source. Limitation: the
  commodity name is sent as the game localises it, so a game in another
  language than English may find nothing.

### T16: Exploration tracker: scan values, mapping, signals, exobiology (done)

- **Why:** Explorers want to know what a system is worth, which bodies are
  worth mapping, and how much unsold data they carry. Exobiologists want
  sample progress and the required colony distance. EDDI has body
  scanned/mapped, surface signals and organic scan events.
- **Data source:** `Scan` (already parsed), `SAAScanComplete` (mapped,
  efficiency target), `FSSBodySignals` and `SAASignalsFound` (Biological,
  Geological counts, Genuses), `ScanOrganic` (ScanType Log/Sample/Analyse,
  Genus, Species), `SellExplorationData`, `MultiSellExplorationData`,
  `SellOrganicData`, `Died`. Values from the community formula
  (base k-values per body type, terraformable bonus, first-discovered and
  first-mapped multipliers). Genus minimum distances and Vista Genomics values
  come from static tables.
- **Where:** extend `SystemTracker` / `SystemBody` (`lib/system_map/`) with
  `mapped`, `signals`, and an `estimatedValue` in
  `lib/system_map/body_value.dart`. Show them on `system_map_page.dart`
  (value badge, "worth mapping" marker, signal icons). Add
  `lib/exploration/carto_tracker.dart` for unsold data since the last sale
  (shown on the system map header) and an organic-scan progress panel.
- **Server/client:** extends the existing `system` section and adds an
  `exploration` section.
- **Acceptance:** value formula tests against known published values (with
  a tolerance). Fold tests for selling and death. A widget test. German
  strings.
- **Depends on:** T01. T02 lat/long for organic sample distance.
- **Done:** `lib/system_map/body_value.dart` (estimated scan and mapping
  values), `lib/exploration/exploration_tracker.dart` (unsold scans and
  mappings, sold on `SellExplorationData`/`MultiSellExplorationData`, lost on
  `Died`; organic log/sample/analyse progress with genus minimum distances),
  `exploration` section, value text per body and a header with the system
  worth, unsold data and sample progress on the system map. Tests:
  `test/exploration/exploration_test.dart`.
- **Could not verify:** the base values of the value formula and the genus
  distances are from memory of community tables, not checked against the
  game; the test only demands a plausible range (about 280k for a one earth
  mass Earth-like world). Not done: surface signal icons (`FSSBodySignals`,
  `SAASignalsFound`), species values (Vista Genomics), live distance from the
  last sample (needs the position from `Status.json`).

### T17: EDSM journal upload (opt-in) (done)

- **Done:** `EdsmJournalUpload` (`lib/edsm/edsm_journal_upload.dart`), started
  by the server next to `EdsmAccount`. It is opt-in with "Send Journal to EDSM" in
  the EDSM preferences (`edsm.sendData`, off by default; switching it on
  stores `edsm.sendDataSince`, and older events are never sent; switching it
  off drops the queue). No events of a beta (`gameversion` contains "beta").
  Sending only happens with `EdsmAccount.apiKeyFor(commander)`, so only
  once EDSM confirmed the key. A key of another commander (or none) drops
  the queue, and a `203` from the journal API does the same and makes the
  account check again. Each event gets `_systemAddress`, `_systemName`,
  `_systemCoordinates`, `_marketId`, `_stationName` and `_shipId` as they
  were at that event (EDMC's convention: `Undocked` clears the station
  first). EDSM's discard list (`api-journal-v1/discard`) is fetched before
  the first batch and honoured. Batches hold at most 50 events, one every
  30 s, and at once on `Shutdown` or when a batch is full. When EDSM is
  unreachable, it retries with backoff (30 s doubling to 15 min). The queue
  (at most 2,000) is kept in the preferences over a restart. The status
  (on/off, waiting, sent, last result and time, never the key) is shown in
  the preferences and on the info screen, and reaches clients as the
  `edsmUpload` state section. Tests: `test/edsm/edsm_journal_upload_test.dart`.
- **Open:** EDSM's per-event `msgnum`s are not inspected (only the request's).


- **Why:** Keep the EDSM travel log and flight history current without
  another tool running. EDDI's EDSM responder does this.
- **Data source:** `POST https://www.edsm.net/api-journal-v1` (commanderName,
  apiKey, fromSoftware, fromSoftwareVersion, fromGameVersion, fromGameBuild,
  message). The event discard list comes from
  `GET https://www.edsm.net/api-journal-v1/discard`. EDSM also wants
  transient state (`_systemAddress`, `_systemName`, `_systemCoordinates`,
  `_marketId`, `_stationName`, `_shipId`) added to each event.
- **Where:** new `lib/edsm/edsm_journal_upload.dart`, modelled on
  `lib/inara/inara.dart` (batching, a persistent queue that survives restart,
  backoff, status `ChangeNotifier`). The key setting (`edsm.apiKey`) and the
  check that it belongs to the commander of the journal exist already
  (`EdsmAccount`): send only while `EdsmAccount.instance.mayShare`, with
  `apiKeyFor(commander)`. Add `edsm.sendData` (default off) in
  `EdnaAppSettings` and `settings_page.dart`. Show status in `info_panel.dart`.
- **Server/client:** server only. The key never goes into `GameStateMessage`.
  Clients can see "uploading: on/off, last result".
- **Privacy:** off by default. The settings text says what is sent. Skip
  events from before opt-in, and skip when the game is in a beta (gameversion
  contains "beta").
- **Acceptance:** tests with a fake client: discard list honoured, batching,
  transient state added, nothing sent while disabled. German strings.
- **Depends on:** none.

### T18: EDDN upload core plus journal schema (opt-in) (done)

- **Done:** `lib/eddn/eddn_messages.dart` (`EddnMessageBuilder`: tracks system
  name/address/position, `horizons`/`odyssey` from `LoadGame`, game version
  and build; journal/1 for FSDJump, Location, CarrierJump, Docked, Scan,
  SAASignalsFound without `*_Localised` keys at any depth, the personal
  fields and the personal faction fields; events lacking system data are
  completed, events of another system than the tracked one are left out),
  `lib/eddn/eddn_upload.dart` (`EddnUpload`, modelled on the EDSM upload:
  opt-in `EdnaAppSettings.eddnSendData` with "since", only events younger
  than 5 min - no replayed history - none of a beta or of legacy (< 4.0)
  games, one message per POST, retry with backoff on network errors/429/5xx,
  drop on 400/413/426 (logged once per schema), queue of at most 500 kept
  over a restart). The uploaderID is a SHA-256 hash of the commander name;
  the opt-in for the plain name was left out. Debug builds send to the
  `/test` schemas. State section `eddnUpload`, settings switch (key
  `eddn-send`, server only), "EDDN" card on the info panel. Tests:
  `test/eddn/eddn_test.dart`.

- **Why:** Feeding EDDN keeps the community databases (Spansh, EDSM, Inara,
  INARA markets) current, and E.D.N.A. reads from those databases. EDDI's EDDN
  responder supports about 17 schemas.
- **Data source:** `POST https://eddn.edcd.io:4430/upload/` with
  `$schemaRef`, `header` (uploaderID, softwareName, softwareVersion,
  gameversion, gamebuild) and `message`. This task covers
  `https://eddn.edcd.io/schemas/journal/1` (FSDJump, Location, Docked,
  CarrierJump, Scan, SAASignalsFound) only.
- **Where:** new `lib/eddn/` (`eddn_sender.dart` with a queue and retry,
  `eddn_journal_schema.dart`, `eddn_sanitize.dart`). Settings `eddn.sendData`
  (default off).
- **Rules (from the EDDN schema docs; verify against the current README of
  each schema):** remove all `*_Localised` keys. Remove the personal fields
  listed per schema (for journal: `ActiveFine`, `CockpitBreach`, `BoostUsed`,
  `FuelLevel`, `FuelUsed`, `JumpDist`, `Latitude`, `Longitude`, `Wanted`, and
  `Factions[].HappiestSystem/HomeSystem/MyReputation/SquadronFaction`). Add
  `StarPos`, `StarSystem` and `SystemAddress` from the tracked location where
  an event lacks them. Add `horizons` and `odyssey` from `LoadGame`. Never send
  data from beta or legacy (gameversion < 4) to the live schemas.
- **Privacy:** opt-in. uploaderID is a hash of the commander name, not the
  plain name, unless the player opts into the plain name.
- **Acceptance:** sanitizer tests per event (golden JSON). Tests for
  augmentation and beta suppression. A fake-HTTP sender test. German strings.
- **Depends on:** none (T01 helps).

### T19: EDDN commodity, outfitting, shipyard and navroute schemas (done)

- **Done:** commodity/3 from `Market.json` (non-marketable dropped, names
  canonicalised `$gold_name;` → `gold`, `stationType` and
  `carrierDockingAccess` passed on), outfitting/2 from `Outfitting.json`
  (`hpt_`, `int_`, `*_armour_*`, no planetary approach suite), shipyard/2
  from `Shipyard.json` (with `allowCobraMkIV`), navroute/1 from
  `NavRoute.json`; each companion file only if its `MarketID` is the
  event's. Also fssdiscoveryscan/1 (without `Progress`), fssallbodiesfound/1,
  fssbodysignals/1, scanbarycentre/1, navbeaconscan/1, codexentry/1 (without
  `IsNewEntry`/`NewTraitsDiscovered`), approachsettlement/1 (only with
  latitude/longitude), dockinggranted/1, dockingdenied/1. **Not done:**
  fsssignaldiscovered/1 (needs batching of signals), fcmaterials_journal/1,
  scanorganic; commodity `economies`/`prohibited` (only in CAPI data).

- **Why:** Market data is the most valuable EDDN contribution.
- **Data source:** `Market.json` to `commodity/3`, `Outfitting.json` to
  `outfitting/2`, `Shipyard.json` to `shipyard/2`, `NavRoute.json` to
  `navroute/1`. Optionally `fssdiscoveryscan/1`, `fssallbodiesfound/1`,
  `fssbodysignals/1`, `scanbarycentre/1`, `navbeaconscan/1`, `codexentry/1`,
  `approachsettlement/1`, `fsssignaldiscovered/1`, `dockinggranted/1`,
  `dockingdenied/1`, `fcmaterials_journal/1`, `scanorganic` (EDDI file
  names; confirm the exact schema names in the EDDN repo).
- **Where:** `lib/eddn/` schema classes reusing T18's sender and sanitizer.
- **Acceptance:** golden tests per schema. Commodity filtering (drop
  non-marketable and zero-stock/zero-demand rules per schema doc).
- **Depends on:** T18, T01, Cargo (done) for Market.json reading.

### T20: Frontier Companion API data (done)

- **Done:** `lib/frontier/capi.dart` (`CompanionApi`: bearer token from
  `FrontierAuth`, renewed once on 401; 204/404 mean "none", 418/5xx
  "unavailable"; answers kept in `FrontierCache` for 5 min (profile), 15 min
  (carrier), 30 min (goals); the market is never cached),
  `lib/frontier/capi_model.dart` (fleet, carrier with hex vanity name,
  community goals, `CapiState`), `lib/frontier/capi_service.dart` (server
  only: asks on login, `LoadGame`, every 30 min, and after live journal events
  - `Docked` → market and profile, shipyard events → profile, `Carrier*` →
  carrier, `CommunityGoal*` → goals; no endpoint asked past the cache more
  than once a minute; replayed events ask nothing). The CAPI market of the
  station the player docked at goes to the cargo page (`OpenedMarket`), only
  if the market id matches the docked one and the CAPI commander the journal
  one. State reaches clients as the `capi` section. New "Fleet & Carrier"
  page (`lib/status/fleet_page.dart`): ships with location and value (tap →
  galaxy map), carrier (system, tritium, balance, reserved, free space,
  docking access), community goals; a hint to log in at Frontier.
  Tests: `test/frontier/capi_test.dart`. Not done: `/shipyard`, module
  loadouts of stored ships (T13), carrier cargo/market orders (T22).

- **Why:** The OAuth login exists but its data is unused. CAPI gives the full
  fleet with loadouts, fleet-carrier details, and market/shipyard data
  without docking in-game. EDDI uses it for ship and fleet data.
- **Data source:** `https://companion.orerve.net/profile`, `/market`,
  `/shipyard`, `/fleetcarrier`, `/communitygoals` (bearer token from
  `FrontierAuth`). `FrontierCache` already exists for responses.
- **Where:** new `lib/frontier/capi.dart` using `FrontierOAuth` tokens,
  respecting rate limits (one request per endpoint per few minutes, cached via
  `FrontierCache`). Feed results into T13 (fleet) and T22 (carrier).
- **Server/client:** server only. Clients see derived state.
- **Acceptance:** fake-server tests (extend `test/frontier/fake_frontier.dart`).
  Token refresh on 401, and the "not logged in" path.
- **Depends on:** T13 (to have a consumer). T22 optional.

### T21: Notification rules (visual replacement for the Cottle responder)

- **Why:** EDDI's scripting lets players react to any event. Without speech,
  the useful core is "when event X (optionally with field Y = Z) happens, show
  a toast, flash the screen, or vibrate the phone".
- **Data source:** the journal stream on the server. Rules match event name
  and simple field conditions.
- **Where:** `lib/feed/feed_rules.dart` (rule model, matcher, JSON
  persistence in `EdnaAppSettings`) and a rule editor in `settings_page.dart`
  (event-name dropdown from the known record types, field/value text,
  severity). Matching entries become T06 feed entries with a user text.
- **Server/client:** rules live on and are evaluated by the server. Vibration
  is decided per client.
- **Acceptance:** matcher tests. Persistence round-trip. A widget test of the
  editor. German strings.
- **Depends on:** T06.

### T22: Fleet carrier monitor (done)

- **Why:** Carrier owners want jump countdowns, tritium, balance, crew
  services and docking access at a glance.
- **Data source:** `CarrierStats` (parsed already), `CarrierJumpRequest`
  (DepartureTime), `CarrierJumpCancelled`, `CarrierJump` (parsed already),
  `CarrierFinance`, `CarrierBankTransfer`, `CarrierDepositFuel`,
  `CarrierCrewServices`, `CarrierDockingPermission`, `CarrierTradeOrder`,
  `CarrierDecommission`, `CarrierNameChange` (parsed already),
  `FCMaterials.json`. Optionally CAPI `/fleetcarrier` (T20). Route via Spansh
  fleet-carrier router (T10).
- **Where:** `lib/carrier/carrier_tracker.dart` and
  `lib/status/carrier_page.dart`. Jump countdown and cooldown use the event
  times. Mark the carrier on the galaxy map.
- **Server/client:** `carrier` section.
- **Acceptance:** fold tests (request, then cancel or jump). A countdown test.
  A widget test. German strings.
- **Depends on:** T01. T10 for routing, T20 optional.
- **Done:** `lib/carrier/carrier_tracker.dart`, `carrier` section, Carrier
  page in Activities (name, system, tritium, jump range, free space, jump
  countdown, decommission warning, finance, docking access, crew services).
  Tests: `test/carrier/carrier_test.dart`. Not done: trade orders,
  `FCMaterials.json`, CAPI refresh, carrier marker on the galaxy map.

### T23: Mining assistant (done)

- **Done:** `lib/mining/mining_tracker.dart` (`Prospect`, `MiningSession`,
  `MiningTracker`; reset on `LoadGame`), `mining` section, Mining page
  (`lib/status/mining_page.dart`): last prospector (materials largest first,
  content, remaining, motherlode), stars to highlight materials (per device,
  `EdnaAppSettings.miningHighlights`), tons refined per commodity, tons per
  hour (from the first mining event to the last ton, after 5 min), limpets,
  cores cracked. Feed entry `motherlode` in the new `mining` feed category.
  Tests: `test/mining/mining_test.dart`. Not done: ring hotspots from
  `SAASignalsFound`, a feed entry for highlighted materials (the feed is
  made on the server, highlights are per device).

- **Why:** Prospector results on a second screen are a classic phone use:
  content, materials and percentages, remaining, plus a refined tally per
  session.
- **Data source:** `ProspectedAsteroid` (Materials[] Name/Proportion,
  Content, Remaining, MotherlodeMaterial), `AsteroidCracked`, `MiningRefined`,
  `LaunchDrone`, `EjectCargo`. Ring hotspots: `SAASignalsFound` on rings.
- **Where:** `lib/mining/mining_tracker.dart` and
  `lib/status/mining_page.dart` showing the last prospector (large type), a
  highlight filter for chosen materials (setting), and tons refined per
  commodity and per hour.
- **Server/client:** `mining` section. Feed entry for motherlodes or
  above-threshold hits (T06).
- **Acceptance:** fold tests. A tons/hour calculation test. A widget test.
  German strings.
- **Depends on:** T01.

### T24: Commander details: credits, reputation, engineers, powerplay, squadron

**Done.** `CommanderTracker` (`lib/commander/commander.dart`) folds the
`rawJson` of `Commander`, `LoadGame`, `Rank`, `Progress`, `Promotion`,
`Reputation`, the Powerplay and squadron events, `EngineerProgress` and about
50 events that change credits (an estimate between `LoadGame`s, which set the
true value). Unlike the plan below, the commander does not travel in
`stateRecords` but as its own `cmdr` field of `GameStateMessage`: it is built
up from many events, which the latest record per type cannot represent. The
pilot page shows a header (name, credits, loan, wealth, ship, fuel, mode),
ranks with progress, reputation, Powerplay, squadron, engineers and the
statistics grouped by journal category. Not covered: home system/station (a
setting), female Empire titles (no gender setting), squadron allegiance and
ratings (Frontier API). T25 can take credits, ship, reputation, engineer and
Powerplay ranks from `SessionStorage().cmdr`.

- **Why:** Completes the pilot dossier. `EngineerProgress` is already parsed
  but not shown.
- **Data source:** `LoadGame` (Credits, Loan), Status.json `Balance` (T02),
  `Reputation`, `EngineerProgress` (parsed), `Powerplay` (Power, Rank,
  Merits), `PowerplayRank`, `PowerplayMerits`, `SquadronStartup`,
  `SquadronPromotion`/`Demotion`, `Promotion`. Home system and station is a
  user setting, as in EDDI.
- **Where:** extend `pilot_information_page.dart` with panels for Credits,
  Superpower reputation, Engineers (name, stage, rank progress), Powerplay
  and Squadron. Records go through `SessionStorage._store` (latest wins).
- **Server/client:** via the `journal` map (`stateRecords`).
- **Acceptance:** parse tests. A widget test. German strings.
- **Depends on:** none.

### T25: Inara upload: more events

- **Why:** Inara today gets ranks, statistics, jumps, docks and location.
  EDDI keeps the whole profile current: ship, loadout, cargo, materials,
  credits, missions, reputation, engineers.
- **Data source:** Inara API (`https://inara.cz/inapi/v1/`) events
  `setCommanderCredits`, `setCommanderShip`, `setCommanderShipLoadout`,
  `setCommanderInventoryCargo`, `setCommanderInventoryMaterials`,
  `addCommanderMission`, `setCommanderMissionCompleted`,
  `setCommanderMissionFailed`, `setCommanderMissionAbandoned`,
  `setCommanderReputationMajorFaction`, `setCommanderRankEngineer`,
  `setCommanderRankPower`, `addCommanderCombatInterdiction`, ... (check the
  current Inara API docs for exact names and fields).
- **Where:** extend `inaraEventOf` in `lib/inara/inara.dart`. Take state from
  the trackers of T03/T04/T07/T24 and the cargo work.
- **Privacy:** still behind `inara.sendData`. Settings text updated to list
  what is sent.
- **Acceptance:** one mapping test per Inara event (see
  `test/inara/inara_test.dart`).
- **Depends on:** T03, T04, T07, T24, Cargo (done).

### T26: Bookmarks and points of interest (done)

- **Done:** `lib/galaxy_map/bookmarks.dart`: `Bookmark` (system, station or
  surface point with body, latitude/longitude and planet radius),
  `BookmarkStore` (JSON file `bookmarks.json` in the E.D.N.A. data
  directory, written aside and moved), great-circle distance and
  `nearBookmarks` (same body, within 5 km). The server keeps the bookmarks
  and sends them as the `bookmarks` section; clients add and remove through
  `BookmarkRequestMessage` (`BookmarkCommands`). "Bookmark where I am" takes
  system, station and, with a position in `Status.json`, the surface
  coordinates. The Bookmarks page is in the Nav section; it shows "Near
  bookmark" cards. Not done: bookmark buttons on the galaxy and system map
  pages, galactic POIs (EDAstro). Tests: `test/spansh/bookmarks_test.dart`.

- **Why:** Remember systems, stations and surface coordinates, and find them
  again on the map. Show a "near bookmark" hint when approaching surface
  bookmarks. EDDI's navigation monitor has bookmarks and "Near bookmark".
- **Data source:** user input. Current position from `SessionStorage`, plus
  `Latitude`/`Longitude` from Status.json (T02). EDDI also shows galactic
  POIs from EDAstro; the exact API was not verified, so leave it out or add it
  as a follow-up.
- **Where:** `lib/galaxy_map/bookmarks.dart` (persisted on the server),
  plus a bookmark button on `galaxy_map_page.dart` and `system_map_page.dart`.
  Use great-circle distance on the body for surface bookmarks.
- **Server/client:** bookmarks live on the server. Clients add and remove them
  with a new request message and see them in a `bookmarks` section.
- **Acceptance:** persistence and distance tests. Protocol test. Widget test.
  German strings.
- **Depends on:** T02 for surface bookmarks.

### T27: Community goals (done)

- **Done:** `lib/community/community_goals.dart` (`CommunityGoal`,
  `CommunityGoalTracker`: `CommunityGoal` replaces the list,
  `CommunityGoalReward`/`CommunityGoalDiscard` end one), `communityGoals`
  section (not `stateRecords`), panel on the Galnet page
  (`lib/community/community_goals_panel.dart`) with tier progress bar,
  contribution, percentile or top rank, reward and a countdown. Tests:
  `test/community/community_goals_test.dart`.

- **Why:** Show progress, tier and time left of joined CGs.
- **Data source:** `CommunityGoal` (CurrentGoals[] with Title, SystemName,
  MarketName, Expiry, CurrentTotal, PlayerContribution, TierReached,
  PlayerPercentileBand, TopRankSize), `CommunityGoalJoin`,
  `CommunityGoalReward`, `CommunityGoalDiscard`. Optionally CAPI
  `/communitygoals` (T20).
- **Where:** `lib/community/community_goals.dart`, with a panel on the Galnet
  page (it fits with the news).
- **Server/client:** latest `CommunityGoal` record via `stateRecords`.
- **Acceptance:** parse test, countdown test, widget test, German strings.
- **Depends on:** none.

### T28: System factions and powerplay state (BGS) (done)

- **Done:** `lib/powerplay/powerplay_tracker.dart` folds `FSDJump`,
  `Location` and `CarrierJump` into `SystemPolitics` (controlling power,
  powers, `PowerplayState`, control progress, reinforcement and undermining,
  `PowerplayConflictProgress`, factions by influence with their states,
  happiness and reputation, conflicts) and sums `PowerplayMerits` of the
  session (reset by `LoadGame`). State section `powerplay`. A "Powerplay" page
  in the CMDR section (`lib/status/powerplay_page.dart`) shows the pledge,
  the system and the factions. Field names checked against 4.x journals
  (2026-12-09). `lib/powerplay/faction_watch.dart` keeps the faction states
  of the last visit of up to 1,000 systems in `faction_states.json`; on a
  revisit the feed (category `factions`) tells which states began and ended,
  a warning for trouble (war, civil war, outbreak, ...).

- **Why:** BGS and Powerplay players want to see faction influence, states and
  the controlling power of the current system. EDDI reports system state
  changes.
- **Data source:** `FSDJump` / `Location` / `CarrierJump` fields `Factions[]`
  (Name, Influence, FactionState, ActiveStates, PendingStates,
  RecoveringStates, Happiness, MyReputation), `SystemFaction`, `Conflicts[]`,
  `ControllingPower`, `Powers`, `PowerplayState`,
  `PowerplayStateControlProgress`.
- **Where:** extend `PlayerJournalFSDJumpEventRecord` /
  `PlayerJournalLocationEventRecord` getters, and add a "Factions" panel on
  `system_map_page.dart` (influence bars, states, conflicts). Feed entry
  (T06) when a faction's state changes between visits.
- **Server/client:** already carried by the `journal` map (FSDJump/Location
  raw JSON). Getters only.
- **Acceptance:** parse tests on recent (4.x) journals, widget test, German
  state names.
- **Depends on:** none.

### T29: Colonisation construction tracker (done)

- **Done:** `lib/colonisation/colonisation_tracker.dart` folds
  `ColonisationConstructionDepot`, `ColonisationContribution`,
  `ColonisationSystemClaim`, `ColonisationSystemClaimRelease`,
  `ColonisationBeaconDeployed` and `Docked` (the site's name) into the claim
  and up to 12 construction sites, kept in `colonisation.json` between runs;
  events older than what is kept are skipped, so reading the journal again
  counts nothing twice. State section `colonisation`. A "Colonies" page in the
  activities section (`lib/status/colonisation_page.dart`) shows progress,
  what is missing next to the hold, trips left at the cargo capacity, and what
  the docked market sells of it. Event formats from EDDI's samples of real
  journals (2026-12-09): commodity names differ in case between the depot and
  the contribution events.

- **Why:** Colonisation runs need tons of specific commodities. Seeing what a
  depot still needs next to what's in the hold (cargo work) is high value for
  that playstyle.
- **Data source:** `ColonisationConstructionDepot` (ConstructionProgress,
  ResourcesRequired[] with Name, RequiredAmount, ProvidedAmount, Payment),
  `ColonisationContribution`, `ColonisationSystemClaim`,
  `ColonisationBeaconDeployed`.
- **Where:** `lib/colonisation/depot_tracker.dart` with a page or panel
  listing remaining amounts, highlighting those in cargo, and cheapest current
  market buy price from Market.json.
- **Server/client:** `colonisation` section.
- **Acceptance:** fold tests, widget test, German strings.
- **Depends on:** T01, Cargo (done).

### T30: Loadout export to Coriolis / EDSY

- **Why:** One tap from the ship page to a full outfitting analysis. EDDI's
  "Display this ship in Coriolis".
- **Data source:** the raw `Loadout` event from T03. Coriolis import URL
  `https://coriolis.io/import?data=<base64(gzip(loadout json))>` and EDSY
  `https://edsy.org/#/I=<...>`. Verify both formats before implementing.
- **Where:** `lib/ship/loadout_export.dart` and buttons on the ship page that
  open the URL with `url_launcher` on the device the player is using. This is
  a link, not an upload by E.D.N.A., so it is allowed on clients; note it in
  the `ExternalAccess` doc.
- **Acceptance:** encoder test with a golden URL, widget test.
- **Depends on:** T03.

### T31: Session earnings ledger (done)

- **Why:** EDDI's monitors track what a commander *has*; nothing showed what
  a session *earned*. Credits per activity and per hour help decide whether a
  run is worth continuing, and a warning when the unsold exploration data is
  worth more than the rebuy protects long trips. Not an EDDI feature.
- **Data source:** `SellExplorationData`, `MultiSellExplorationData`,
  `SellOrganicData` (value plus bonus), `MarketSell` (profit from
  `AvgPricePaid`; goods paid nothing for count as mining and salvage),
  `RedeemVoucher`, `MissionCompleted`, `CommunityGoalReward`,
  `SearchAndRescue`, `PowerplaySalary`; costs from `RepairAll`/`Repair`,
  `RefuelAll`/`RefuelPartial`, `BuyAmmo`, `RestockVehicle`, `BuyDrones`,
  `Resurrect`, `PayFines`/`PayBounties`/`PayLegacyFines`. `LoadGame` starts a
  new session. Ships and modules bought are not costs: the credits stay in
  the ship.
- **Done:** `lib/earnings/earnings_tracker.dart` (folded state, last 30
  payments), `earnings` section, Earnings page in the Activities section
  (`lib/status/earnings_page.dart`): net, earned and spent, credits per hour
  after five minutes, income and expenses by kind with bars, latest payments,
  and the rebuy warning from the T16 unsold value and the T03 rebuy. German
  strings in `lib/l10n/de/earnings.dart`. Tests:
  `test/earnings/earnings_test.dart`.
- **Not done:** keeping past sessions to compare them (e.g. credits per hour
  of exobiology over the last week); a feed entry for large sales. The rate
  runs from the start of the session to the last payment, not to now.

### T32: Exploration helper (survey of the current system) (done)

- **Why:** Requested by a player: guide through a system step by step -
  honk, find the bodies in the FSS, map the bodies worth it, land and
  sample the organisms - and show the progress graphically.
- **Data source:** `FSDJump`/`CarrierJump`/`Location` (new system),
  `FSSDiscoveryScan` (`BodyCount`, `NonBodyCount`), `Scan` (stars and
  planets; belt clusters are not counted), `FSSAllBodiesFound`,
  `FSSBodySignals` and `SAASignalsFound` (biological and geological
  signals, `Genuses`), `SAAScanComplete` (mapped), `ScanOrganic` (Log,
  Sample, Analyse per genus and body). Worth mapping: Earth-like, water and
  ammonia worlds, terraformable planets, and every body with biological
  signals (mapping tells their genera).
- **Done:** `lib/exploration/survey_tracker.dart`, `survey` section, the
  Explore page in the Activities section (`lib/status/survey_page.dart`):
  step bar, honk prompt with a scanner pulse, FSS progress ring with a tick
  per body, mapping targets and organisms with drawn body glyphs and sample
  dots, and a strip of all bodies. German strings in
  `lib/l10n/de/survey.dart`. Tests: `test/exploration/survey_test.dart`.
  Found on the way: the journal calls Earth-like worlds `Earthlike body`
  (EDSM: `Earth-like world`); the value estimate knew only the EDSM name.
- **Could not verify:** no journal in the test data has the FSS, DSS or
  organic events; their field names are from the journal documentation as
  remembered. Values are the T16 estimates. No species values: there is no
  checked source for them, so valuable organisms are not ranked by credits.

### T33: Emergency section: Fuel Rats, Hull Seals (done)

- **Why:** Requested: a top-level navigation section linking to the player
  groups who help commanders in distress, with their logos.
- **Done:** `NavSection.emergency` with the Emergency page
  (`lib/status/emergency_page.dart`, `lib/emergency/`): oxygen-timer advice
  (quit to the menu first, as both groups ask), what to tell the rescuers
  (CMDR, system, platform, mode; copyable), fuel and hull from the ship, and
  a card per group whose call-to-action opens the group's own request form.
  The card of the group the ship needs (low fuel, hull below 50 %)
  is marked. Also available without a server, in the
  app and the web client. Links open via `url_launcher` (`open_link.dart`).
- **Logos:** not bundled, as none is licensed for redistribution: loaded
  from each group's website and kept on disk (`logo_cache.dart`), believed
  for 24 hours, then re-validated with `If-None-Match`/ETag; only a changed
  logo is downloaded again. The web client gets them from the E.D.N.A.
  server (`/emergency/logos/<id>`, `max-age=86400` plus ETag, 304 when
  unchanged). No logo, no answer: a badge of our own and "Website not
  reachable".
- **Preferences:** per device, sections The Fuel Rats and The Hull Seals:
  the IRC nickname registered with the account at the group's website
  (checked against their nickname rules, derived from the CMDR name if
  unset), the IRC server (Fuel Rats: nearest/EU/US) and a link to the
  account's nickname page (`rescue_accounts.dart`). Never a password: Hull
  Seals ask never to hand it out, and settings are stored unencrypted.
- **SPEAR** (anti-ganking, "player driven ATR") was asked for too, then
  removed: elitedangerous-spear.com answered "Account Suspended" and its
  Discord invite had expired (checked December 2026).
- **Future: embedded IRC client.** Both groups work cases on IRC:
  Fuel Rats `irc.fuelrats.com` (or `irc.eu.`/`irc.us.`), 6697 TLS,
  `#fuelrats`; Hull Seals `irc.hullseals.space`, 6697 TLS,
  `#Repair-Requests`. Log in by SASL PLAIN with the stored nickname and a
  password asked for at connect time (Fuel Rats also accept a client
  certificate, SASL EXTERNAL, which would need no password). Cases cannot
  be submitted by third parties (the Fuel Rats announcer checks the
  referrer, the Hull Seals form signs its call to their bot), so the client
  would join after the official form, as the client the form opens does;
  client nicknames follow the Fuel Rats rules (`fuelRatsNickname`). The
  Fuel Rats terms forbid bots and auto-responders without admin approval:
  the client must only send what the player types. The Fuel Rats API has
  OAuth (authorization code; client registration needs a developer
  permission requested from them) if account data is ever wanted.

---

## Not planned (with reason)

- **VoiceAttack responder, plugin and variables:** excluded by the user.
- **Speech responder, TTS voices, personalities, lexicons, Amazon Polly and
  Azure Speech:** excluded by the user. The useful part (reacting to events)
  is covered visually by T06 and T21.
- **Cottle script language and script editor:** exists to produce spoken
  text. T21 rules replace it, without a scripting language.
- **Ship roles and phonetic ship names:** EDDI uses them only to tailor
  speech or VoiceAttack output.
- **"Report on ship discounts":** a speech report. T14 can show prices instead,
  so no separate task.
- **EDDP monitor:** legacy, disabled in EDDI itself.
- **EDDI's plugin DLL architecture:** E.D.N.A. extends through its own code
  and the client/server protocol. A plugin ABI for Dart and Flutter would be a
  big project with little player value now.
- **Crew and multicrew events (CrewHire, CrewAssign, ...):** low value without
  speech. Add to the T06 catalogue later if wanted.

---

## Could not verify

- *Checked 2026-12-08 against EDCD's FDevIDs* (https://github.com/EDCD/FDevIDs):
  all 137 ship materials with grade and name (14 raw grades were wrong, raw
  goes to grade 4 only; boron, lead and rhenium were missing), all 49 ship
  names (four were missing), and the names and ratings of all ship modules,
  now generated into `lib/ship/module_catalogue.dart` by
  `tool/update_fdevids.py` (the class did not tell the rating of hangars,
  cabins and Guardian modules). Rerun the script when new modules appear.

- Spansh API: search and neutron/carrier jobs were checked on 2026-12-08 (T10); the galaxy plotter form and the market/outfitting payloads (T12, T15) were not. The API is unofficial. The paths
  given are what EDDI's `EddiSpanshService` file names and community usage
  suggest; confirm them with recorded requests before relying on them.
- EDAstro POI API used by EDDI's `NavigationService/EDAstro.cs`: its endpoint
  was not checked.
- The layout of CAPI `/communitygoals`: `CapiGoal.listFromCapi` guesses it
  (a list, or a map of goals, with `title`, `starsystem_name`, `market_name`,
  `expiry`, `tier`, ...) and was not checked against a live answer.
- EDDN field rules were written from memory of the schema READMEs, not
  checked against the live repository: which fields each schema removes,
  the commodity filtering, the outfitting module filter, and whether the
  small schemas want `horizons`/`odyssey`. Before relying on the live
  schemas, run against `/test` (debug builds do) and read what EDDN refuses
  in the log.
- Exact EDDN schema list beyond the 17 schema files visible in
  `EDDNResponder/Schemas` (the GitHub listing was truncated). The personal
  field removal list in T18 comes from EDDN docs as remembered; recheck each
  schema README.
- The Inara event names in T25 and the Coriolis/EDSY URL formats in T30.
- The full feature descriptions of EDDI's Mission, Cargo, Crime and
  Navigation monitors: the wiki has no pages for them. Their scope here comes
  from the README summary and the event list.

---

## Local news (added on request)

- **Finding:** the game's own "local news" texts are not in the journal and
  no API E.D.N.A. uses serves them. What can be told is the bulletin of the
  place: system factions with influence and active/pending/recovering
  states, conflicts, security, power, and - while docked - the station's
  faction, state, economy and services, all from `FSDJump`, `CarrierJump`,
  `Location`, `Docked` and `Undocked`.
- **Done:** `LocalNewsTracker` (`lib/news/local_news.dart`) keeps the current
  bulletin and the last 30 places (replaying the journal on start restores
  them, so no database); sent as the `localNews` section. The "Local" page
  is in the News section next to Galnet. Not done: fetching extra data from
  EDSM/Spansh to enrich it. Tests: `test/news/local_news_test.dart`.

## Camera suite and gallery (added on request)

- **Crash:** the Camera and News sections had one page, and a Material
  `NavigationBar` asserts on fewer than two destinations. The bar is now left
  out for sections of one page; every section has a build test.
- **Done:** the section is named "Camera Suite" and has the controls page
  and a Gallery (`lib/status/gallery_page.dart`, `lib/camera/gallery.dart`).
  The server lists the photos of `Pictures/Frontier Developments/Elite
  Dangerous` (next to `Saved Games`; also `ED_Pictures`), newest first, with
  system and body from `Screenshot` events, and sends the list as the
  `gallery` section. Where the game runs the images are read from disk;
  clients ask for 480 px PNG thumbnails (`DataKind.screenshot`; only plain
  photo names are read). Not done: full-size photos on clients; a setting for
  another pictures directory.
