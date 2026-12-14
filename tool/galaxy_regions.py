"""Bake Codex display lines from Ben Peddell's raster. Run at repo root with NumPy and SciPy."""
import json
import math
from pathlib import Path

import numpy as np
from scipy.optimize import least_squares


DIRECTORY = Path("assets/galaxy/regions")
# The raster has 30 distinct arc radii and radial lines spaced 360/93 degrees
# apart. The first spoke points towards negative Z.
RINGS = 30
SPOKES = 93
ANGLE = math.tau / SPOKES
ARC_STEPS = 16


def fit_grid(raster):
    """Fit the common centre and ring spacing to the midpoints of all changed cell edges."""
    z1, x1 = np.nonzero(raster[:, :-1] != raster[:, 1:])
    z2, x2 = np.nonzero(raster[:-1] != raster[1:])
    x = np.concatenate((x1 + 1, x2 + 0.5))
    z = np.concatenate((z1 + 0.5, z2 + 1))

    def residuals(parameters):
        cx, cz, spacing = parameters
        radius = np.hypot(x - cx, z - cz)
        angle = np.arctan2(x - cx, cz - z)
        ring = radius - np.rint(radius / spacing) * spacing
        spoke = radius * np.sin(angle - np.rint(angle / ANGLE) * ANGLE)
        return np.where(abs(ring) < abs(spoke), ring, spoke)

    # Initial estimates measured on the 2048-square source, in raster cells.
    fit = least_squares(residuals, (1021, 1034, 33.8))
    return np.round(fit.x, 3)


def borders(raster):
    cx, cz, spacing = fit_grid(raster)
    # Sample well inside each tile, away from the ambiguous edge pixels.
    radius = (np.arange(RINGS) + 0.5) * spacing
    angle = (np.arange(SPOKES)[:, None] + 0.5) * ANGLE
    x = (cx + radius * np.sin(angle)).astype(int)
    z = (cz - radius * np.cos(angle)).astype(int)
    regions = np.pad(raster[z, x], ((0, 0), (0, 1)))  # Region zero outside the disc.

    def vertex(ring, tick):
        # Integer ticks make the endpoints identical at joins and across 360 degrees.
        theta = (tick % (SPOKES * ARC_STEPS)) * ANGLE / ARC_STEPS
        x = cx + ring * spacing * math.sin(theta)
        z = cz - ring * spacing * math.cos(theta)
        # A stroke instance consists of two X/Z positions in light years.
        return (-49985 + x * 4096 / 83, -24105 + z * 4096 / 83)

    # Emit each shared edge just once. Spokes stay straight and meet the
    # tessellated arcs exactly at their endpoints, including T-junctions.
    for spoke in range(SPOKES):
        start = spoke * ARC_STEPS
        for ring in range(RINGS):
            region = regions[spoke, ring]
            if region != regions[spoke - 1, ring]:
                yield vertex(ring, start), vertex(ring + 1, start)
            if region != regions[spoke, ring + 1]:
                for tick in range(start, start + ARC_STEPS):
                    yield vertex(ring + 1, tick), vertex(ring + 1, tick + 1)


if __name__ == "__main__":
    source = json.loads((DIRECTORY / "RegionMapData.json").read_text(encoding="utf-8"))
    raster = np.array([
        [region for count, region in row for _ in range(count)]
        for row in source["regionmap"]
    ], dtype=np.uint8)
    lines = np.array(list(borders(raster)), dtype="<f4")
    lines.tofile(DIRECTORY / "borders.bin")
