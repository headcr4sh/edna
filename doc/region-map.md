# EliteDangerousRegionMap

Ben Peddell [traced region boundaries on the in-game Galaxy Map](https://github.com/klightspeed/EliteDangerousRegionMap/tree/6c1191a58e1e593966f44f16235ab39d1ad24d84#readme). The resulting [RegionMapData.json](https://github.com/klightspeed/EliteDangerousRegionMap/blob/6c1191a58e1e593966f44f16235ab39d1ad24d84/RegionMapData.json) contains run-length encoded rows and names for 42 Codex regions. Boundaries are approximate, especially close to an edge.

E.D.N.A. uses the original raster for system lookups and label positions. For display, the borders follow concentric arcs and radial lines fitted to the raster. Close to a boundary the drawn line can differ slightly from the cell used for the lookup.

Run `python3 tool/galaxy_regions.py` from the repository root with NumPy and SciPy to regenerate `assets/galaxy/regions/borders.bin`. The app loads those line segments directly. Retain the [MIT notice](../assets/licenses/EliteDangerousRegionMap.txt), copyright © 2020 Ben Peddell.
