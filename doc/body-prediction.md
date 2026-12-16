# Body prediction

The bundled v2 model uses the `edmap-honk-v1` file format. It estimates the chance of finding at least one body of each type in the current system. The outcomes can overlap. E.D.N.A. scores the discovery scan and local stellar AutoScans from 60 seconds before to 5 seconds after it. The model runs offline.

The model was trained on 16,642,701 distinct systems from the [EDDN archive](https://edgalaxydata.space/EDDN/). The [November 2026 evaluation set](https://edgalaxydata.space/EDDN/2026-11/) contained 402,379 systems excluded from training and validation. Thanks to the commanders who shared their scans through [EDDN](https://github.com/EDCD/EDDN) and to edgalaxydata.space for archiving the stream. Fully scanned systems are a selected sample, and rare outcomes limit calibration.

The panel shows each prediction once its score reaches the display threshold. It disappears when the FSS scan is complete.

| Body type | Show | Highlight | Strong |
|---|---:|---:|---:|
| Earth-like world | 2% | 3% | 5% |
| Terraformable planet | 30% | 50% | 65% |
| Water world | 15% | 25% | 35% |
| Ammonia world | 3% | 5% | 8% |

The asset contains one LightGBM forest per body type. The ammonia target uses the exact journal class `Ammonia world` and excludes gas giants with ammonia-based life. [The fixture](../test/exploration/fixtures/honk_model.json) records the inputs and expected probabilities from the training implementation. Check the fixture and re-evaluate the display thresholds when replacing the weights.
