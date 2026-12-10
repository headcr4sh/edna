# Spansh (spansh.co.uk)

E.D.N.A. asks [Spansh](https://spansh.co.uk) for the nearest services, the
best nearby selling prices, where to buy what a construction site needs,
the nearest scoopable star and neutron routes.
This file records how E.D.N.A. uses it and the rules it keeps.

## Registration

None. The API is used without a key.

## Where the rules are written down

Spansh publishes **no API documentation and no usage rules**: the API is the
one its website uses, unofficial and undocumented. What E.D.N.A. does follows
the website and other open-source clients, and was checked live on
2026-12-08.

- Website: <https://spansh.co.uk>
- Source of the website: <https://github.com/spansh/spansh-website>

Should Spansh publish rules, they win: update this file.

## What E.D.N.A. asks

| Endpoint | For | Code |
|---|---|---|
| `POST /api/stations/search` | nearest services, nearby selling prices, where to buy for colonisation (market `supply`, `has_large_pad` / `medium_pads`; checked live 2026-12-10) | `lib/data/direct_fetchers.dart`, `lib/galaxy_map/service_search.dart`, `lib/cargo/nearby_prices.dart` |
| `POST /api/systems/search` | nearest scoopable star | same |
| `POST /api/route` + `GET /api/results/{job}` | neutron route of the planner | `lib/data/direct_fetchers.dart`, `lib/status/session_storage.dart` |

`/api/generic/route` and `/api/fleetcarrier/route` are defined but not used.
Nothing about the player goes there - no commander, no key - only systems and
search criteria. Only the instance in server mode asks (`ExternalAccess`);
clients ask their server.

## The rules E.D.N.A. keeps

Without published rules, the ones every polite client keeps:

### Identify the software
- Every request carries `User-Agent: E.D.N.A./<version> (+<contact URL>)`
  (`ednaUserAgent`, `lib/version.dart`), nothing about the player; the
  version never reads `undefined`.

### Ask as rarely as possible
- Answers are cached: station searches 30 min, system searches 1 day, routes
  6 h (`RemoteData`, `lib/data/remote_data.dart`); a stale answer is shown when
  Spansh fails.
- The same question asked again while it is being answered is not sent a
  second time: it waits for the first answer (`RemoteData.get`).
- Searches run when the player opens the search, taps or opens a
  commodity of a construction site, not in the background.

### Ask one thing at a time
- Requests start at least 1 s apart (`RateLimiter`,
  `lib/network/rate_limiter.dart`, the one limiter of every service).
- After `429` or `503` Spansh is not asked again for 1 min, doubling up to
  30 min while it keeps answering so - or until the time of its
  `Retry-After` (seconds or an HTTP date, at most a day), if that is later. Requests meanwhile fail at once and
  fall back to the cache.

### Poll route jobs gently
- A route job is first polled after 2 s; the wait grows by half each time
  up to 10 s, and is at least as long as a `Retry-After`. After 3 minutes the
  job is given up.
- `/api/results/{job}` answers `404` for a job it does not know. A new job
  may not be known for a moment, so a `404` is tried again, but three in a
  row end the wait (`DirectFetchers.spanshUnknownJobPolls`).
- Failures are not retried automatically.
- Errors name the host and the status, never the whole address.

## Known gaps

Found on 2026-12-09; what remains on 2026-12-10:

1. **The fields of the galaxy plotter are not verified**: `/api/generic/route`
   is defined but not used, and its form has not been checked against the
   website.

## Changing anything here

The API can change without notice: check an endpoint against the website
before relying on it, and keep this file up to date.
