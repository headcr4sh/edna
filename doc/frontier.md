# Frontier (auth.frontierstore.net, companion.orerve.net)

E.D.N.A. logs the player in with their Frontier account and asks the
Companion API (CAPI) for their profile, the market of the station they docked
at, their fleet carrier and the community goals. It also reads the server
status and Galnet. This file records the rules E.D.N.A. must keep there, where
they are written down, and where E.D.N.A. keeps them.

## Registration

The CAPI needs a client id, which a developer registers with Frontier
(<https://auth.frontierstore.net/client/signup>, Frontier account needed).
Each player logs in themselves; E.D.N.A. never sees their password.

## Where the rules are written down

- **OAuth2 instructions** -
  <https://hosting.zaonce.net/docs/oauth2/instructions.html>: scopes
  (`auth capi`), PKCE, when a client secret is needed (only without PKCE).
- **Developer Zone** - <https://user.frontierstore.net/developer/docs> (login
  needed): the terms the client id was granted under.
- **Community notes** -
  <https://github.com/EDCD/FDevIDs/blob/master/Frontier%20API/FrontierDevelopments-oAuth2-notes.md>
  and the CAPI client of EDMarketConnector
  (<https://github.com/EDCD/EDMarketConnector/blob/main/companion.py>): the
  Live, Legacy and beta hosts, how often the endpoints are worth asking.
- **Server status, Galnet, news and update notes** - no published rules.
  E.D.N.A. asks the CMS for one page at a time, caches it for an hour (the
  news) or 15 minutes (Galnet), and links every article to its page on
  elitedangerous.com.

When the documents and this file disagree, the documents win: update this
file.

## What E.D.N.A. asks

| Endpoint | For | Code |
|---|---|---|
| `auth.frontierstore.net` `/auth`, `/token`, `/decode`, `/me` | login, refresh, who is logged in | `lib/frontier/frontier_oauth.dart`, `lib/frontier/frontier_auth.dart` |
| `companion.orerve.net` `/profile` (5 min), `/market` (2 min), `/fleetcarrier` (15 min), `/communitygoals` (30 min) | profile, market, carrier, goals - cached for the time given | `lib/frontier/capi.dart`, `lib/frontier/capi_service.dart` |
| `ed-server-status.orerve.net` | server status | `lib/ed_server_status/ed_server_status.dart` |
| `cms.zaonce.net/<language>/jsonapi/node/galnet_article` | Galnet news (cached 15 min) | `lib/data/direct_fetchers.dart`, `lib/news/news.dart` |
| `cms.zaonce.net/<language>/jsonapi/node/news_article`, filtered to the Elite Dangerous site | News > Frontier: announcements and dev logs (cached 1 h) | `lib/data/direct_fetchers.dart`, `lib/news/news.dart` |
| `cms.zaonce.net/<language>/jsonapi/node/game_update`, filtered to the game Elite Dangerous | News > Frontier: update notes (cached 1 h, 8 at a time: they are long) | `lib/data/direct_fetchers.dart`, `lib/news/news.dart` |

Only the instance in server mode talks to Frontier (`ExternalAccess`).

## The rules, and where E.D.N.A. keeps them

### Log in with PKCE, keep the secret out
*OAuth2 instructions.* Clients which cannot keep a secret use PKCE (code
challenge `S256`) and no client secret; scopes `auth capi`.

- `FrontierOAuth` uses PKCE with a fresh verifier and `state` per login; the
  answer comes back to `https://localhost:7500/oauth/callback`.

### Ask the CAPI rarely
*Community notes.* The CAPI is slow and limited; ask an endpoint only when
something changed (e.g. the market after docking) and not more than needed.

- Every answer is cached (`FrontierCache`); an endpoint is not asked again
  within a minute (`CapiService.minGap`); the market is asked 5 s after
  docking; everything else every 30 minutes; nothing while the journal is
  replayed.

### Refresh the token, not the login
*OAuth2 instructions.* Access tokens expire; the refresh token gets a new one.

- Refreshed before it runs out; a refresh which fails asks the player to log
  in again.

## Known gaps

Found on 2026-12-09, not fixed yet:

1. **A client id is shipped in the app** although the comment in
   `lib/app_settings.dart` says Frontier asks developers not to do that.
2. **A second, forced check every 30 minutes**: `FrontierAuth` asks `/me`
   through `cachedGet` with `maxAge: Duration.zero`, beside the CAPI's own
   refresh.
3. **No `User-Agent`** on `/token`, `/me`, `cachedGet` and the server status.
4. **No `429`/`Retry-After` handling**, and `422` (no game account) is not
   told apart.
5. **The whole `/me` answer** - personal data - is cached.
6. **Legacy and beta players** get the Live host; `legacy-companion` and
   `pts-companion` are not used.
7. **The refresh token is stored in plain preferences.**
8. **A random-port fallback** breaks the registered redirect address when
   port 7500 is taken.
9. **The callback page shows text without HTML escaping.**

## Changing anything here

Before changing how E.D.N.A. talks to Frontier, read the documents above again
and keep this file up to date.
