# EDCAS (edcas.de)

EDCAS - Elite Dangerous Commander Assistant System: a galaxy database built
from the journals of commanders and from EDDN (systems, stations, markets,
modules, factions, exobiology, trade routes, statistics), provided and
supported by the squadron Legion LXVI: <https://edcas.de/>.

- **Link only.** The links page (Help > Links, `lib/help/links.dart`) points
  players to it. E.D.N.A. fetches nothing from EDCAS.
- **No public API** is documented (checked 2026-12-12: no API or docs page,
  nothing about one on the site; `/api/` answers 404).
- **robots.txt** allows everyone with a `Crawl-delay` of 5 s, and tells of
  the load automated visitors cause: every system and station page is
  rendered on the server with several queries behind it. Reading those pages
  would put that load on a community-run site.
- **System pages** are not addressed by name (`/system/Sol` answers 404), so
  E.D.N.A. does not link to single systems there.

Fetching data from EDCAS would need an API meant for it, or the operators'
permission - ask on their Discord, linked on the site.
