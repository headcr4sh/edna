import 'package:flutter/services.dart' show appBuildName, appBuildNumber;

/// The version of E.D.N.A., following [Semantic Versioning](https://semver.org).
///
/// Flutter passes the `version` of `pubspec.yaml` (without the build number
/// after the `+`) to every `flutter run`, `flutter build` and `flutter test`,
/// unless `--build-name` overrides it.
const String ednaVersion = appBuildName ?? 'undefined';

/// [ednaVersion] as sent to services which want one: never `undefined`,
/// which a build without a version would say.
const String ednaServiceVersion = ednaVersion == 'undefined'
    ? '0.0.0-unknown'
    : ednaVersion;

/// The build number: the part of `version` in `pubspec.yaml` after the `+`,
/// unless `--build-number` overrides it, as the build pipeline
/// (`.github/workflows/build.yml`) does with the number of commits.
const String? ednaBuildNumber = appBuildNumber;

/// The shortened hash of the git commit E.D.N.A. was built from, if known.
///
/// Only set by the build pipeline, with `--dart-define=EDNA_COMMIT=<hash>`.
const String? ednaCommit = bool.hasEnvironment('EDNA_COMMIT')
    ? String.fromEnvironment('EDNA_COMMIT')
    : null;

/// The version for display, with the commit if known: `1.0.0 (abc1234)`.
const String ednaVersionDisplay = ednaCommit == null
    ? ednaVersion
    : '$ednaVersion ($ednaCommit)';

/// The `User-Agent` E.D.N.A. sends to every service it talks to: its name,
/// its version and where to reach its developers.
const String ednaUserAgent =
    'E.D.N.A./${ednaVersion == 'undefined' ? '0.0.0-dev' : ednaVersion} '
    '(+https://github.com/headcr4sh/edna)';

/// Where the releases of E.D.N.A. are downloaded.
final Uri ednaReleasesUrl = Uri.https('github.com', '/headcr4sh/edna/releases');
