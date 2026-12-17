# Body prediction

E.D.N.A. estimates the chance of at least one body of each type in the current system. The outcomes can overlap. A terraformable Water world counts towards both estimates. The Ammonia world target uses the journal class `Ammonia world` and excludes gas giants with ammonia-based life.

The panel appears after the first discovery scan of a visit, once a star has been recorded and at least one estimate reaches its display threshold. It disappears when the FSS survey is complete. A strong highlight marks a promising system relative to the rarity of the outcome. An 8% chance still implies a 92% chance of finding no such world.

| Body type | Show | Highlight | Strong |
|---|---:|---:|---:|
| Earth-like world | 2% | 3% | 5% |
| Terraformable planet | 30% | 50% | 65% |
| Water world | 15% | 25% | 35% |
| Ammonia world | 3% | 5% | 8% |
| Ringed Earth-like world | 0.1% | 0.3% | 0.5% |
| Earth-like moon | 0.1% | 0.3% | 0.5% |

Both rare outcomes require the journal class `Earthlike body`. A ringed world has rings of its own. A moon has a planet in its parent chain, including moons of moons. A ringed Earth-like moon counts towards both estimates and the general Earth-like estimate.

The two rare estimates appear independently of the 2% Earth-like threshold. They apply only while the discovery scan leaves bodies unresolved and automatic scans have yet to reveal an Earth-like world. The percentages refer to the whole system. A green 0.5% estimate still means about one chance in 200.

## Journal inputs

The [tracker](../lib/exploration/honk_tracker.dart) keeps the first eligible measurement of each body in this visit, including the arrival star if the commander waits before firing the discovery scanner. The honk and its companion events sometimes arrive in different orders. New eligible events through five seconds after the first `FSSDiscoveryScan` update the estimate. The tracker clears its inputs when the system changes or the survey is complete.

The [offline model](../lib/exploration/honk_model.dart) turns these events into 332 inputs.

- 32 system measurements include body counts, belt clusters, stellar hierarchy, total mass and combined light.
- 220 stellar measurements cover the four most massive stars separately and pool any others by column. Stellar `AutoScan`, `Detailed` and `Basic` records carry `StarType`, `Subclass`, `Luminosity`, physical properties, orbital elements, parent chains and belt data.
- 36 measurements describe nearby planets scanned automatically. Manual planet scans and terraformability flags are excluded.
- 40 measurements describe `ScanBaryCentre` orbits referenced by stellar parent chains. The three widest orbits have individual rows. Further ones share a pooled row. Each row includes the seven orbital elements, number of member stars, total stellar mass and a light-scaled periapsis distance.
- Four measurements estimate the mass distribution of unresolved bodies from discovery progress. Missing or inconsistent readings leave these inputs empty.

### Discovery progress

In local journal replays, the weight of a body with mass *m* in Earth masses was consistent with `max(1, 5 + log10(m))`. The conversion used for stars is 333,073 Earth masses per solar mass. This empirical approximation may change with the game. Belts and orbital centres carry no weight in this calculation.

Let *S* be the total stellar weight, *A* the weight of automatic planet scans preceding the honk in journal order, and *B* the weight of all automatic planet scans in the window. Several events can have the same timestamp. The estimated weight still unresolved is `(S + A) / Progress - S - B`. It constrains the geometric mean mass of unresolved bodies. Many different sets of planets can have the same value.

## Training and verification

The bundled `edmap-honk-v3` asset contains four base LightGBM forests and three more for the rare Earth-like variants. All seven share the same 332 inputs. Training used 16,920,547 distinct fully scanned systems. The October 2026 validation set contained 448,711 systems. The [November 2026 evaluation set](https://edgalaxydata.space/EDDN/2026-11/) contained 410,014. System addresses are disjoint between these sets. The archive matches events by uploader, system and time from 60 seconds before to five seconds after discovery. A live visit can also retain earlier arrivals.

Of the training systems, 11,026,490 qualified for the rare estimates. These included 1,839 systems with a ringed Earth-like world and 1,561 with an Earth-like moon. Two forests trained on the Earth-like systems estimate the chance of each variant given an Earth-like world. Multiplying by the general Earth-like probability gives a system-wide estimate. For rings, the model averages that result with a direct estimate trained on all eligible systems, capped at the general Earth-like probability before averaging.

The archived discovery events lack `Progress`. For training and archive evaluation, the total mass weight from complete scans reconstructs the six-decimal fraction for a honk preceding automatic planet scans. Only aggregate progress enters the calculation. The game supplies the original fraction at runtime. A random 7.5% of training examples omit the reading to support missing data. In an independent replay of 953 complete visits, reconstructed progress accounting for journal order differed from recorded progress by at most 0.000031. Fully scanned systems are a selected sample. Accuracy can vary with region and play style.

Thanks to the commanders who shared their scans through [EDDN](https://github.com/EDCD/EDDN) and to [edgalaxydata.space](https://edgalaxydata.space/EDDN/) for archiving the data. The [test fixtures](../test/exploration/fixtures/honk_model.json) contain anonymised input sequences, feature vectors and reference predictions. Replace the asset and feature code together and recheck the thresholds when retraining.

### How often does a strong highlight pay off?

These November results use 259,704 systems that both versions could score and that still had unresolved bodies. Progress was reconstructed as described above. Counts refer to systems containing at least one matching body.

| Strong highlight | V3 hits | V3 highlighted | Hit rate |
|---|---:|---:|---:|
| Earth-like world | 1,717 | 23,671 | 7.3% |
| Terraformable planet | 34,370 | 41,911 | 82.0% |
| Water world | 15,412 | 32,879 | 46.9% |
| Ammonia world | 842 | 8,653 | 9.7% |

For Ammonia worlds the V2 hit rate was 313 hits in 3,173 highlighted systems (9.9%). V3 identifies more candidates at the same threshold with a similar fraction of successful visits. A strong highlight alone is a weak reason to make a detour.

The rare estimates were evaluated separately on 267,141 eligible November systems. The table shows hits divided by systems at or above each threshold. Only a few systems reached green and contained the predicted variant, so the observed rates are imprecise.

| Variant | All eligible | Show | Highlight | Strong |
|---|---:|---:|---:|---:|
| Ringed Earth-like world | 57 / 267,141 | 47 / 13,729 | 21 / 3,492 | 9 / 792 |
| Earth-like moon | 40 / 267,141 | 24 / 12,630 | 9 / 2,263 | 3 / 576 |
