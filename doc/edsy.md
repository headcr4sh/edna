# EDSY

A ship builder of the community by taleden: <https://edsy.org>, source at
<https://github.com/taleden/EDSY>. E.D.N.A. links to it; it fetches nothing
from it.

- **The link:** the loadout panel opens the player's ship at
  `https://edsy.org/#/I=<code>`: the game's last `Loadout` event, gzipped
  JSON, base64url, `=` written `%3D` - as EDMarketConnector does
  (`plugins/edsy.py`, `plugins/common_coreutils.py`).
- **Privacy:** the code is in the fragment, which the browser does not send
  to the server; EDSY reads it in the page.
- **Where:** the server encodes the event (`encodeShipBuild` in
  `lib/ship/shipyard_links.dart`, it has gzip) and sends the code with the
  ship (`ShipLoadout.buildCode`); every client builds the link from it
  (`Shipyard.edsy.url`: fixed prefix, only base64url letters).
- **Its data:** the repository states no licence, so E.D.N.A. bundles none
  of EDSY's data. Module names come from EDCD's FDevIDs.
