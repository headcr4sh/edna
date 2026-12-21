# Raven Colonial (ravencolonial.com)

[Raven Colonial](https://ravencolonial.com) is where commanders plan
colonised systems and supply construction sites together. The colonisation
page links to the Raven Colonial project of a construction site the player
docked at when Raven tracks it. The player can register an unlinked depot
from the same place. The material figures on the page come from the game.

## Registration

Looking up an existing project needs no key or account. Players enter their
own API key from the Raven Colonial account settings to register a depot or
enable construction sync. E.D.N.A. keeps it in the system credential store
and checks the account's commander before sending any construction data.

## Where the rules are written down

- **API reference** - <https://ravencolonial.net/openapi/v1.json> (OpenAPI);
  the website's own client is <https://github.com/njthomson/RavenColonialWeb>.
- **API behaviour** - <https://ravencolonial.space/about>. See also the
  [EDMC plugin's journal-to-API mapping](https://github.com/Fenris159/ravencolonial_edmc/blob/main/docs/ACTION_MAP_API_FLOWS.md)
  and Raven Colonial's advice to use one construction uploader at a time.
- **Support** - through the SrvSurvey GitHub and Discord, linked from the
  site.

No numeric rate limits are listed in the API overview.
Should Raven Colonial publish rules, they win: update this file.

## What E.D.N.A. asks and sends

| Endpoint | For | Code |
|---|---|---|
| `GET /api/System/{systemAddress}/{marketId}` | find the project ID for the link and upload destination | `lib/colonisation/raven_colonial.dart`, `lib/data/direct_fetchers.dart`, `lib/colonisation/raven_colonial_sync.dart` |
| `GET /api/cmdr/` | identify the commander of an API key using `rcc-key` | `lib/colonisation/raven_colonial_sync.dart` |
| `PATCH /api/project/{buildId}` | current depot snapshot and remaining materials | `lib/colonisation/raven_colonial_sync.dart` |
| `POST /api/project/{buildId}/contribute/{cmdr}` | delivery history for that commander | `lib/colonisation/raven_colonial_sync.dart` |
| `GET /api/v2/system/{systemAddress}/architect` and `/sites` | list eligible plans for an explicit registration | `lib/colonisation/raven_colonial_sync.dart` |
| `PUT /api/project` | create a project or link a selected plan after confirmation | `lib/colonisation/raven_colonial_sync.dart` |

The public project lookup sends the system's `SystemAddress` and the depot's
`MarketID` from the journal. `404` normally means there is no active project.
The reply can also identify a finished project, which blocks registration of
another project at the same depot. Only the instance in server mode sends
requests (`ExternalAccess`).

Construction sync is off by default. Once enabled, the server uses live
`ColonisationConstructionDepot` and `ColonisationContribution` events from
the current Live galaxy commander at their docked site. Opening the depot
provides the absolute counts from the game. E.D.N.A. updates only projects
Raven already resolves by system address and depot market ID. It sends
the remaining quantities, total required and depot snapshot in a partial
PATCH, using Raven's project ETag when present. Receipts post the delivered
quantities to `/contribute`. The two flows keep required materials and
delivery attribution in sync without subtracting deliveries twice.

Uploads require the verified key and the same journal commander at send time.
The key is sent only to the API host on authenticated requests. Project
lookups are anonymous. No Frontier API access is needed. Depot completion
and failure flags travel with the journal snapshot.

Registration is a separate, manual action. The server verifies the
commander's Raven key and takes the system address, market ID and remaining
materials from its own tracked depot. It uses the chosen build type or the
still-unlinked Raven plan and checks the location again before writing.
Only the system architect can create a project where Raven already names
an architect. Other commanders can link eligible orbital plans. Build
types come from the Raven Colonial website's published catalogue on GitHub,
cached for a day. A successful response immediately supplies the Raven
link. An uncertain write is never retried automatically.

## The rules E.D.N.A. keeps

- Every request carries `User-Agent: E.D.N.A./<version> (+<contact URL>)`
  (`ednaUserAgent`, `lib/version.dart`).
- Public lookups use only active sites whose system is known. Sync looks
  up the active project when a new depot snapshot needs sending and
  reuses recent lookups for contribution history.
- Answers - also "no project" - are cached for 5 minutes (`RemoteData`,
  `DataKind.ravenProject`); the same question asked again while it is being
  answered is not sent a second time. When Raven Colonial cannot be reached,
  an older answer is shown.
- The current view asks for and caches just the project ID. The server
  still returns the summary fields to older connected clients that ask for
  them. Notes and Discord links stay at Raven Colonial.
- Reads and uploads share a limiter. Requests start at least 2 s apart;
  after `429` or `503` Raven Colonial is
  not asked again for at least its `Retry-After` (a day at most), at least
  1 min, doubling up to 30 min while it keeps answering so; the same after
  any other 5xx (`RateLimiter`, `lib/network/rate_limiter.dart`,
  `DirectFetchers._ravenProject`). Successful requests end the doubling.
- Replayed journal events are for local state only. The sync coalesces
  pending depot snapshots and remembers recent deliveries in the run.
  It waits out explicit throttling. Delivery POSTs whose outcome is
  uncertain after transport and server errors are not retried. Pending
  updates are held in memory and discarded if sync is turned off.
- Live galaxy only: nothing of a beta, of the legacy game (before 4.0), of an
  Operation or of CQC (`GameModeChange`, game 4.5); the docked site is
  forgotten when the mode changes (`JournalGame`,
  `lib/player_journal/journal_game.dart`).

## Known gaps

Raven does not document an idempotency key for delivery POSTs. Players use
one Raven Colonial uploader per commander to avoid duplicate history rows.

## Changing anything here

Before changing how E.D.N.A. talks to Raven Colonial, read the API reference
again and keep this file up to date.
