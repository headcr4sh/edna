# EDSM (www.edsm.net)

E.D.N.A. asks the [Elite Dangerous Star Map](https://www.edsm.net) about
systems, bodies, stations, markets and commanders, and - if the player
switches it on - hands the journal over to their EDSM travel log. This file
records the rules E.D.N.A. must keep there, where they are written down, and
where E.D.N.A. keeps them.

## Registration

No registration of the application is needed. Players who want their travel
log kept enter their own API key from <https://www.edsm.net/en/settings/api>.

## Where the rules are written down

- **API overview** - <https://www.edsm.net/en/api> and the pages it links:
  - System API: <https://www.edsm.net/en/api-system-v1>
  - Systems API: <https://www.edsm.net/en/api-v1>
  - Commander API: <https://www.edsm.net/en/api-commander-v1>
  - Logs API (with the published rate limit): <https://www.edsm.net/en/api-logs-v1>
  - Journal API: <https://www.edsm.net/en/api-journal-v1>
- **How EDSM handles each journal event** - <https://github.com/EDSM-NET/Journal-Events>

When the documents and this file disagree, the documents win: update this
file.

## What E.D.N.A. asks and sends

| Endpoint | For | Code |
|---|---|---|
| `GET /api-system-v1/bodies` | system map | `lib/edsm/edsm_api.dart` |
| `GET /api-v1/sphere-systems` | galaxy map, systems around the player | `lib/edsm/edsm_api.dart` |
| `GET /api-system-v1/stations`, `/stations/market` | cargo prices (4 markets at most) | `lib/edsm/edsm_api.dart`, `lib/cargo/cargo_service.dart` |
| `GET /api-v1/systems`, `/api-v1/system` | galaxy map search and details | `lib/data/direct_fetchers.dart` |
| `GET /api-commander-v1/get-ranks`, `/api-logs-v1/get-position` | commander look-ups | `lib/data/direct_fetchers.dart`, `lib/chat/commander_info.dart` |
| `GET /api-commander-v1/get-credits` | checking that the key is the player's | `lib/edsm/edsm_account.dart` |
| `GET /api-journal-v1/discard`, `POST /api-journal-v1` | journal upload | `lib/edsm/edsm_journal_upload.dart` |

Only the instance in server mode talks to EDSM (`ExternalAccess`); clients ask
their server.

## The rules, and where E.D.N.A. keeps them

### Keep within the rate limit
*Logs API page; `X-Rate-Limit-*` headers on every answer.* Requests are
limited per user - the documented figure is 360 an hour, about one every ten
seconds; going over is answered with `429`. EDSM tells in
`X-Rate-Limit-Limit`, `-Remaining` and `-Reset` how much is left.

- `EdsmThrottle` (`lib/edsm/edsm_throttle.dart`) takes every request of
  E.D.N.A. to `*.edsm.net`: at least 1 s apart, the rest spread over the reset
  time once 20 or fewer are left, nothing after a `429` until `Retry-After`
  (else the reset, else a pause of 1 min doubling to 30 min). Requests which
  would wait longer than 15 s fail at once and fall back to the cache.

### Spare EDSM needless requests
- Answers are cached: bodies and nearby systems 7 days, stations 1 day,
  markets 1 hour (`EdsmCache`, `lib/edsm/edsm_api.dart`); searches 1 day,
  system details 7 days, commanders 1 hour, positions 5 min (`RemoteData`,
  `lib/data/remote_data.dart`). Stale answers are shown when EDSM fails.
- Bodies and nearby systems are asked for once per system entered, not while
  the journal is replayed.

### Journal API: skip what EDSM discards
*Journal API page.* `GET /api-journal-v1/discard` lists the events EDSM does
not want; "for any events in that list, it is not necessary to make a call to
EDSM".

- The list is fetched before the first batch; listed events are left out of
  every batch (`EdsmJournalUpload`).

### Journal API: identify the software and the game
*Journal API page.* `fromSoftware`, `fromSoftwareVersion` (and the game's
`fromGameVersion`, `fromGameBuild`) go with every upload; `apiKey` and
`commanderName` tie it to the account.

- `fromSoftware=E.D.N.A.`, `fromSoftwareVersion` = the version of
  `pubspec.yaml`; game version and build from `Fileheader`/`LoadGame`.
- Every request carries `User-Agent: E.D.N.A./<version>`, nothing about the
  player.

### Journal API: transient state
*Journal API page.* Events sent in batches carry the state the game was in
(`_systemAddress`, `_systemName`, `_systemCoordinates`, `_marketId`,
`_stationName`, `_shipId`).

- Filled in per event as of when it happened (`EdsmJournalUpload._track`).

### Only the player's own commander, only with consent, no beta
Not all written down by EDSM, but what keeps E.D.N.A. from sending what it
should not:

- Off until the player switches "Send Journal to EDSM" on; only events after
  that moment (`edsm.sendDataSince`).
- The key is used only once EDSM confirmed it belongs to the commander of the
  journal (`get-credits`, `EdsmAccount`).
- Nothing of a beta of the game.
- Batches of at most 50 events, 30 s apart, at most one at a time; failures
  are retried with a pause of 30 s doubling to 15 min.

## Known gaps

Found on 2026-12-09, not fixed yet:

1. **Replayed events are sent again.** The journal is replayed from the start
   of the session whenever E.D.N.A. starts; the upload filters only by the
   opt-in time, so every restart sends the session again. Inara keeps a
   "sent until" time for this (`inara.sentUntil`), EDDN a maximum age.
2. **Legacy game data is not excluded**, only beta (EDDN excludes both).
3. **The API key can end up in debug logs**: `get-credits`, `get-ranks` and
   `get-position` carry it in the query string, and errors with the URL are
   printed.
4. **Refused batches count as delivered**: any answer other than `100` and
   `203` drops the batch; per-event results are not looked at.
5. **The discard list is fetched once per run** and never refreshed.
6. **The saved queue does not remember its commander**: after a restart it
   is sent under whoever the journal names then.
7. **Chat triggers look-ups**: every commander who writes in chat is looked
   up (`get-ranks`), throttled and cached for an hour.

## Changing anything here

Before changing how E.D.N.A. talks to EDSM, read the documents above again and
keep this file up to date.
