# Coriolis

A ship builder of the community, maintained by EDCD: <https://coriolis.io>.
E.D.N.A. links to it, and ships some of its data; it fetches nothing from it
at run time.

- **The link:** the loadout panel opens the player's ship at
  `https://coriolis.io/import?data=<code>`: the game's last `Loadout` event,
  gzipped JSON, base64url, `=` written `%3D` - as EDMarketConnector does
  (`plugins/coriolis.py`, `plugins/common_coreutils.py`).
- **Privacy:** the code is in the query, so the ship - its name and ident
  included - reaches coriolis.io when the player opens the link.
- **Where:** the server encodes the event (`encodeShipBuild` in
  `lib/ship/shipyard_links.dart`, it has gzip) and sends the code with the
  ship (`ShipLoadout.buildCode`); every client builds the link from it
  (`Shipyard.coriolis.url`: fixed prefix, only base64url letters).

## coriolis-data in the Encyclopedia

The stats of ships and modules and the engineering (blueprints, the engineers
offering each grade, materials, effects, experimental effects) in the
Encyclopedia come from <https://github.com/EDCD/coriolis-data>.

- **Licence:** its `LICENSE.md` says the data and JSON files are the
  intellectual property of Frontier Developments plc and subject to
  Frontier's terms and conditions; only the code of Coriolis is MIT. There is
  no free licence for the data: E.D.N.A. uses it as the community's tools do,
  free of charge, for a non-commercial fan tool, and credits Frontier and
  EDCD (`lib/help/third_party.dart`, `assets/CREDITS.txt`, and under every
  page of stats). Should Frontier or EDCD object, remove it.
- **Generated, not fetched:** `tool/update_coriolis.py` turns a checkout of
  the repository into `lib/encyclopedia/coriolis_catalogue.dart` when a
  release is made; the commit and its date are written into the file and
  shown with the stats (`coriolisAsOf`).
- **Names:** modules are named by their journal symbol as in FDevIDs
  (`lib/ship/module_catalogue.dart`), so the Encyclopedia finds them by the
  names it lists; modules FDevIDs lacks are left out, the script lists them.
  Ships named differently from the game are mapped in `SHIP_NAMES`.
- **Stale data:** the stats are those of the day of the commit. Every page of
  stats says so and links to the wiki for the latest.

