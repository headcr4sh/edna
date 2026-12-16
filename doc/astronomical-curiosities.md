# Astronomical curiosities

Explore lists interesting stars, planets and moons under **Interesting bodies**. Hover over a tag to see the measurement or select a body name for the full scan details. For a close encounter, each participant has a tag identifying the other. Stars count as complete once scanned. Planets and moons count as complete once mapped.

Open **Exploration options** in the System Map or Orrery toolbar in Explore. Select a row to toggle a criterion. The arrows beside **Biological signals**, **Stars** and **Astronomical curiosities** open their settings without changing whether the criterion is enabled.

**Stars** initially includes neutron stars, black holes, supermassive black holes, white dwarfs, Wolf-Rayet stars, carbon stars, S and MS stars, supergiants, Herbig Ae/Be stars and class O stars. You can change this selection independently of **Astronomical curiosities**. A close pair can still appear when its stellar class is turned off.

A body appears if it meets any enabled criterion. Earth-like worlds, water worlds, ammonia worlds, terraformable bodies, biological signals, noteworthy surface signals and astronomical curiosities are enabled by default. **First to map** is optional and requires the journal to report that the body was previously unmapped.

Under **Biological signals**, set a minimum value per signal and a minimum total per body. E.D.N.A. adds up only signals whose highest predicted payout reaches the signal minimum. At least one signal must qualify and the sum must reach the body minimum. Each signal counts once, even if several species are possible. Confirmed species replace their predictions as you scan.

Both limits default to zero. Bodies with incomplete predictions remain interesting while the biological criterion is enabled. The separate **Biological signals** list and the system value estimate still include all signals.

You can switch individual curiosities on and off and edit the limits below. Press Enter or leave a field to apply its value. Switching off the entire group retains your choices. The settings are saved on this device. **Reset to defaults** restores the original criteria and limits.

An EDSM label identifies a body known only from the community data already loaded for the system. Journal measurements take precedence. The checks run locally and make no extra requests.

## Can the surfaces touch?

For a moon and its planet, the closest distance between centres is the [periapsis distance](https://science.nasa.gov/universe/glossary/) `a × (1 − e)`, where `a` is the semi-major axis and `e` is the eccentricity. Subtract both radii to get the estimated gap. A gap of 1,000 km or less is a close approach. At zero or below, the tag warns of possible surface contact.

For a binary, add the two semi-major axes about the shared barycentre first. The components must agree in period and eccentricity. When known, their inclinations must match and their periapsides must be opposite for an eccentric orbit. Other planets can also orbit that barycentre.

For two independent planets or moons orbiting the same star, planet or barycentre, the check looks for points on the two orbital ellipses within the sum of the radii. It needs the inclination, ascending node and argument of periapsis of both orbits. [Canonn explains](https://github.com/canonn-science/EDMC-Canonn/releases/tag/7.7.0) why comparing radial distances alone can be misleading. A possible encounter means the paths come close enough in three dimensions. The bodies may reach those points at different times. The numerical search can miss grazing passes. The [Reienadi Colliders](https://edastro.com/gec/view/295) are a documented example of a pair that passes this check.

## What else triggers a finding by default?

The [EDAstro lists of unusual planets and moons](https://edastro.com/mapcharts/files.html) by CMDR Orvidius supply the criteria for short orbits, eccentric orbits, tiny worlds and deeply nested moons. Two more defaults use the last qualifying measurement in a published ranking. These snapshots stay fixed until updated in E.D.N.A. The remaining limits are E.D.N.A. settings.

| Finding | What to look for |
|---|---|
| Fast orbit | An orbital period of four hours or less in either direction. When both periods match within a second, the combined finding uses the same four-hour default. |
| Fast rotation | A rotation period of at most 2 h 38 min 45.326288 s in either direction. This was the longest period in [EDAstro's 10,000 fastest rotations](https://edastro.com/mapcharts/files/shortest-rotation-planets.csv) on 2026-12-15. |
| Extreme spin | Equatorial centrifugal acceleration `4π²R/T²` reaches or exceeds the reported surface gravity, using radius in metres and rotation period in seconds. This comparison assumes a sphere and ignores material strength. |
| Giant in the sky | At closest approach the other body spans at least 60° from the facing surface of a landable world. The estimated angular diameter is `2 × asin(other radius / distance to its centre)`. |
| Highly eccentric orbit | Eccentricity of at least 0.999 for any planet or moon. A separate rule includes landable bodies from 0.9. A match on both lists produces one tag. |
| Extreme axial tilt | An axis within half a degree of lying in the orbital plane. |
| Moon in a ring gap or near an edge | The moon fits between two rings throughout its orbit, or clears an edge by at most 88.7 km. This was the largest gap in [EDAstro's 1,000 smallest ring gaps](https://edastro.com/mapcharts/files/moons-smallest-ring-gaps.csv) on 2026-12-16. E.D.N.A. checks the closest radial clearance over the entire orbit, including the moon’s radius. |
| Unusual rings | A ringed moon, Earth-like world, water world or ammonia world, or a ring extending at least 1,000,000 km from the centre of a planet. Asteroid belts are excluded. |
| Deeply nested moon | At least three planetary ancestors, ignoring barycentres. |
| Extreme landing conditions | A landable body with at least 3 g surface gravity or a surface temperature of at least 1,500 K. |
| Tiny world | Radius under 190 km. |
