"""Rebuild assets/fonts/EdnaIcons.ttf with Python and fontTools."""

from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

# Match the 1000-unit em, advance and outer stroke of the ICARUS ship.
# Coordinates start at the top left. The inner facets cut holes in the hull.
pen = TTGlyphPen(None)
empty = pen.glyph()
for contour in [
    [(121, 750), (121, 615), (497, 250), (735, 250), (1111, 615), (1111, 750)],
    [(193, 678), (248, 678), (456, 390), (193, 645)],
    [(290, 678), (592, 448), (515, 368)],
    [(616, 425), (716, 322), (516, 322)],
    [(337, 678), (895, 678), (616, 469)],
    [(640, 448), (942, 678), (717, 368)],
    [(984, 678), (1039, 678), (1039, 645), (776, 390)],
]:
    x, y = contour[0]
    pen.moveTo((x, 1000 - y))
    for x, y in contour[1:]:
        pen.lineTo((x, 1000 - y))
    pen.closePath()

font = FontBuilder(1000, isTTF=True)
font.font.recalcTimestamp = False
font.font["head"].created = font.font["head"].modified = 3800000000
font.setupGlyphOrder([".notdef", "cobra"])
font.setupCharacterMap({0xE001: "cobra"})
font.setupGlyf({".notdef": empty, "cobra": pen.glyph()})
font.setupHorizontalMetrics({".notdef": (1000, 0), "cobra": (1232, 121)})
font.setupHorizontalHeader(ascent=1000, descent=0)
font.setupNameTable({"familyName": "EdnaIcons", "styleName": "Regular",
                     "fullName": "EdnaIcons Regular", "psName": "EdnaIcons-Regular"})
font.setupOS2(sTypoAscender=1000, sTypoDescender=0, usWinAscent=1000, usWinDescent=0)
font.setupPost()
font.save(Path(__file__).resolve().parents[1] / "assets/fonts/EdnaIcons.ttf")
