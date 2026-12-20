# EDAstro Galactic Exploration Catalog

[EDAstro](https://edastro.com/gec/) publishes community destinations under [CC BY-NC-SA 3.0](https://creativecommons.org/licenses/by-nc-sa/3.0/). The [GEC API instructions](https://edastro.com/gec/APIinfo) offer the [complete GEC snapshot](https://edastro.com/gec/json/all) for applications. Save one copy as `gec.json` for the [offline generator](external-services.md#galaxy-map-data). Individual entries link to `https://edastro.com/gec/view/{id}`.

E.D.N.A. adapted the catalogue on 2026-12-13. The selection covers nebulae, green gas giants, notable stellar phenomena, deep space outposts, sights and scenery, stellar features and planetary features. A secondary nebula designation takes priority except for green gas giants and notable stellar phenomena. Each title and GEC ID is paired with the local catalogue position after checking the system address, name and a distance of less than 0.15 ly from GEC's rounded coordinates. The result contains 586 destinations. Descriptions, images and ratings stay on EDAstro.

Credit CMDR Orvidius, EDAstro and the GEC contributors. Retain the source and licence links and identify modifications. The adapted `assets/galaxy/places/gec.json` is also CC BY-NC-SA 3.0. Its redistribution is for non-commercial use under that licence.

## Nebula layers

The [combined snapshot](https://edastro.com/gec/json/combined) includes the Galactic Mapping Project (GMP) alongside the Galactic Exploration Catalog (GEC). Use the source and ID together. On 2026-12-13, E.D.N.A. matched GMP reference systems to unique names in the local catalogue within 0.1 ly. The offline tool selects 587 nebula and planetary nebula records and six other reference points for well-known clouds. It skips 33 systems already in the GEC selection and 18 alternate or duplicate references. This adds 542 locations to the 49 GEC nebulae. The [refresh instructions](external-services.md#galaxy-map-data) use a read-only catalogue. Review new names, duplicates and the hand-tuned entries when updating.

Credit the Galactic Mapping Project and Galactic Exploration Catalog contributors, EDSM, CMDR Orvidius and EDAstro. E.D.N.A. distributes its adaptations of the [EDAstro feed](https://edastro.com/gec/APIinfo), `assets/galaxy/places/gmp.json` and `assets/galaxy/nebulae/profiles.json`, under [CC BY-NC-SA 3.0](https://creativecommons.org/licenses/by-nc-sa/3.0/). The files contain reference facts and artistic settings. No GMP descriptions, artwork or game assets are bundled.

The markers and volumes share the latest reference star coordinates in `galaxy.db`. These can be outside the cloud, for example [Devil's Hair](https://edastro.com/gec/view/205). Profiles are keyed by the exact decimal system address. Each gives a shape, two emission colours, a suggested display diameter and an optional roll angle. Shapes and hues come from catalogue types, names and descriptions, with hand-tuned settings for GEC objects and 17 GMP landmarks. The display diameter can use published approximate dimensions or bounds, as for [Bendurion's Present](https://edastro.com/gec/view/206). Where no dimension is available the illustration uses a compositional size or a default span of 6 ly for compact objects and 80 ly for diffuse ones. The geometry is illustrative and cannot establish whether a star is inside a nebula.

The GPU samples two emissive gas fields and a dark dust field along rays through each visible volume. E.D.N.A. builds the fields independently of the catalogues. Run `python3 tool/nebula_atlas.py` with NumPy, SciPy and Pillow to reproduce `assets/galaxy/nebulae/fields.png` after changing the models. The app loads this atlas only when 3D nebulae are enabled. Updating reference stars or colours does not require rebuilding it.

## The API at run time

Besides the bundled snapshots, the server supports optional system lookups
for connected clients and optional journal uploads.

### Where the rules are written down

- **API details** - <https://edastro.com/api-details.html>: the lookups,
  and their limit: "Currently they are limited to 100 requests in a 15
  minute period", told in the `RateLimit-Limit`, `RateLimit-Remaining` and
  `RateLimit-Reset` headers.
- **GEC API** - <https://edastro.com/gec/APIinfo>.
- **Data submission** - <https://edastro.com/api-info.html>: EDAstro collects
  journal events EDDN and EDSM cover poorly (fleet carriers, codex, Odyssey
  organics) and names the ones it wants at `GET /api/accepting`. The upload
  itself, `POST /api/journal`, is documented only by its clients: the EDMC
  core plugin `plugins/edastro_core.py` (read 2026-12-15) and EDDiscovery.
  `/api/journal.test` is its test address (`api/send-test-to-api.sh` of
  <https://github.com/Orvidius/edastro>).
- **Licence** - all content CC BY-NC-SA 3.0. No other terms published
  (checked 2026-12-15).

### What E.D.N.A. asks

| Endpoint | For | Code |
|---|---|---|
| `GET /api/starsystem?q={systemAddress}` | codex entries and organisms reported in the current system | `lib/data/direct_fetchers.dart`, `lib/edastro/edastro.dart` |
| `GET /gec/json/id64/{systemAddress}` | the GEC entry of the current system | same |
| `GET /gec/json/nearest/{x}/{y}/{z}` | the nearest GEC destination, only when the system has no entry | same |

The server still accepts system requests from clients that use the EDAstro
report. Opening Explore does not request these data.

- **Off until the player turns it on** (Preferences > EDAstro,
  `EdnaAppSettings.edastroFetchData`, kept on the server; clients learn it
  from the `edastro` state section). The request names the system and its
  position, nothing about the player. Only the instance in server mode asks.
- The three answers are one `DataKind.edastroSystem`, cached for a day
  (`RemoteData`); only the fields shown are kept (`edastroPoiFields`, the
  codex names and dates, the species and when they were last seen).
- `edastroLimiter` puts every request - lookups and uploads - at least 2 s
  apart, spreads them once `RateLimit-Remaining` runs low
  (`RateLimiter.observe`), and pauses after 429, 503 or a 5xx.
- Every request carries `User-Agent: E.D.N.A./<version> (+<contact URL>)`.

### What E.D.N.A. sends (trial)

`EdastroUpload` (`lib/edastro/edastro_upload.dart`), off until the player
switches "Send data to EDAstro (trial)" on (`EdnaAppSettings.edastroSendData`).

- Only events of `edastroEventFields` EDAstro names at `/api/accepting`
  (asked once an hour at most; on 2026-12-15 `CarrierJumpRequest`,
  `CarrierStats`, `Docked`, `ScanOrganic`), each with only the fields listed
  there - those EDMC sends, and for `Docked` the station, never the state of
  the commander (`Wanted`, `ActiveFine`, `Taxi`, ...). No commander name.
- Header `{"appName": "E.D.N.A.", "appVersion": ..., "odyssey": ...}` as
  EDDiscovery sends it; batches of at most 50 events, one a minute at most.
- Nothing of before the opt-in, nothing twice when the journal is replayed
  (`edastroSentUntil`), nothing of a beta or the legacy game, nor of an
  Operation or of CQC (`GameModeChange`, game 4.5), as with EDDN.
- An answer `{"status": 200}` (taken) or `401` (none wanted) counts as sent;
  other refusals are dropped; 429 and 5xx keep the batch for the next try,
  `edastroLimiter` pausing longer and longer (also after a timeout). A
  redirect, 401, 403, 404 or 410 says that the address is wrong or closed to
  E.D.N.A.: the batch is kept and EDAstro left alone for an hour
  (`EdastroUpload.blockedPause`).
- Debug builds send to `/api/journal.test`.

### Known gaps

- CMDR Orvidius has not yet been asked whether E.D.N.A. may send; until
  then the upload stays an opt-in trial. Ask in the EDAstro forum thread
  linked from the site, and update this file with the answer.
