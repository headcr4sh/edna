# Astronomical curiosities

Explore shows this panel under **Bodies** when a scan reveals something worth seeing. Select either body to inspect its measurements. An EDSM label identifies a body known only from the community data already loaded for the system. Journal measurements take precedence. The checks run locally and make no extra requests.

## Can the surfaces touch?

For a moon and its planet, the closest distance between centres is the [periapsis distance](https://science.nasa.gov/universe/glossary/) `a × (1 − e)`, where `a` is the semi-major axis and `e` is the eccentricity. Subtract both radii to get the estimated gap. A gap of 1,000 km or less is a close approach. At zero or below, the panel flags possible surface contact.

For a binary, add the two semi-major axes about the shared barycentre first. The components must agree in period and eccentricity. When known, their inclinations must match and their periapsides must be opposite for an eccentric orbit. Other planets can also orbit that barycentre.

For two independent planets or moons orbiting the same star, planet or barycentre, the check looks for points on the two orbital ellipses within the sum of the radii. It needs the inclination, ascending node and argument of periapsis of both orbits. [Canonn explains](https://github.com/canonn-science/EDMC-Canonn/releases/tag/7.7.0) why comparing radial distances alone can be misleading. A possible encounter means the paths come close enough in three dimensions. The bodies may reach those points at different times. The numerical search can miss grazing passes. The [Reienadi Colliders](https://edastro.com/gec/view/295) are a documented example of a pair that passes this check.

## What else triggers a finding?

E.D.N.A. uses its own thresholds, informed by the [EDAstro lists of unusual planets and moons](https://edastro.com/mapcharts/files.html). The thresholds help pick destinations. They make no claim to a galactic record.

| Finding | What to look for |
|---|---|
| Fast orbit or rotation | A period under six hours in either direction. Periods matching within a second share one entry. |
| Extreme spin | Equatorial centrifugal acceleration `4π²R/T²` reaches or exceeds the reported surface gravity, using radius in metres and rotation period in seconds. This comparison assumes a sphere and ignores material strength. |
| Giant in the sky | At closest approach the other body spans at least 60° from the facing surface of a landable world. The estimated angular diameter is `2 × asin(other radius / distance to its centre)`. |
| Highly eccentric orbit or extreme axial tilt | Eccentricity of at least 0.9 or an axis within half a degree of lying in the orbital plane. |
| Moon in a ring gap or near an edge | The moon fits between two rings throughout its orbit, or clears an edge by at most 250 km. Clearance is radial and includes the moon’s radius. |
| Unusual rings | A ringed moon, Earth-like world, water world or ammonia world, or a ring extending at least 1,000,000 km from the centre of a planet. Asteroid belts are excluded. |
| Deeply nested moon | At least three planetary ancestors, ignoring barycentres. |
| Extreme landing conditions | A landable body with at least 3 g surface gravity or a surface temperature of at least 1,500 K. |
| Tiny world | Radius under 250 km. |
