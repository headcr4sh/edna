# EDAssets (edassets.org)

[EDAssets](https://edassets.org) by CMDR SpyTec collects Elite Dangerous
assets: vectors of the game's icons and logos, and fan-made ones. Its code
and the assets it adds are on GitHub,
<https://github.com/SpyTec/EDAssets>, under the MIT licence. The site says it
uses imagery of Elite Dangerous with the permission of Frontier Developments
plc, for non-commercial purposes.

## What E.D.N.A. bundles

The four wing icons ("Wings icon #1" to "#4", marked as fan-made, designed by
CMDR SpyTec): the hexagon, cross, diamond and triangle the game gives the
members of a wing, in its cyan, in a ring.

- **Files:** `assets/wing/wing_1.png` ... `wing_4.png` and their resolution
  variants, rendered on 2026-12-15 from `public/static/img/wings/
  wings-icon-0{1..4}.svg` of the repository. The orange segment arc below each
  ring is left out and the image is cropped to the ring: it looks like a
  readout, and E.D.N.A. has no such data about wing mates.
- **Licence:** MIT, notice in `assets/licenses/EDAssets-MIT.txt`, credited in
  `lib/help/third_party.dart` and `assets/CREDITS.txt`, and named under the
  members on the Wing page.
- **Use:** the Wing page (`lib/status/wing_page.dart`, `WingSymbol`). The
  journal does not tell the wing slot, and so the symbol, the game gives
  each commander: E.D.N.A. assigns them in the order of joining
  (`Wing.symbolOf`) and says so on the page. Nothing is shown when even that
  order is unknown (the wing was joined before the journal E.D.N.A. reads).

Nothing is fetched from edassets.org at run time.

## Updating

Download the SVGs from the repository, remove the elements filled
`#D73D0B`, set the view box to `0 0 391.001 391.001`, and render 40 px PNGs
(and 1.5x, 2x, 3x, 4x) with an 8-bit palette. Update the date above and in
`assets/CREDITS.txt`.
