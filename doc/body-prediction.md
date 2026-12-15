# Body prediction

The bundled v2 model uses the `edmap-honk-v1` file format. It estimates the chance of at least one Earth-like world, terraformable planet or water world in the current system. The outcomes can overlap. E.D.N.A. scores the discovery scan and local stellar AutoScans from 60 seconds before to 5 seconds after it. The model runs offline.

The December 15, 2026 model was trained on 16,642,701 distinct systems from the [EDDN archive](https://edgalaxydata.space/EDDN/). The [November 2026 evaluation set](https://edgalaxydata.space/EDDN/2026-11/) contained 402,379 systems excluded from training and validation. Thanks to the commanders who shared their scans through [EDDN](https://github.com/EDCD/EDDN) and to edgalaxydata.space for archiving the stream. Fully scanned systems are a selected sample, and rare outcomes limit calibration.

The minimum scores shown are 2% for Earth-like worlds, 30% for terraformable planets and 15% for water worlds. The panel disappears once the FSS is complete. These scores apply to the system as a whole.

The asset contains three LightGBM forests, in Earth-like, terraformable, water order. [The fixture](../test/exploration/fixtures/honk_model.json) records the inputs and expected probabilities from the training implementation. Check the fixture and re-evaluate the display thresholds when replacing the weights.
