# External services

Every service E.D.N.A. talks to has a file of its own: the rules E.D.N.A.
must keep there, where they are written down, where E.D.N.A. keeps them, and
the gaps known.

| Service | File |
|---|---|
| Frontier: login, Companion API, server status, Galnet and its images | [frontier.md](frontier.md) |
| EDDN | [eddn.md](eddn.md) |
| EDSM | [edsm.md](edsm.md) |
| Inara | [inara-cz.md](inara-cz.md) |
| Spansh | [spansh.md](spansh.md) |
| I.N.T.R.A. | [intra.md](intra.md) |
| The Fuel Rats | [fuel-rats.md](fuel-rats.md) |
| The Hull Seals | [hull-seals.md](hull-seals.md) |
| gankers.org (link only) | [gankers-org.md](gankers-org.md) |
| EDCAS (BGS ticks, read only, opt-in) | [edcas.md](edcas.md) |
| edtools.cc (RES Distances Calculator; its data bundled with the app) | [edtools.md](edtools.md) |
| EDTS (offline system naming rules) | [edts.md](edts.md) |
| EDSY (link only) | [edsy.md](edsy.md) |
| Coriolis (link; coriolis-data generated into the app) | [coriolis.md](coriolis.md) |
| EDEngineer (data generated into the app) | [edengineer.md](edengineer.md) |
| Canonn (codex reference and Thargoid surface sites) | [canonn.md](canonn.md) |
| EDAstro (system lookups, Galactic Exploration Catalog and Galactic Mapping Project; uploads opt-in, on trial) | [edastro.md](edastro.md) |
| SrvSurvey (Guardian sites) | [srvsurvey.md](srvsurvey.md) |
| Raven Colonial (offline construction data) | [raven-colonial.md](raven-colonial.md) |
| EliteDangerousRegionMap (Codex regions) | [region-map.md](region-map.md) |
| Deep Space Network (habitat observations) | [deep-space-network.md](deep-space-network.md) |
| GeoPredictor (geological predictions) | [geopredictor.md](geopredictor.md) |
| EDDI (landing pad layout and names of on-foot modifications adapted into the app) | [eddi.md](eddi.md) |
| LandingPad (fleet carrier pad numbering) | [landingpad.md](landingpad.md) |
| ICARUS Terminal (icons bundled with the app) | [icarus.md](icarus.md) |
| EDAssets (wing icons bundled with the app) | [edassets.md](edassets.md) |
| Elite Dangerous Wiki on Fandom (link only) | [fandom-wiki.md](fandom-wiki.md) |
| OpenTelemetry (the player's own endpoint, opt-in) | [opentelemetry.md](opentelemetry.md) |
| Razer Chroma (OpenRazer on Linux, Synapse's Chroma SDK on Windows; local, opt-in) | [razer-chroma.md](razer-chroma.md) |
| QMK keyboards (VIA over hidraw on Linux; local, opt-in) | [qmk-via.md](qmk-via.md) |
| be quiet! Dark Mount (LampArray and QLink over hidraw on Linux; local, opt-in) | [bequiet-dark-mount.md](bequiet-dark-mount.md) |

Only the instance in server mode talks to them (`ExternalAccess`); clients ask
their server. Uploads queued before the mode of the instance is known wait
for it, and are sent once it is.

Answers are cached in SQLite (`ResponseCache`), in a browser in memory -
each believed for its own time (`dataTtl`), there as here.

What a service refuses (HTTP 4xx, but 408 and 429) is cached like an answer,
for as long as one, and not asked again meanwhile (`isRefusal`, `Refused`,
`ResponseCache.refuse`; `RemoteData` for everything fetched through it). The links shown in the app are in `lib/help/links.dart`.

## Galaxy Map data

The map uses bundled community snapshots without contacting the providers. On the first request for a community destination layer the server inserts missing systems into `galaxy.db`. Existing rows and visits stay unchanged. The map uses only positioned systems returned by that database. The region overlay uses its own bundled map.

To refresh destinations, put the five JSON downloads linked in the EDAstro, SrvSurvey and Canonn notes in a separate directory. Run `node tool/galaxy_places.mjs <galaxy.db> <source-directory>` from the repository root with a local [star catalogue](spansh.md#star-catalogue). The tool reads the catalogue offline and rewrites `assets/galaxy/places/`. Review the changes, update the snapshot dates, source links and credits, and keep each dataset under its own licence.

For the nebula layers also save the [combined GEC and GMP data](https://edastro.com/gec/json/combined) as `combined.json`. After refreshing the GEC snapshot run `node tool/galaxy_nebulae.mjs <galaxy.db> <source-directory>/combined.json`. See [nebula data and attribution](edastro.md#nebula-layers) for details.

## The kill switch

Not a service: the website of E.D.N.A. publishes which versions may run,
`https://headcr4sh.github.io/edna/.well-known/edna/client-versions.json`
(`website/.well-known/edna/client-versions.json`):

```json
{"minimum": "0.18.0", "latest": "0.18.0", "disabled": []}
```

Every instance, client or server, asks for it at startup - before anything
else talks to the network - and once the answer on disk is older than twelve
hours (`ClientVersions`, `lib/network/client_versions.dart`). A version below
`minimum` (Semantic Versioning) or listed in `disabled` shows that it is
switched off, starts nothing and sends nothing (`ExternalAccess.disabled`).
Requests to it are logged in the app log, not as a service of their own.

`latest` is the newest stable release: when it is newer than the running
version, the app shows a banner with the download link (`UpdateBanner`).
Dismissed, it stays away while E.D.N.A. runs, but is back at the next
start, so that no update is missed (`ClientVersions.dismissed`, not kept). It comes with the same answer, cached the same way. The
website workflow writes it from the latest GitHub release, whatever the file
in the repository says, and the build publishes the website again after each
stable release - so the banner never names a version without downloads.

Apart from that list, clients send requests to their E.D.N.A. server alone:
every request of a `LoggingClient` passes `ExternalAccess.check`.

