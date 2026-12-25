# Spansh (spansh.co.uk)

E.D.N.A. asks [Spansh](https://spansh.co.uk) for the nearest services and colonies, the best nearby selling prices, where to buy what a construction site needs, the nearest scoopable star and neutron routes. Players can also download a local [star catalogue](#star-catalogue) for the Galaxy Map.

## Registration

None. The API is used without a key.

## Where the rules are written down

Spansh documents the [API](https://docs.spansh.co.uk/api.openapi.json), [nightly dumps](https://www.spansh.co.uk/dumps), [download requests](https://github.com/spansh/elite_dangerous_schemas/blob/main/systems.downloads.openapi.json) and [system records](https://docs.spansh.co.uk/systems.schema.json). The [schema repository](https://github.com/spansh/elite_dangerous_schemas) tracks format changes. No download frequency or rate limit was specified when checked on 2026-12-15. The limits below are E.D.N.A.'s own.

## What E.D.N.A. asks

| Endpoint | For | Code |
|---|---|---|
| `POST /api/stations/search` | nearest services (with the `large_pads` / `medium_pads` / `small_pads` counts; checked live 2026-12-21), nearby selling prices, where to buy for colonisation (market `supply`, `has_large_pad` / `medium_pads`; checked live 2026-12-10) | `lib/data/direct_fetchers.dart`, `lib/galaxy_map/service_search.dart`, `lib/cargo/nearby_prices.dart` |
| `POST /api/systems/search` | nearest scoopable star; nearest colonies (`is_colonised`, checked live 2026-12-17), in **Find nearest…** and in the **Colonies** layer of the Galaxy Map, around a system (`reference_system`) or a point (`reference_coords`) | same, `lib/galaxy_map/view/map_layers.dart` |
| `POST /api/route` + `GET /api/results/{job}` | neutron route of the planner | `lib/data/direct_fetchers.dart`, `lib/status/session_storage.dart` |
| `GET https://downloads.spansh.co.uk/systems*.json.gz` | star catalogue and updates | `lib/galaxy_map/star_catalogue.dart` |

`/api/generic/route` and `/api/fleetcarrier/route` are defined but not used.
Nothing about the player goes there - no commander, no key - only systems and
search criteria. Only the instance in server mode asks (`ExternalAccess`);
clients ask their server.

## The rules E.D.N.A. keeps

### Identify the software
- Every request carries `User-Agent: E.D.N.A./<version> (+<contact URL>)`
  (`ednaUserAgent`, `lib/version.dart`), nothing about the player; the
  version never reads `undefined`.

### Colonies only when the player wants them
- **Off until the player switches it on** (Preferences > Spansh > **Ask
  Spansh about colonies**, `EdnaAppSettings.spanshColonies`, kept on the
  server). While it is off, no search with `is_colonised` is sent
  (`DirectFetchers`, a `StateError`, not a cached refusal), the **Colonies**
  layer and "Colony" in **Find nearest…** are not offered; clients learn the
  switch from their server (the `spanshColonies` state section). The other
  searches of Spansh need no switch.

### Ask as rarely as possible
- Answers are cached: station searches 30 min, system searches 1 day,
  colonies 7 days, routes 6 h (`dataTtl`, `lib/data/remote_data.dart`).
  Answers are kept for 30 days: when Spansh cannot be reached, refuses, asks
  to wait or the server has no internet, the last answer is shown, on clients
  also their own when the server does not answer (`RemoteData.get`).
- A colony question without any answer, not even an old one, is shown with
  the layer and not asked again for a minute; the other layers and points
  load on (`MapLayers.load`).
- The same question asked again while it is being answered is not sent a
  second time: it waits for the first answer (`RemoteData.get`).
- Searches run when the player opens the search, taps or opens a
  commodity of a construction site, or moves the Galaxy Map with the
  **Colonies** layer on, not in the background.
- The **Colonies** layer asks only while it and the switch are on, for the 100 colonies
  nearest to the commander's system and to the point where the map camera
  comes to rest (two seconds without movement), with `reference_coords` in
  whole light years, rounded to 10 ly so that coming back hits the cache
  (checked live 2026-12-18). The 100 nearest reach some distance; a new
  point within half of it asks nothing, and an answer of fewer than 100
  covers the whole galaxy. The questions of one map go one after the other,
  each checked against the answers before it, and the camera asks at most
  once every 10 seconds: in the bubble, the 100 colonies nearest to Sol
  reach only 29 ly (2026-12-18). The last 8 answers are kept and shown
  together. Colonies across the whole galaxy are not fetched at once: a
  search ends at 10,000 results, and the populated dump
  `galaxy_populated.json.gz` is about 4.8 GB (2026-12-17).
- Spansh answers a systems search with every station, faction and power of
  each system: 100 colonies are 777 KB, of which E.D.N.A. reads 27 KB
  (2026-12-18). The server keeps only those fields
  (`trimSpanshSystems`, `lib/galaxy_map/service_search.dart`) before it
  caches the answer or passes it to a client.
- The local star catalogue cannot answer instead: the records of
  `systems*.json.gz` have no population and no colonisation flag (`id64`,
  `name`, `coords`, `mainStar`, `needsPermit`, `updateTime`). Not even
  `galaxy_populated.json.gz` or EDSM's `systemsPopulated.json.gz` (546 MB)
  carry `is_colonised`; it is a field of the search alone (checked
  2026-12-17).

### System shopping list
- Search starts only on request, with up to 100 nearby orbital markets
  within 10,000 ls of arrival, filtered by station type and pad. Search
  for the first outstanding commodity, checking every reply against the
  whole list. Continue in pages of 100 while necessary and available
  (up to 100 pages per commodity). Only look for surface markets for
  quantities that orbital markets could not supply.
- The server caches station details and stocked offers for 30 minutes.
  Each market counts once. After collection, compare combinations locally
  by stop count, summed distances from the selected system in ly, summed
  distances from arrival in ls and total purchase cost, in that order.
  Allocate each item cheapest first within the chosen stops, respecting
  stocks. For fragmented supplies keep the best plan found within 150,000
  search nodes per pool. See `lib/colonisation/construction_markets.dart`
  for the planner.
- In addition to caching responses, keep one timestamped inventory per
  MarketID in the server's remote data cache for 30 days. Use Spansh's
  market_updated_at or the timestamp of a matching Market.json. Newer
  inventories replace all offers, including when a market sells out.
  Recalculate distances for the selected system. Exclude offers above
  the fixed Frontier Market.json MeanPrice in construction_prices.dart.

### Ask one thing at a time
- The API and the static download host have separate limiters (`RateLimiter`, `lib/network/rate_limiter.dart`). Requests to each host start at least one second apart.
- After `429` or `503` the affected host has a one-minute pause, doubling up to 30 minutes on repeated failures. A longer `Retry-After` in seconds or as an HTTP date extends this pause up to one day. During the pause, searches fall back to the cache and the existing star catalogue stays available.

### Star catalogue

- Only **Download** under **Preferences → Spansh** on the server requests the full `systems.json.gz` file (about 6.6 GB on 2026-12-15). It contains system addresses, names, coordinates, update times and optional main star types. Bodies and stations are excluded.
- After installation, automatic checks run at most once a day. E.D.N.A. requests the smallest file covering the gap with a 12-hour overlap for dump generation time, from `systems_1day.json.gz`, `systems_1week.json.gz`, `systems_2weeks.json.gz`, `systems_1month.json.gz` and `systems_6months.json.gz`. The player can also choose **Update**. If the gap is too large, only a new manual download can bring the catalogue up to date.
- E.D.N.A. sends `If-Modified-Since` with the last completed dump's date. A `304` response saves the transfer. Only one catalogue download runs at a time.
- A dedicated isolate receives the HTTPS stream and queues up to 16 compressed blocks of 64 KiB each. The server decompresses it as it arrives. Four parser isolates prepare roughly 10,000 records each, aligning batches with DEFLATE boundaries where possible. Up to 18 prepared batches can wait for the shared journal writer. A full queue pauses the download. The import needs no temporary database.
- Whenever the writer becomes available it commits the ready batches together in file order. This lets SQLite write shared cell index pages once per transaction. The first occurrence of an unknown address wins. Only journal events record visits. If a map or connected client needs cell updates, SQLite returns the affected cells for publication after commit. Otherwise the writer uses the inserted row count directly.
- During import, Preferences shows the compressed download rate and database throughput over the last five seconds. Processed systems include known addresses. The added count covers only new rows. After five seconds, the time estimate uses the compressed file offsets of completed batches over up to 30 seconds. The final database checkpoint and count are shown separately.
- **Pause** saves the latest committed restart point. **Resume** uses it even after an app restart. **Cancel** discards the restart point and keeps committed systems. Automatic checks leave a paused import alone.
- The server also saves a restart point after the first suitable batch and roughly once a minute thereafter. The single `spansh_resume` row in `galaxy.db` holds the file identity, counters, compressed byte and bit position, checksum, uncompressed length and up to 32 KiB of [zlib](https://zlib.net/manual.html) history. This lets the reader restore a partially decoded record, even across a UTF-8 character. An unexpected exit may replay some committed batches. Duplicate addresses are harmless.
- A resume requests the remaining bytes using `Range` and `If-Range`. E.D.N.A. checks the byte range, total size, modification time and available ETag. If the file has changed, start a new download. A short connection loss allows two automatic attempts to continue the active stream. Only a completed import with a valid gzip trailer advances the catalogue date and clears the restart point in the same transaction.
- Existing addresses are skipped, including those from previous EDSM imports. Existing EDSM catalogues still support offline lookups. A Spansh download requires separate opt-in.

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
