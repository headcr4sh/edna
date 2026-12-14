# Body prediction

The bundled `edmap-honk-v1` model estimates the chance of at least one Earth-like world, terraformable planet or water world in the current system. The outcomes can overlap. E.D.N.A. scores the discovery scan and local stellar AutoScans from 60 seconds before to 5 seconds after it. The model runs offline.

The December 14, 2026 baseline used 100,543 fully scanned procedural systems from the [December 7–13 EDDN captures](https://edgalaxydata.space/EDDN/2026-12/). The [November 28–29 evaluation set](https://edgalaxydata.space/EDDN/2026-11/) contained 33,968 systems after excluding addresses seen during training. Thanks to the commanders who shared their scans through [EDDN](https://github.com/EDCD/EDDN) and to edgalaxydata.space for archiving the stream. Fully scanned systems are a selected sample, and rare outcomes limit calibration.

The minimum scores shown are 2% for Earth-like worlds, 30% for terraformable planets and 15% for water worlds. The panel disappears once the FSS is complete. These scores apply to the system as a whole.

The asset contains three LightGBM forests, in Earth-like, terraformable, water order. [The fixture](../test/exploration/fixtures/honk_model.json) records the inputs and expected probabilities from the training implementation. Check the fixture and re-evaluate the display thresholds when replacing the weights.
