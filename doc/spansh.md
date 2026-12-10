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
- Every request carries `User-Agent: E.D.N.A./<version>`, nothing about the
  player.

### Ask as rarely as possible
- Answers are cached: station searches 30 min, system searches 1 day, routes
  6 h (`RemoteData`, `lib/data/remote_data.dart`); a stale answer is shown when
  Spansh fails.
- Searches run when the player opens the search, taps or opens a
  commodity of a construction site, not in the background.

### Poll route jobs gently
- A route job is polled every 2 s for at most 3 minutes, then given up.
- Failures are not retried automatically.

## Known gaps

Found on 2026-12-09, not fixed yet:

1. **No rate limit and no de-duplication**: unlike EDSM, nothing spaces the
   requests to Spansh, and identical requests at the same time each go out.
2. **Fixed polling** every 2 s without backoff; `404` is taken as "still
   working" until the 3 minutes are up.
3. **No `Retry-After` handling** for `429`/`503`.
4. **The `User-Agent` has no contact address** and can read
   `E.D.N.A./undefined` when the build has no version name.
5. **The fields of the galaxy plotter are not verified.**

## Changing anything here

The API can change without notice: check an endpoint against the website
before relying on it, and keep this file up to date.
