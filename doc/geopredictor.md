# GeoPredictor

The geology forecasts in Explore use the observations behind [GeoPredictor](https://github.com/mcmuttons/GeoPredictor) by mcmuttons and contributors. See the [MIT notice](../assets/licenses/GeoPredictor-MIT.txt). The [Deep Space Network guide](https://ed-dsn.net/en/poi-surface-2/) describes general relationships between volcanism and surface features. GeoPredictor distinguishes additional cases by body class and intensity of volcanism.

The FSS and DSS report a geological signal count. Mapping alone does not identify individual features. Once a signal is reported, E.D.N.A. matches the body's measurements against the rules. Each candidate corresponds to a [Canonn Codex entry](canonn.md). The reported count can understate the number of distinct features.

The Geo tooltip and body details show features confirmed by a `CodexEntry` for that body above the remaining predictions. The optional Geological signals filter in Interesting bodies accepts any reported count above zero when all types are selected. Narrowing the selection requires at least one confirmed or predicted feature of a selected type.

The rules run locally in `lib/exploration/geo_prediction.dart`. No connection to GeoPredictor or Observatory Core is required.
