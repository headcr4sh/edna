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
- **Nightly dumps** - <https://www.edsm.net/en/nightly-dumps>

When the documents and this file disagree, the documents win: update this
file.

## What E.D.N.A. asks and sends

| Endpoint | For | Code |
|---|---|---|
| `GET /api-system-v1/bodies` | system map and Explore | `lib/edsm/edsm_api.dart` |
| `GET /api-v1/sphere-systems` | galaxy map, systems around the player | `lib/edsm/edsm_api.dart` |
| `GET /api-system-v1/stations`, `/stations/market` | cargo prices (4 markets at most) | `lib/edsm/edsm_api.dart`, `lib/cargo/cargo_service.dart` |
| `GET /api-v1/systems`, `/api-v1/system` | galaxy map search and details | `lib/data/direct_fetchers.dart` |
| `GET /api-commander-v1/get-ranks`, `/api-logs-v1/get-position` | commander look-ups, only of a commander the player opens (not of everyone in chat) | `lib/data/direct_fetchers.dart`, `lib/chat/commander_info.dart` |
| `GET /api-commander-v1/get-credits` | checking that the key is the player's | `lib/edsm/edsm_account.dart` |
| `GET /api-journal-v1/discard`, `POST /api-journal-v1` | journal upload | `lib/edsm/edsm_journal_upload.dart` |
| `GET /dump/systemsWithCoordinates.json.gz` (about 4 GB), `/dump/systemsWithCoordinates7days.json.gz` | the star catalogue: systems around the player without API requests | `lib/galaxy_map/star_catalogue.dart` |

Only the instance in server mode talks to EDSM (`ExternalAccess`); clients ask
their server.

## The rules, and where E.D.N.A. keeps them

### Keep within the rate limit
*Logs API page; `X-Rate-Limit-*` headers on every answer.* Requests are
limited per user - the documented figure is 360 an hour, about one every ten
seconds; going over is answered with `429`. EDSM tells in
`X-Rate-Limit-Limit`, `-Remaining` and `-Reset` how much is left.

- `edsmNearbyLimiter` handles `/api-v1/sphere-systems` and `edsmLimiter` handles other EDSM API requests. Each tracks its own rate and pauses. A `503` during the nearby search therefore pauses only that search.
- Each limiter spaces requests at least 1 s apart and spreads them over the reset time once 20 or fewer are left. A `429` or `503` starts a pause of 1 min that doubles up to 30 min, with a later `Retry-After` or reset taking precedence. Requests that would wait longer than 15 s fall back to the cache.

### Spare EDSM needless requests
- Answers are cached: bodies and nearby systems 7 days, stations 1 day,
  markets 1 hour (`EdsmCache`, `lib/edsm/edsm_api.dart`); searches 1 day,
  system details 7 days, commanders 1 hour, positions 5 min (`RemoteData`,
  `lib/data/remote_data.dart`). Stale answers are shown when EDSM fails.
  What EDSM says of the player's own commander depends on whether their
  key went along: answers with it are kept apart from those without, under
  a hash of the key (`DirectFetchers.cacheScope`).
- Refusals (HTTP 4xx but 408 and 429) are cached like answers, for as long,
  and the request is not sent again meanwhile (`ResponseCache.refuse`,
  `Refused`, `lib/network/response_cache.dart`).
- Whose the key is (`get-credits`) is cached for 8 hours, also over a
  restart, under a hash of the key - yes, no, and refusals (HTTP 4xx, `msgnum`
  2xx) alike (`EdsmAccount.checkTtl`). The player tapping the check, or EDSM
  refusing an upload as not the commander's, asks again.
- Outside journal replay, the server starts the destination body lookup at `StartJump` or when `CarrierLocation` confirms a ride on the commander's carrier. It reuses the result on arrival, even if the request is still in progress. The jump display estimates scan and efficient mapping payouts for the bodies EDSM lists. Visit dates and remaining tasks come from the local database and are never sent to EDSM.
- When the player opens System Map for a different Galaxy Map selection, the server looks up its bodies through the same EDSM cache and rejects answers with a conflicting system address. Nearby systems are requested on arrival. With the star catalogue downloaded, nearby systems are requested only if the catalogue cannot be read.
- EDSM body measurements fill gaps in the displayed system map. Only local journal observations enter the [scan tables in galaxy.db](galaxy-scans.md). Scan, mapping, Codex and analysis progress belong to the active commander.
- Empty and incomplete body lists are reused for 15 minutes. Explore uses the same lookup as the system map. It distinguishes an unlisted system from a listed system with no body scans and detects gaps from the body count or from journal scans of bodies absent from the EDSM list.
- During a jump, Explore shows the number of bodies listed by EDSM. It compares that number with a total only when the commander's journal confirms one. Before the discovery scan, the progress circle shows the scanner prompt. EDSM data can already supply mapping targets and [astronomical curiosities](astronomical-curiosities.md). The journal takes precedence as scans arrive.

### Caspian Explorer

The jump display and fuel forecast use the [EDSM outfitting data for the 8A Mk II Supercharge Optimised FSD](https://www.edsm.net/en/faq/outfitting/index/compareWith/1322/id/4/name/Core%2BInternal/sub/FSD%2BHousing). Its fuel limit is 6.8 tonnes per jump and its fuel exponent is 2.5025. These two constants require no network request.

### Nightly dumps: download once, then only what is new
*Nightly dumps page.* EDSM publishes the systems it knows as files made once
a night, for tools which would otherwise ask the API again and again.

- The dump of all systems is downloaded only when the player asks for it in
  the settings (EDSM > Star catalogue), once; a download cut short goes on
  with a `Range` request where it stopped instead of starting over - only
  if it is still the same dump (`If-Range`, with the date EDSM gave when the
  download started); a newer one is downloaded whole. A download which
  stalls for a minute is given up, and gone on with next time; a dump which
  cannot be read is downloaded anew (`StarCatalogue.install`).
- Afterwards only the dump of the last seven days, a few MB, at most once a
  day - checked at the start and every hour, once the newest dump in the
  catalogue is a day old, with `If-Modified-Since`: until EDSM made a newer
  one, it answers `304` and nothing is downloaded. A download which failed
  is tried again after an hour, then twice as long each time, up to a day
  (`StarCatalogue.updateIfDue`).
- The dumps go through `edsmLimiter` too, with `ednaUserAgent`.
- The dump adds system addresses, names and positions to `galaxy.db` in
  batches. Nearby API results and both system dumps skip addresses already in
  that database. Only visits read from the journal add to the travel history.

### Journal API: skip what EDSM discards
*Journal API page.* `GET /api-journal-v1/discard` lists the events EDSM does
not want; "for any events in that list, it is not necessary to make a call to
EDSM".

- The list is fetched before the first batch and again once it is 24 h old
  (while EDSM cannot tell, the old list is kept and asked for again an hour
  later); listed events are left out of every batch (`EdsmJournalUpload`).

### Journal API: what EDSM answers
*Journal API page; how EDMarketConnector reads it.* `msgnum` of the answer
and of every event in its `events`: 1xx taken (101-104: known already), 2xx
the request refused (203: name and key do not belong together), 3xx and 4xx
the event refused, 5xx taken and kept by EDSM for later.

- 1xx and 5xx count as delivered; events refused one by one (3xx, 4xx) and
  batches refused as a whole (2xx but 203) are logged and dropped - sending
  them again would only be refused again.
- 203: the events of that commander are dropped and the key checked again.
- HTTP errors, `429`, timeouts and answers that cannot be read keep the batch;
  it is tried again with a pause of 30 s doubling to 15 min (longer if EDSM
  said so in a `429`).
- An answer which is no verdict on the batch, but would come again - a
  `msgnum` 3xx or 4xx for all of it, an answer that is no JSON or has no
  `msgnum`, an HTTP 4xx but 400, 408, 413 and 429 - is believed after
  `maxUnclearAnswers` (5) in a row: the batch is dropped instead of holding
  up all after it. EDSM not reached, or failing (HTTP 5xx), is waited for.
- What was sent is taken out of the queue by itself, not by its place: the
  queue may be emptied (switched off) or lose its oldest while EDSM is
  asked.

### Journal API: identify the software and the game
*Journal API page.* `fromSoftware`, `fromSoftwareVersion` (and the game's
`fromGameVersion`, `fromGameBuild`) go with every upload; `apiKey` and
`commanderName` tie it to the account.

- `fromSoftware=E.D.N.A.`, `fromSoftwareVersion` = the version of
  `pubspec.yaml` (`ednaServiceVersion`: `0.0.0-unknown` for a build without
  one); game version and build from `Fileheader`/`LoadGame`.
- Every request carries `User-Agent: E.D.N.A./<version>`, nothing about the
  player.

### Journal API: transient state
*Journal API page.* Events sent in batches carry the state the game was in
(`_systemAddress`, `_systemName`, `_systemCoordinates`, `_marketId`,
`_stationName`, `_shipId`).

- Filled in per event as of when it happened (`EdsmJournalUpload._track`).

### Only the player's own commander, only with consent, nothing twice
Not all written down by EDSM, but what keeps E.D.N.A. from sending what it
should not:

- Off until the player switches "Send Journal to EDSM" on; only events after
  that moment (`edsm.sendDataSince`).
- Nothing twice: the journal is replayed from the start of the session
  whenever E.D.N.A. starts. The newest event EDSM got (or refused) is kept as
  "sent until" (`edsm.sentUntil`, like `inara.sentUntil`); on a
  replay nothing at or before it - or before the newest event still waiting
  - is taken again.
- Every waiting event is kept with its commander, also over a restart, and
  is sent only under that commander, with the key EDSM confirmed is theirs
  (`get-credits`, `EdsmAccount`). Events of a commander without such a key
  are dropped, never sent with another key; events saved before the
  commander was kept are dropped too.
- A batch EDSM refuses - `msgnum` 2xx, or HTTP 400 and 413 - is dropped, not
  sent again (`EdsmJournalUpload._post`).
- Nothing of a beta or of the legacy game (before 4.0), as with EDDN.
- Batches of at most 50 events of one commander, at most one at a time: 30 s
  apart, 10 s while full batches wait (`batchGap`) - also for what E.D.N.A.
  catches up on when it starts during a session.

### Keep the key safe, and out of logs
- The key is kept in the credential store of the system, never in plain
  text (`Secrets`, `lib/secrets/`; see `frontier.md` for the stores).
- `LoggingClient` (`lib/debug/logging_client.dart`) replaces `apiKey` and
  other secrets by `***` in the addresses, bodies and error messages it logs,
  and in what goes to the error log.
- Errors of `lib/edsm/` are logged through `redactError`; `RateLimited`
  names no address.

## Known gaps

As of 2026-12-12:

1. **Refusals are only logged**: the player sees nothing of events or
   batches EDSM refused, only the count of those it took.
2. **Star catalogue gaps**: a catalogue not updated for more than seven days
   misses the systems EDSM learned in between, until it is downloaded anew.

## Changing anything here

Before changing how E.D.N.A. talks to EDSM, read the documents above again and
keep this file up to date.
