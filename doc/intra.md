# I.N.T.R.A. (iniv.space)

E.D.N.A. asks [I.N.T.R.A.](https://iniv.space/intra/) for good pairs of
mission and target systems for bounty hunters near the player. This file
records how E.D.N.A. uses it and the rules it keeps.

## Registration

None. The API is used without a key.

## Where the rules are written down

- **API page** - <https://iniv.space/intra/api/>: a `POST` with a JSON body
  that carries the required `ver`; `405` and `422` for wrong requests;
  `{"ver": 1}` alone is a health check. The data is a snapshot updated hourly.
- **Release thread** -
  <https://forums.frontier.co.uk/threads/i-n-t-r-a-a-utility-for-bounty-hunters-to-find-useful-mission-target-system-pairs-and-enjoy-interesting-bounty-statistics.609762/>

No rate limits are published. Should I.N.T.R.A. publish rules, they win:
update this file.

## What E.D.N.A. asks

| Endpoint | For | Code |
|---|---|---|
| `POST /intra/api/` | system map, while the activity is hunting | `lib/intra/hunting_search.dart`, `lib/intra/intra_lookup.dart`, `lib/intra/intra_model.dart`, `lib/data/direct_fetchers.dart` |

Only systems and search criteria go there, nothing about the player. Only the
instance in server mode asks (`ExternalAccess`).

## The rules E.D.N.A. keeps

- Every request carries `User-Agent: E.D.N.A./<version> (+<contact URL>)`
  (`ednaUserAgent`, `lib/version.dart`).
- Answers are cached for an hour (`RemoteData`, `DataKind.intraSearch`) -
  the data changes no more often. The same question asked again while it is
  being answered is not sent a second time.
- Searches run only while the system map is open and the activity is hunting
  (`HuntingSearch`). Looking at another system starts none, and a jump does not
  start a new search until the player is more than a quarter of the search
  radius (50 ly with no radius) from where the last one was made
  (`intraSearchAgainLy`); the list names that place, and the distances are
  from there.
- Requests start at least 1 s apart (`RateLimiter`,
  `lib/network/rate_limiter.dart`, the one limiter of every service).
- After `429` or `503` I.N.T.R.A. is not asked again for at least the time
  of its `Retry-After` (seconds or an HTTP date); at least 1 min, doubling up
  to 30 min while it keeps answering so, and for a `Retry-After` of a day
  at most. Requests meanwhile fail at once and
  fall back to the cache.

## Known gaps

None known on 2026-12-10 (the gaps found on 2026-12-09 - a new search on
every jump, no backoff and no `Retry-After` handling - are fixed).

## Changing anything here

Before changing how E.D.N.A. talks to I.N.T.R.A., read the API page again and
keep this file up to date.
