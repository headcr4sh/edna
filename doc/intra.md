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
| `POST /intra/api/` | bounty hunting page | `lib/intra/intra_lookup.dart`, `lib/intra/intra_model.dart`, `lib/data/direct_fetchers.dart` |

Only systems and search criteria go there, nothing about the player. Only the
instance in server mode asks (`ExternalAccess`).

## The rules E.D.N.A. keeps

- Every request carries `User-Agent: E.D.N.A./<version>`.
- Answers are cached for an hour (`RemoteData`, `DataKind.intraSearch`) -
  the data changes no more often.
- Searches run only while the bounty hunting page is open.

## Known gaps

Found on 2026-12-09, not fixed yet:

1. **A new search on every jump** while the page is open: the coordinates
   change, so the hourly cache never hits.
2. **No backoff and no `Retry-After` handling.**

## Changing anything here

Before changing how E.D.N.A. talks to I.N.T.R.A., read the API page again and
keep this file up to date.
