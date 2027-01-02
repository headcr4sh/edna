# Inara (inara.cz)

E.D.N.A. reads the profile of the commander from [Inara](https://inara.cz) and,
if the player switches it on, hands their jumps, dockings, ranks and statistics
over to it. This file records how E.D.N.A. stands with Inara and the rules it
must keep there.

## Whitelisting

Inara expects applications to be announced in its "Inara API" forum thread
before they use the API.

| Date       | What                                         | Where |
|------------|----------------------------------------------|-------|
| 2026-12-09 | Whitelisting of the app name `E.D.N.A.` requested by its maintainer | <https://inara.cz/elite/board-thread/7049/494754/#forumpost494754> |

Pending until Inara answers. Until then requests may be refused; the reason
shows in the log of the server as
`E.D.N.A. Inara: Inara refused this batch: …`.

What E.D.N.A. sends as its name and version (see below) must stay the one
announced there.

## Where the rules are written down

- **Developer guide** - <https://inara.cz/elite/inara-api-devguide/>: how
  applications have to behave ("be polite!").
- **API documentation** - <https://inara.cz/elite/inara-api-docs/>: the header,
  the events, the status codes.
- **"Inara API" forum thread** -
  <https://inara.cz/elite/board-thread/7049/491613/>: announcements by the
  author of Inara, including the current rate limit, and the place where
  applications are whitelisted.
- **Patreon** - <https://www.patreon.com/cw/artieinara/membership>: where
  players support Inara with money. The licences page links it at the
  credit of Inara (`ThirdPartyCredit.supportUrl`); nowhere else, and never
  as a pop-up.
- **SLEF** - <https://inara.cz/elite/inara-api-docs-slef/>: the Ship Loadout
  Exchange Format, a list of `{header, data}` with the journal's `Loadout`
  in `data`. E.D.N.A. writes and reads it in `lib/ship/slef.dart` and offers
  it as "Copy as SLEF" in the loadout; nothing is sent to Inara with it.

When the documents and this file disagree, the documents win: update this
file.

The pages of inara.cz are behind a bot check: requests that are not a
browser running its script get HTTP 503 with a "something happened!" page
and `Retry-After: 3600`; this is not an outage. Read the documents in a
browser. The API (`https://inara.cz/inapi/v1/`) is not behind it (checked
2026-12-21).

## The rules, and where E.D.N.A. keeps them

### Be polite: batch, and ask rarely
*Developer guide.* If no immediate answer or update is needed, events are
batched and requests kept as few as possible. Excessive requests in a short
time can get the API key invalidated, and the application simply stops
working.

- Events collected from the journal are sent in batches of at most
  `inaraBatchSize` events, at most one upload a minute
  (`inaraUploadInterval`), one at a time; right away only at the end of a
  session or when a batch is full and the last went a minute ago. What E.D.N.A.
  catches up on when it starts during a session goes the same way, batch by
  batch - `lib/inara/inara.dart`.
- Of the events which set a whole state anew (credits, statistics, cargo,
  materials, stored modules, the loadout of a ship, the rank with a power),
  only the newest one waiting is sent: a newer one replaces the older in
  the batch - `Inara._replaces`. A state the game writes again unchanged
  (`Cargo`, `Loadout`, ...) is not sent again at all - `InaraJournal._changed`.
- E.D.N.A. asks two things. Whose the key is (`getCommanderProfile`,
  without a commander) - asked only while sending is on, or when the player
  asks in the preferences - `lib/inara/inara.dart`. And the profiles of the
  commanders who write in the chat, see below. Nothing that the journal
  tells (ranks, location, ...) is ever fetched from Inara.
- Every answer Inara gives to it, a refusal or "no results" included, is
  cached for eight hours, also over a restart: a start with a warm cache asks
  nothing - `inaraCacheTtl`, `lib/inara/inara_cache.dart`.

### At most two requests per minute
*Forum thread, by the author of Inara.* Applications make two requests per
minute at the most: players run several applications at once, all updating
the same profile.

- `inaraLimiter` puts every request of E.D.N.A. to Inara - uploads, key
  checks, everything - at least 30 s apart - `lib/inara/inara_api.dart`, a
  `RateLimiter` (`lib/network/rate_limiter.dart`).

### Retry with reasonable pauses, never spam
*API documentation.* On empty or failed answers, try again later, with
reasonable timeouts and retry rates; no retries every second.

- Every request is given up after 30 s.
- After an HTTP error, no answer, or a batch refused as a whole (e.g. an
  invalid key), nothing goes to Inara for 5 min, doubling up to 1 h; a
  `Retry-After` of Inara is honoured (up to a day). The pause is kept over a
  restart (`EdnaAppSettings.inaraPausedUntil`, preference
  `inara.pausedUntil`). A key changed while E.D.N.A. runs lifts the pause -
  `inaraLimiter`; one changed while uploads were off keeps the pause of the
  old key until it is over.
- Answers are cached under a hash of the key they were asked with
  (`InaraApi.query`): an answer about the commander of one key is never
  taken for another.
- A refused key check is not asked again until the cached answer is old;
  events of a commander whose key is not theirs, or cannot be checked, are
  dropped; while Inara does not answer, they wait and the check is tried
  again a minute later - `Inara._askWhoseKey`.
- The header of a batch is made when it is handed over, not when its turn
  comes: the key check, which names no commander, and an upload waiting
  at the same time never take each other's commander - `InaraApi.send`.
- Events Inara did not take are dropped, not sent again - `Inara._flush`.
- While Inara is given a rest, the collected events wait for its end; no
  batch is taken (and lost) meanwhile - `Inara._sendBatch`.

### Events are not the journal one to one; nothing twice
*Developer guide.* The API events do not mirror the journal; journal events
have to be turned into what Inara asks for. Send at sensible moments, e.g.
session start and end, `Docked`, `FSDJump`.

- Only ranks, statistics, location, jumps, carrier jumps, dockings,
  landings, friends and the state of the commander (below) are sent, turned
  into Inara's events by `InaraJournal` - `lib/inara/inara_journal.dart`
  - as EDMarketConnector does (`plugins/inara.py`, checked 2026-12-19), and
  checked against the API documentation on 2026-12-20 (the Wayback Machine
  copy of 2026-03-08: the pages were behind Inara's bot check, see above);
  the event names checked again on 2026-12-21 against a copy saved in a
  browser:
  - the ranks with their progress, when `Progress` follows `Rank`; a
    `Promotion` with progress 0;
  - a `Docked` only for a new visit: not the one after a docked `Location`
    or a `CarrierJump`, nor after undocking without leaving the station;
  - the body of `Location` only when landed or docked on a planet (in space
    `Body` can be a station), with `marketID` when docked.
  - jumps, carrier jumps and dockings with the ship of the player
    (`shipType`, the journal's name in lower case, and `shipGameID`, from
    `Loadout` - not of a fighter or SRV - `ShipyardSwap` and `ShipyardNew`),
    left out while not known; in a taxi never the ship, but `isTaxiShuttle`,
    or `isTaxiDropship` after `BookDropship` (not on a carrier jump: Inara
    takes no taxi there).
  - friends as the journal's `Friends` event tells, on the PC
    (`gamePlatform: pc`; consoles write no journal): `addCommanderFriend` for
    `Added`, `delCommanderFriend` for `Lost`, nothing else. Unlike
    EDMarketConnector, not for every `Online`: `addCommanderFriend` sends the
    other commander a friend request at Inara (API documentation, checked
    2026-12-21). The preference "Send Data to Inara" says so.
  - the state of the commander, checked against the saved API
    documentation on 2026-12-21:
    - `setCommanderCredits` (credits and loan) only from `LoadGame`. *API
      documentation:* "Do NOT set credits/assets unless you are absolutely
      sure they are correct ... set credits just on the session start,
      session end and on the big changes or in hourly intervals." The
      journal knows no crew wages, so no credits are worked out between.
    - `setCommanderRankEngineer` (`EngineerProgress`, all at the start or
      one), `setCommanderRankPower` (`Powerplay`, `PowerplayJoin`, `...Rank`,
      `...Merits` with the rank known, `...Defect`; `-1` for
      `PowerplayLeave`, as the documentation asks),
      `setCommanderReputationMajorFaction` (`Reputation`, divided by 100),
      `setCommanderReputationMinorFaction` (`MyReputation` of the factions of
      `FSDJump`, `Location` and `CarrierJump`);
    - `setCommanderShip` and `setCommanderShipLoadout` from `Loadout` (the
      player's own ship only), `addCommanderShip` (`ShipyardNew`, `ShipRedeemed`), the old
      ship stored at the station or `delCommanderShip` (`ShipyardBuy`,
      `ShipyardSwap`, `ShipyardSell`, `SellShipOnRebuy`), the name and ident
      (`SetUserShipName`); nothing of ship, loadout or hold while crew in the
      ship of another commander (`JoinACrew` to `QuitACrew`);
    - `setCommanderStorageModules` (`StoredModules`),
      `setCommanderInventoryCargo` (`Cargo`, or `Cargo.json`; the stolen part
      as an item of its own), `setCommanderInventoryMaterials` (all of them,
      after every change `MaterialTracker` follows), `addCommanderPermit`
      (`PermitsAwarded` of a mission), `addCommanderTravelLand` (`Touchdown`
      by the player, not a recalled ship; `DropshipDeploy`).
    - the fleet: `setCommanderShip` for every ship of `StoredShips` where
      it is (none while in transit), `setCommanderShipTransfer` for
      `ShipyardTransfer` to the station the player is docked at;
    - the ship locker (`ShipLocker`, or `ShipLocker.json`):
      `resetCommanderInventory` of its four kinds, then
      `setCommanderInventory`, as the documentation advises;
    - suit loadouts: `setCommanderSuitLoadout` (`SuitLoadout`,
      `CreateSuitLoadout`), `updateCommanderSuitLoadout` (`RenameSuitLoadout`,
      `LoadoutEquipModule`), `delCommanderSuitLoadout`;
  - the history of the commander:
    - missions: `addCommanderMission` (`MissionAccepted`, from the station
      the player is docked at), `setCommanderMissionCompleted` with rewards
      and faction effects (the strongest influence of a faction),
      `...Abandoned`, `...Failed`;
    - combat: `addCommanderCombatDeath` (`Died`; a wing as
      `wingOpponentNames`, nothing without a name), `...Interdicted`,
      `...Interdiction`, `...InterdictionEscape` (the opponent, else its
      faction, power or "Thargoid"), `addCommanderCombatKill` for `PVPKill`
      only, as Inara logs only kills of commanders. They name the other
      commanders the player fought, so the topic is off until the player
      switches it on;
    - community goals: `setCommanderCommunityGoalProgress`, the part of the
      player only. `setCommunityGoal`, which changes the goal for every
      player at Inara, is not sent: one wrong value would be everyone's.
- Every event belongs to one topic the player switches on or off on its own
  under "Send Data to Inara", with "Send all" for every topic at once
  (`InaraTopic`, `lib/inara/inara_topics.dart`; preference
  `inara.topicsOff`, the combat log off by default). What is off is not
  sent at all.
- *API documentation:* "The date/time provided shouldn't be older than 30
  days." Events older than that are dropped before a batch goes
  (`inaraMaxEventAge`).

### Live data only
*EDMarketConnector, after Inara's announcement for Update 14 (2022-11-29).*
Inara takes data of the live galaxy only.

- Nothing of a beta, of the legacy game (before 4.0), of an Operation or of
  CQC (`GameModeChange`, game 4.5), nor of the systems EDMarketConnector keeps
  from Inara (`CQC`, `Training`, `Destination`) - `JournalGame`,
  `lib/player_journal/journal_game.dart`, also used by the EDSM and EDAstro
  uploads.
- Travel on another pilot's ship (multicrew telepresence) is left out of the
  journal before it reaches the upload (`JournalTelepresence`).
- E.D.N.A. goes on in the journal where it stopped, with the events which
  were not sent yet (`SessionCheckpoints`). If it cannot, e.g. after an
  update, it reads the newest log from its start. Nothing at or before the
  newest event Inara already took - or from before the player switched sending
  on - is sent again (`EdnaAppSettings.inaraSentUntil`, preference
  `inara.sentUntil`).
- Whether an event may be sent is asked when it is collected, when it is taken
  up after a restart, and once more right before it goes: the player may have
  switched uploads or its topic off meanwhile. A batch on its way is only kept
  for the commander it is of.

### Tell Inara who is asking
*API documentation.* Every request carries a header with `appName`,
`appVersion` and `APIkey`, and `commanderName` / `commanderFrontierID` for
what is about a commander.

- `appName` is `E.D.N.A.` (`inaraAppName`), `appVersion` the version of
  `pubspec.yaml` (`inaraAppVersion` = `ednaVersion`) -
  `lib/inara/inara_api.dart`. A test checks the version against
  `pubspec.yaml`.
- The commander comes from the journal, never typed in.

### Say when the application is under development
*API documentation.* Applications under development or testing set
`isBeingDeveloped` to `true`; Inara then skips updates of global events (such
as `setCommunityGoal`) which test data would spoil.

- Debug builds always send `isBeingDeveloped: true`; release builds leave it
  out (`InaraApi.isBeingDeveloped`, default `kDebugMode`) -
  `lib/inara/inara_api.dart`.

### Profiles of commanders, for their pictures
*API documentation.* `getCommanderProfile` with `searchName` answers what
Inara shows of a commander: their name, their profile picture
(`avatarImageURL`) and their page (`inaraURL`).

- Who writes in the chat (Comms) is looked up once, for a small picture
  beside their messages: with the key of the player, else with the generic
  key of E.D.N.A. (read-only, see below) - `fetchInaraCommander`,
  `lib/inara/inara_commander.dart`. Nobody is looked up without a key.
- The player's own picture, on the pilot page: neither the journal nor the
  Companion API has one (`InaraAvatar`, `lib/widgets/inara_avatar.dart`).
  The answer to whose the key is (see above) has it, so it is one request
  for both; only if that names another commander, or none, is the player
  looked up by name.
- Names are asked for in one spelling, lower case and without `CMDR`
  (`commanderKey`, `lib/commander_match.dart`): Inara does not care about
  case (its example finds `Artie` for `artie`). The answer counts only if it
  names that commander, with status 200 or 202 ("there may be multiple
  results"): where Inara finds no such commander, it answers with the first
  of a similar name.
- When Inara refused the player's key, lookups use the generic key for
  eight hours - after the pause every refusal brings, never around it
  (`InaraApi.wasRefused`).
- So is a commander whose page the player opens (`CommanderDetailsPage`).
- Through the same limiter as everything else (two requests a minute), and
  at most three lookups wait at once: more would hold up the uploads of the
  player. Those refused are asked again when they are next shown.
- Answers are kept like every other answer, for `inaraCacheTtl` (eight
  hours), "no such commander" too; clients ask their server
  (`DataKind.inaraCommander`), never Inara.
- Only the name, the picture and the page are kept. The picture is fetched
  only from inara.cz, kept for seven days, then Inara is asked whether it
  changed (`If-None-Match`); a kept picture is never thrown away
  (`inaraAvatarImage`, `RemoteImages`).
- The picture says where it is from: "Profile picture at Inara".

### Two keys: the player's to write, E.D.N.A.'s to read
*API documentation.* Inara hands out personal keys to players and generic
keys to applications; a generic key is for read-only questions.

- The generic key of E.D.N.A. is baked into release builds from the GitHub
  secret `INARA_GENERIC_API_KEY`
  (`--dart-define=EDNA_INARA_GENERIC_API_KEY`, see `.github/workflows/build.yml`)
  and is never in the code: `inaraBuiltInGenericApiKey` -
  `lib/inara/inara_api.dart`. Only a build without it (a developer's) offers
  **Preferences > Inara > Inara Application** to enter one, kept in the
  preferences as the Frontier client id is (`inara.applicationKey`,
  `EdnaAppSettings.inaraApplicationKey`): release builds carry the key
  inside, so it is no secret. Earlier builds kept it in the credential
  store; a developer build moves it from there once. The player's own key
  (`inara.apiKey`) is a secret and stays in the credential store.
- A client with that key is `readOnly`: a batch with any event but a `get…`
  one is not sent at all (`InaraApi.send`). Everything sent about a commander
  goes with the player's own key.
- The generic key keeps every other rule here: the same limiter, cache and
  pauses.
- The API documentation (checked 2026-12-21) allows the generic key for
  `getCommanderProfile` and `getCommunityGoalsRecent` only. Whether it may
  ship inside the app it does not say: to be asked in the forum thread.

### The player decides, and only for their own commander
Not a rule of Inara, but what keeps E.D.N.A. from sending what it should not:

- Nothing is sent without an API key, and nothing of the journal unless the
  player switched "Send Data to Inara" on (off by default).
- Events go to the account of the key only if its commander is the commander
  of the journal (`CommanderMatch`); otherwise they are dropped.
- Only the instance in server mode, which reads the journal, talks to Inara.
- The key is kept in the credential store of the system, never in plain
  text (`Secrets`, `lib/secrets/`; see `frontier.md` for the stores).

## Changing anything here

Before changing how E.D.N.A. talks to Inara - new events, more requests, other
moments to send - read the documents above again, and keep this file up to
date.
