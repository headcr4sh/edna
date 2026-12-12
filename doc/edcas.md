# EDCAS (edcas.de)

EDCAS - Elite Dangerous Commander Assistant System: a galaxy database built
from the journals of commanders and from EDDN (systems, stations, markets,
modules, factions, exobiology, trade routes, statistics), provided and
supported by the squadron Legion LXVI: <https://edcas.de/>.

On the local news page E.D.N.A. shows, if the player allowed it, when the
system they are in ticked last and when EDCAS expects its next tick. The
links page (Help > Links, `lib/help/links.dart`) points players to the site,
and to EDCAS's per-system tick countdown <https://edservertick.de/> (made by
EDCAS from its data and EDDN; link only, nothing is fetched from it).
This file records how E.D.N.A. uses it and the rules it keeps.

## Registration

None. The API needs no key and no account.

## Where the rules are written down

- **No public API documentation.** The API is the one the EDCAS desktop
  client uses, `crates/client/src/api_client.rs` and the types in
  `crates/common/src/api.rs` of <https://github.com/arne-fuchs/edcas-client>
  (read 2026-12-12, release c6f1972, Apache-2.0). It is not offered to
  other tools, nor closed to them.
- **robots.txt** (<https://edcas.de/robots.txt>) allows everyone with a
  `Crawl-delay` of 5 s, and tells of the load automated visitors cause:
  every system and station page is rendered on the server with several
  queries behind it. E.D.N.A. never reads those pages, only the API, and
  keeps the delay there too.
- **Support** - the EDCAS Discord and the issues of the client repository,
  both linked from the site.

No terms of use and no rate limits are published (checked 2026-12-12); the
API sends no rate limit headers. Should EDCAS publish rules or ask E.D.N.A.
to stop, they win: update this file, or remove the feature. Asking the
operators on their Discord whether this use is welcome is still open.

## What E.D.N.A. asks

| Endpoint | For | Code |
|---|---|---|
| `GET /api/v1/systems/{systemAddress}/tick-prediction` | last and next tick of the current system, local news page | `lib/edcas/edcas.dart`, `lib/data/direct_fetchers.dart`, `lib/status/local_news_page.dart` |

The request names the system only: its `SystemAddress` from the journal.
`404` (a system EDCAS has no readings of) and the answer `null` (too few
ticks seen there to tell) mean nothing to show, and are no errors. Nothing
about the player is sent. Only the instance in server mode asks
(`ExternalAccess`).

Nothing is written to EDCAS. Its client uploads journal events to
`POST /api/v1/journal/event(s)` with its own privacy filter; E.D.N.A. does
not - EDCAS also reads EDDN, which E.D.N.A. can send to (see `eddn.md`).

## The rules E.D.N.A. keeps

- **Off until the player switches it on** (Preferences > EDCAS,
  `EdnaAppSettings.edcasFetchData`, kept on the server). While it is off,
  nothing is sent (`DirectFetchers._edcasTick`) and the page asks nothing;
  clients learn the switch from their server (the `edcas` state section).
- Every request carries `User-Agent: E.D.N.A./<version> (+<contact URL>)`
  (`ednaUserAgent`, `lib/version.dart`), and gives up after 15 s.
- Only the system the player is in is looked up, once each time the local
  news page shows it.
- Answers - also "nothing known" - are cached for 30 minutes (`RemoteData`,
  `DataKind.edcasTick`); the same question asked again while it is being
  answered is not sent a second time. When EDCAS cannot be reached, an older
  answer is shown.
- Only the fields shown are kept (`edcasTickFields`).
- Requests start at least 5 s apart (the `Crawl-delay`); after `429` or
  `503` EDCAS is not asked again for at least its `Retry-After` (a day at
  most), at least 1 min, doubling up to 30 min while it keeps answering so;
  the same after any other 5xx (`RateLimiter`,
  `lib/network/rate_limiter.dart`). An answer ends the doubling.
- What it shows is named as EDCAS's estimate, with how it was made (from
  the ticks it detected in the influence readings commanders sent it, and
  how many), and links to the system at EDCAS (`/system/{systemAddress}`).

## Known gaps

- The operators have not been asked yet whether they welcome other tools
  using the API (see above).
