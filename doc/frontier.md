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

E.D.N.A. ships its client id in the app, registered for
`https://localhost:7500/oauth/callback` to `https://localhost:7510/oauth/callback` (see below). It has to: a player who installs the
app cannot be asked to register an application with Frontier first. It is a
public client - no secret, every login protected by PKCE - so the id alone
logs nobody in.

The id is not in the code: the build pipeline bakes it in from the
`FRONTIER_CLIENT_ID` secret of the repository
(`--dart-define=EDNA_FRONTIER_CLIENT_ID=<uuid>`, see
`.github/workflows/build.yml` and `frontierBuiltInClientId` in
`lib/frontier/frontier_oauth.dart`), so the registration can be replaced
without a commit; the pipeline refuses a secret which is not a UUID, and a
release without one. A build without it (a developer's own) shows the
**Frontier Login** preferences instead, where a client id of one's own is
entered; until then the login button stays off. Builds with an id of their
own show none of these. The client secret and the redirect URI are fixed in
every build: E.D.N.A. logs in without a secret (PKCE) and always at
`https://localhost:<port>/oauth/callback`, the port being the one its server
listens at (7500, or up to 7510 when that is taken).

A build with an id of its own always logs in with it. The client id a
developer's build stored stays in the preferences for the next developer
build but is not used, and a kept login is bound to the
client id it was made with: one made with another id is dropped at the start,
and the player is asked once to log in again.

### Redirect URIs of a client id of one's own

A client id registered for E.D.N.A. - the built-in one as well as one a
developer registers for their own builds - needs these redirect URIs
configured at Frontier:

- `https://localhost:7500/oauth/callback`, `https://localhost:7501/oauth/callback`
  and so on up to `https://localhost:7510/oauth/callback` - where a server
  instance receives the login today (`FrontierAuth.redirectUri`). The server
  listens at 7500, or at the next free port up to 7510 when another program
  (another E.D.N.A., most likely) holds it, so each of these eleven
  addresses is needed.
- `edna://oauth/callback` - not used yet. It is kept free for a later
  version which takes the login through an `edna://` URI scheme of the app
  and so no longer needs the HTTPS address with its self-signed certificate.

Frontier takes more than one redirect URI per client id, and URIs of other
schemes than `https` (such as `edna://`) for custom apps; plain `http://` it
refuses. The OAuth2 instructions seem to say otherwise (only one URI, only
HTTPS): what Frontier accepts was found by registering client ids, December
2026.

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
- **CAPI endpoint notes** -
  <https://github.com/Athanasius/fd-api/blob/main/docs/FrontierDevelopments-CAPI-endpoints.md>:
  the fields of `/profile`, `/shipyard`, `/fleetcarrier`, `/market` and
  `/journal`, and "try not to issue more than one query a minute". Not
  `/squadron`, see below. Of `/visitedstars` only that it is a zip of the
  game's `VisitedStarsCache.dat` and "Status 102 indicates the file is
  being generated in the background, try again in a couple of minutes".
- **`VisitedStarsCache.dat`** - not documented by Frontier. Its layout as
  players worked it out: <https://github.com/dseelinger/d47/issues/930>
  and the Frontier forum thread "The Visited Stars cache"
  (<https://forums.frontier.co.uk/threads/the-visited-stars-cache.291643/>).
- **Server status, Galnet, news and update notes** - no published rules.
  E.D.N.A. asks the CMS for one page at a time, caches it for an hour (the
  news) or 15 minutes (Galnet) - older articles are shown until the new
  answer is there - and links every article to its page on
  elitedangerous.com.

When the documents and this file disagree, the documents win: update this
file.

## What E.D.N.A. asks

| Endpoint | For | Code |
|---|---|---|
| `auth.frontierstore.net` `/auth`, `/token`, `/me` | login, refresh, who is logged in | `lib/frontier/frontier_oauth.dart`, `lib/frontier/frontier_auth.dart` |
| `companion.orerve.net` (Live), `legacy-companion.orerve.net` (Legacy), `pts-companion.orerve.net` (beta): `/profile` (5 min), `/fleetcarrier`, `/communitygoals` (30 min), `/market`, `/shipyard`, `/squadron` (1 h), `/visitedstars` (once a day at most, when the player asks) | profile, goals and squadron cached for their given times, the market and the outfitting and shipyard of the docked station, the optional Carrier baseline and the visited systems in `galaxy.db` | `lib/frontier/capi.dart`, `lib/frontier/capi_service.dart`, `lib/carrier/fleet_carrier_service.dart`, `lib/frontier/visited_stars.dart` |
| `ed-server-status.orerve.net` | server status | `lib/ed_server_status/ed_server_status.dart` |
| `cms.zaonce.net/<language>/jsonapi/node/galnet_article` | Galnet news (cached 15 min) | `lib/data/direct_fetchers.dart`, `lib/news/news.dart` |
| `hosting.zaonce.net/elite-dangerous/galnet/<image>.png` | the image of a Galnet article (`field_galnet_image`): fetched when first shown, then kept for good | `lib/network/remote_images.dart`, `lib/news/news.dart` |
| `cms.zaonce.net/<language>/jsonapi/node/news_article`, filtered to the Elite Dangerous site | News > Frontier: announcements and dev logs (cached 1 h) | `lib/data/direct_fetchers.dart`, `lib/news/news.dart` |
| `cms.zaonce.net/<language>/jsonapi/node/game_update`, filtered to the game Elite Dangerous | News > Frontier: update notes (cached 1 h, 8 at a time: they are long) | `lib/data/direct_fetchers.dart`, `lib/news/news.dart` |

Only the instance in server mode talks to Frontier (`ExternalAccess`). Every
request carries the `User-Agent` of E.D.N.A. (`ednaUserAgent`,
`lib/version.dart`).

## The rules, and where E.D.N.A. keeps them

### Log in with PKCE, keep the secret out
*OAuth2 instructions.* Clients which cannot keep a secret use PKCE (code
challenge `S256`) and no client secret; scopes `auth capi`.

- `FrontierOAuth` uses PKCE with a fresh verifier and `state` per login; the
  answer comes back to `https://localhost:<port>/oauth/callback`, an address
  the client id is registered for. The server listens at port 7500, or at the
  next free one up to 7510, and no other (`WebsocketServer.start`); with all
  of them taken, it does not run and the login tells the player that ports
  7500-7510 are in use.
- The page the browser lands on shows its text HTML-escaped.

### Ask the CAPI rarely
*Community notes.* The CAPI is slow and limited; ask an endpoint only when
something changed (e.g. the market after docking) and not more than needed.

- Profile and community goals use `FrontierCache`, including responses confirming they are absent. They are refreshed periodically every 30 minutes. The market is requested five seconds after live docking. Requests to an endpoint are spaced at least a minute apart (`CompanionApi.minGap`). Requests already in flight are shared.
- The ships of `/profile` are combined with those of the journal (`Fleet`, by
  ship ID), if the account is the commander of the journal. The newer source
  is shown. Where they differ, what the journal says is shown as a
  contradiction only if Frontier answered more than a minute after the journal
  told it (`Sourced.lag`); the time of an answer from the cache is the one it
  was asked at. An older answer which differs is outdated, and not mentioned.
  The two count the value of a ship differently, so that is not compared.
- `/shipyard` is asked five seconds after a live docking, only where the
  `StationServices` of `Docked` name `outfitting` or `shipyard`, and only
  taken for the station the journal docked at and the commander of the
  journal (`CapiService._useShipyard`). It fills the Station page's
  Outfitting and Shipyard as long as the game did not show them
  (`Outfitting.json` and `Shipyard.json` win), marked as Frontier's list:
  `basevalue` and `cost` are base prices; the `discount_list` (e.g.
  `elite: 0.975`) is not documented and not applied. Ships the player may
  not buy come with Frontier's `unavailableReason`. Modules of the category
  `mercgear` are left out: undocumented, and they repeat modules of the
  other categories. Not cached: the answer is of one station.
- `/squadron` is asked when the game loads and on the journal's squadron
  events (`SquadronStartup`, `SquadronCreated`, `JoinedSquadron`,
  `LeftSquadron`, `KickedFromSquadron`, `DisbandedSquadron`), cached for an
  hour. It is in Frontier's list of endpoints (the bare `GET /` of the host,
  checked 2026-12-21: "Describe the squadron your Commander is currently a
  member of, if any") but documented nowhere else. Seen: `{}` for a
  commander in no squadron. Only a `name` is read from anything else, shown
  in the pilot dossier while the journal named no squadron, marked as
  Frontier's. Look at a real answer of a squadron member before reading
  more of it.
- `/visitedstars` is asked only when the player asks under Preferences >
  Frontier > Visited Systems, and not within a day of the last import.
  While Frontier makes the file (102; 202 and 204 are taken the same way)
  it is asked again every 2 minutes, for at most an hour, also after a
  restart: when it was asked for and last checked are kept in the cache
  directory (`frontier/visited_stars.json`), as they are worth nothing
  once the file came. Seen on 2026-12-21: 200 right away, a zip of
  `readme.txt` and `<account>/VisitedStarsCache.dat` - a 48 byte header
  ("VisitedStars", 200, 48, the number of records, 16, the account
  number), 16 byte records (system address, visit count, day since
  1601-01-01) and a 4 byte trailer `0x5afec0de` (8 bytes in the game's
  own file). Every record had the count 1 and the same day, so only the
  addresses are read. They go to `frontier_visit` of `galaxy.db`, for the
  commander `F<account>`, apart from the journal's arrivals, and replace
  those of the import before; `frontier_visit_import` keeps when and how
  many. The galaxy map shows them once a catalogue or the journal knows
  where they are, without visits or dates - `VisitedSystems.all`.
- Not used: `/journal` (the journal lines of a day, not meant to be asked
  during play). Not implemented yet.
- An explicit refresh in Carrier requests the signed-in commander's `/fleetcarrier` snapshot from Frontier. EDNA retains cargo, orders, fuel and other observed values alongside the journal in `galaxy.db`. The journal supplies carrier identity, docking permissions, reserves, crew and service tariffs.
- The refresh status and cooldown are read from the server locally. Showing or counting down the cooldown does not contact Frontier.
- The journal records commodity orders and cancellations from `CarrierTradeOrder` and fills from the commander's trades. Opening the carrier market or Bartender gives a new order observation through the matching `Market.json` or `FCMaterials.json`. The latter lists offers. The complete carrier locker is available from the manual Frontier refresh.
- Black market orders stay recorded while the service is inactive. Carrier Market shows them when the journal reports the service is active.
- Carrier Cargo starts with `CarrierStats` and applies the player's cargo movements, service installation changes and changes to purchase orders with a known outstanding quantity. Service sizes are verified against the journal's `SpaceUsage.Crew` readings. The space in a filled order becomes used cargo space. When the last ship or module pack of its type is removed, EDNA can release the last reported space for that type. Pack purchases and restocks are reflected by the next `CarrierStats` reading.
- Carrier History reads journal events in pages. Service tariffs come from the individual rates in `CarrierStats` and `CarrierFinance`. A tariff change appears in History with the rate reported by the journal. The journal's scheduled scrap time clears an expired carrier and its local data when the player has not cancelled decommissioning.
- The host is the one of the game the journal reports (`capiHostFor`, from
  `gameversion` of `Fileheader` and `LoadGame`): Legacy (before 4.0) and beta
  players are asked for at their own host.

### Fleet Carrier jumps and Tritium

Explore recognises a ride on the commander's Fleet Carrier locally. A live `CarrierLocation` must match both the carrier and destination of a pending `CarrierJumpRequest` within 15 seconds of its scheduled departure. The last docking must still be on that carrier, including when walking on its concourse. For an on-foot login with no station information, EDNA infers boarding if the system address and parent star ID match the carrier's reported orbit. `CarrierJump` ends the display on arrival. The server clears a missing arrival after three minutes.

The depot comes from `CarrierStats`, `CarrierDepositFuel`, or the last accepted Frontier baseline. Personal ship inventory comes from `Cargo` and the matching `Cargo.json`. The primary Journal importer preserves signed Carrier transfers and own trades. The Carrier page flags a negative inventory entry or a difference from the journal's independently reported total. Carrier, Colonisation and the jump view read the same stored inventory. The jump may use an independently observed Tritium minimum when the inventory is incomplete. It works offline and never triggers a CAPI request.

Fuel estimates follow the [New Pilots Initiative calculator](https://newp.io/fc-calculator). Each jump costs an estimated `5 + ceil(distance in ly × (25000 + occupied capacity + depot tons) / 200000)` tons. The distance comes from matching the destination address in the route or local galaxy database. With no coordinates the display labels an assumed jump up to the carrier's limit and available depot fuel.

Both ranges start after the current jump. They simulate full jumps at decreasing mass and one final shorter jump. The reserve estimate refills the depot up to 1,000 t after each jump, first from the current ship, then from the carrier hold. Moving carrier cargo into the depot leaves total mass unchanged. Ship cargo adds to it only when donated.

### Wait when Frontier asks to
*HTTP.* `429 Too Many Requests` and `503 Service Unavailable` ask a client to
wait, for as long as `Retry-After` says.

- A `RateLimiter` (`lib/network/rate_limiter.dart`) each stops every request
  to the CAPI, the Auth service and the server status for a pause doubling
  from 1 minute to 1 hour - or for the time of `Retry-After` (seconds or HTTP
  date, at most a day), if that is longer. The server status and the Auth
  service also pause for an answer of 5xx (Auth: one which names no OAuth2
  error but `server_error` or `temporarily_unavailable`), for a timeout
  (30 s) and when they cannot be reached. A token renewal Frontier postpones
  keeps the login.
- Galnet and the news of Frontier's CMS are asked only when their page is
  opened, through `RemoteData` (15 minutes, 1 hour); a refusal (4xx) is
  cached as long as an answer, other failures are neither cached nor
  waited out.

### Galnet images
*No published rules.* Galnet names the image of each article
(`field_galnet_image`, e.g. `NewsImageMap`; a list, the first is shown);
elitedangerous.com shows it from `hosting.zaonce.net/elite-dangerous/galnet/`
(through its image service, `image-service.zaonce.net`). E.D.N.A. bundles
none of them.

- An image is fetched when it is first shown, by the server instance only
  (`RemoteImages`, `ExternalAccess`), with E.D.N.A.'s `User-Agent`, and kept
  in the cache directory of the platform (`ednaCacheDirectory`; on Linux
  `$XDG_CACHE_HOME/edna/images/galnet/images/`, `~/.cache/...` by default)
  for good: Galnet's images do not change, so it is never asked for again
  (unless the cache is emptied). One which cannot be had is asked for again
  after 15 minutes at the earliest. Only names of letters, digits
  and `_` are asked for (`galnetImage`).
- Clients ask their server (`/galnet/images/<name>`, paired clients only)
  and keep it for good as well; the browser is told to
  (`Cache-Control: immutable`). Frontier serves them as
  `binary/octet-stream`: E.D.N.A. takes an image by its first bytes.
- The list shows the image of the newest article only; each article shows
  its own on its page.
- Images are not taken out of the game's files: its data is Frontier's own
  format, and its terms are not to be worked around.

### No game account
*Not in Frontier's documents.* E.D.N.A. takes a CAPI `422` as a Frontier
account without an Elite Dangerous game account.

- The login ends with that message for the player (`FrontierAuth
  .endWithoutGameAccount`), shown once in the account settings; nothing is
  asked again until they log in anew.

### Keep only what is used of the player
- Of `/me`, only the name to show is kept: in the session and, for 30
  minutes, in `FrontierCache` as `{"name": ...}`. `/me` is asked at login and
  at a token renewal whose cached name ran out, nothing else.

### Refresh the token, not the login
*OAuth2 instructions.* Access tokens expire; the refresh token gets a new one.

- The login - access and refresh token - is kept in the credential store of
  the system (`Secrets`, `lib/secrets/`), like every secret of E.D.N.A.,
  without third-party
  plugins or system libraries:
  - Linux: the Secret Service (GNOME Keyring, oo7, KWallet, KeePassXC),
    spoken to over D-Bus directly (`secret_service.dart`, package `dbus`);
    secrets travel encrypted (`dh-ietf1024-sha256-aes128-cbc-pkcs7`). The
    Flatpak may talk to `org.freedesktop.secrets` for this.
  - Windows: the Credential Manager (`credential_manager.dart`, package
    `win32`), `com.cathive.edna/frontier.session`.
  - macOS: the login keychain, through the runner
    (`macos/Runner/MainFlutterWindow.swift`, channel `edna/keychain`).

  Never written in plain text: where no store can be reached, the login is
  kept for the run only and the player logs in again after a restart. A
  login kept in the preferences by an older E.D.N.A. is moved to the store,
  and taken out of the preferences once it is there.
- Frontier replaces the refresh token with every renewal; the store writes
  one after the other, so an older token never overwrites a newer one.

- Renewed a minute before it runs out (`FrontierSession.isExpired`), once
  however many requests want it at the same time (`FrontierAuth._renew`):
  a second renewal with the same refresh token would fail. A renewal
  Frontier refuses asks the player to log in again; one which comes back
  after the player logged out, or in anew, is thrown away.

## Known gaps

As of 2026-12-12:

1. **Galnet and news without back-off**: Frontier's CMS failing (5xx,
   timeouts) is asked again each time the page is opened; it publishes no
   rules for this, and the pages are opened by the player only.

## Changing anything here

Before changing how E.D.N.A. talks to Frontier, read the documents above again
and keep this file up to date.
