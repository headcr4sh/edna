# Raven Colonial (ravencolonial.com)

[Raven Colonial](https://ravencolonial.com) is where commanders plan
colonised systems and supply construction sites together. On the
colonisation page E.D.N.A. shows the project Raven Colonial tracks for a
construction site the player docked at: what its commanders still count as
needed, what the player took on there, and a link to the project. This file
records how E.D.N.A. uses it and the rules it keeps.

## Registration

None. Looking up a project needs no key and no account.

## Where the rules are written down

- **API reference** - <https://ravencolonial.net/openapi/v1.json> (OpenAPI);
  the website's own client is <https://github.com/njthomson/RavenColonialWeb>.
- **Support** - through the SrvSurvey GitHub and Discord, linked from the
  site.

No terms of use and no rate limits are published (checked 2026-12-10).
Should Raven Colonial publish rules, they win: update this file.

## What E.D.N.A. asks

| Endpoint | For | Code |
|---|---|---|
| `GET /api/System/{systemAddress}/{marketId}` | the project of a construction site, colonisation page | `lib/colonisation/raven_colonial.dart`, `lib/data/direct_fetchers.dart`, `lib/status/colonisation_page.dart` |

The request names the site only: its system's `SystemAddress` and its
`MarketID`, both from the `Docked` event. `404` means no project is tracked
there and is not an error. Nothing about the player is sent: no commander
name, no key (the `rcc-cmdr0`/`rcc-key` headers are never set). The player's
commander name is only compared with the project's list on the device, to
show what they took on. Only the instance in server mode asks
(`ExternalAccess`).

Nothing is written to Raven Colonial. Its API invites tools that read
`ColonisationContribution` to report deliveries; E.D.N.A. does not, unless
that is added later as an opt-in with its own rules here.

## The rules E.D.N.A. keeps

- Every request carries `User-Agent: E.D.N.A./<version> (+<contact URL>)`
  (`ednaUserAgent`, `lib/version.dart`).
- Only active sites whose system is known are looked up, once each time the
  colonisation page shows them.
- Answers - also "no project" - are cached for 5 minutes (`RemoteData`,
  `DataKind.ravenProject`); the same question asked again while it is being
  answered is not sent a second time. When Raven Colonial cannot be reached,
  an older answer is shown.
- Only the fields shown are kept (`ravenProjectFields`): commanders' notes
  and Discord links stay at Raven Colonial, and of linked carriers only the
  names.
- Requests start at least 2 s apart; after `429` or `503` Raven Colonial is
  not asked again for at least its `Retry-After` (a day at most), at least
  1 min, doubling up to 30 min while it keeps answering so; the same after
  any other 5xx (`RateLimiter`, `lib/network/rate_limiter.dart`,
  `DirectFetchers._ravenProject`). An answer - a project, or `404` for
  none - ends the doubling.
- What it shows is named as Raven Colonial's count, next to the game's own
  figures, and links to the project.

## Known gaps

None known on 2026-12-10.

## Changing anything here

Before changing how E.D.N.A. talks to Raven Colonial, read the API reference
again and keep this file up to date.
