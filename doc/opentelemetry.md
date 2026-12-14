# OpenTelemetry

E.D.N.A. can send its log and its state to an
[OpenTelemetry](https://opentelemetry.io) endpoint of the player's own,
usually an [OpenTelemetry Collector](https://opentelemetry.io/docs/collector/),
next to whatever else they watch there. It is off by default and only runs on
a server instance (the one that reads the journal). Turn it on in
**Preferences → Telemetry**.

It is not a service of anyone else: nothing goes to the developers of
E.D.N.A. or to any third party, only to the address the player enters.

## Protocol

[OTLP/HTTP](https://opentelemetry.io/docs/specs/otlp/#otlphttp) with JSON
encoding, gzip-compressed (`lib/telemetry/telemetry.dart`):

| Signal  | Path          | When                                         |
|---------|---------------|----------------------------------------------|
| Logs    | `/v1/logs`    | in batches of at most 512, every 5 seconds   |
| Metrics | `/v1/metrics` | once when turned on, then once a minute      |

The endpoint is a base address; the paths are added to it. Where the
preferences leave something empty, the environment variables of the
OpenTelemetry SDKs fill it in:

| Variable                      | Used for                                  |
|-------------------------------|-------------------------------------------|
| `OTEL_EXPORTER_OTLP_ENDPOINT` | the endpoint, else `http://localhost:4318` |
| `OTEL_EXPORTER_OTLP_HEADERS`  | the headers, `key=value,key=value`        |
| `OTEL_SERVICE_NAME`           | `service.name`, else `edna`               |
| `OTEL_RESOURCE_ATTRIBUTES`    | more resource attributes                  |

The headers set in the preferences are kept in the credential store of the
system, like the API keys.

## Resource

`service.name`, `service.version`, `service.instance.id` (the id of this
E.D.N.A. instance), `host.name`, `host.arch`, `os.type`, `os.version` and
`telemetry.sdk.*`, after the
[semantic conventions](https://opentelemetry.io/docs/specs/semconv/resource/).

## Logs

Every entry of the log from the moment telemetry is turned on: what the debug
page shows in all its streams, the requests to other services included, with
the secrets already blanked out there (`LoggingClient`). Each record has:

- severity `DEBUG` (5), `INFO` (9), `WARN` (13) or `ERROR` (17),
- the message as its body,
- `edna.log.stream`: `app`, `inara`, `edsm`, `eddn`, `spansh`, `frontier`,
  `galnet`, `intra`, `rescue` or `other`,
- `edna.log.detail`: the rest of the entry, e.g. headers and body of a
  request, if there is one.

At most 2048 entries wait to be sent; beyond that the oldest are dropped.

## Metrics

One gauge, `edna.info`, always `1`: its attributes tell the state, as
Prometheus' `*_info` metrics do. In Prometheus it becomes `edna_info`.

| Attribute                   | From                                          |
|-----------------------------|-----------------------------------------------|
| `edna.version`              | the version of E.D.N.A.                       |
| `edna.commit`, `edna.build` | the build pipeline, if it built this one      |
| `edna.installation.method`  | see below                                     |
| `edna.language`             | the language E.D.N.A. shows                   |
| `os.type`, `os.version`     | the operating system                          |
| `elite_dangerous.running`   | the journal; left out while it is being read  |
| `elite_dangerous.version`, `elite_dangerous.build`, `elite_dangerous.language` | the `Fileheader` of the journal |
| `elite_dangerous.odyssey`, `elite_dangerous.horizons`, `elite_dangerous.game_mode` | the `LoadGame` of the journal |

Attributes not known are left out. Nothing about the commander is sent.

`edna.installation.method` is `development` for a debug build, `flatpak`
when in the Flatpak sandbox, `deb` or `rpm` when installed to `/opt/edna`
(`deb` if dpkg knows the package), `source` for a release build not made by
the build pipeline, otherwise `tarball` (Linux), `zip` (Windows), `app`
(macOS) or `apk` (Android).

## Failures

`429`, `502`, `503`, `504` and no answer at all: the batch is kept and sent
again after a pause, which doubles from 5 seconds up to 5 minutes, or lasts
as long as `Retry-After` asks (`RateLimiter`). Any other refusal drops the
batch. The preferences show when the last export went through, or why it
failed. The first failure of a row is logged, the rest are not.

The requests to the endpoint are not themselves logged: they would be sent
again, without end.

## Trying it out

A collector which prints what it gets:

```yaml
# otelcol.yaml
receivers:
  otlp:
    protocols:
      http:
        endpoint: 0.0.0.0:4318
exporters:
  debug:
    verbosity: detailed
service:
  pipelines:
    logs: { receivers: [otlp], exporters: [debug] }
    metrics: { receivers: [otlp], exporters: [debug] }
```

```sh
docker run --rm -p 4318:4318 -v "$PWD/otelcol.yaml:/etc/otelcol/config.yaml" \
  otel/opentelemetry-collector
```
