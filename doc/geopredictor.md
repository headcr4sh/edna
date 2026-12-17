# GeoPredictor

The geology forecasts in Explore use the observations behind [GeoPredictor](https://github.com/mcmuttons/GeoPredictor) by mcmuttons and contributors. See the [MIT notice](../assets/licenses/GeoPredictor-MIT.txt). The [Deep Space Network guide](https://ed-dsn.net/en/poi-surface-2/) describes general relationships between volcanism and surface features. GeoPredictor distinguishes additional cases by body class and intensity of volcanism.

Once a geological signal has been reported, E.D.N.A. matches those conditions against the body's measurements. Each candidate is a [Canonn Codex entry](canonn.md). The Geo tag lists possible features still to identify. The reported signal count can understate the number of distinct features. Each confirmed feature replaces its own prediction. Unrecognised conditions give no prediction.

The rules run locally in `lib/exploration/geo_prediction.dart`. No connection to GeoPredictor or Observatory Core is required.
