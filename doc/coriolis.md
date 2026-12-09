# Coriolis

A ship builder of the community, maintained by EDCD: <https://coriolis.io>.
E.D.N.A. links to it; it fetches nothing from it.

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
