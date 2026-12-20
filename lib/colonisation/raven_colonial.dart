import 'package:edna/colonisation/colonisation_tracker.dart'
    show ConstructionDepot;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/network/rate_limiter.dart' show RateLimiter;

/// Raven Colonial: colonisation projects which commanders plan and supply
/// together, <https://ravencolonial.com>. See `doc/ravencolonial.md`.
const ravenColonialSite = 'https://ravencolonial.com';

/// Where its API answers, see <https://ravencolonial.net/about>.
const ravenColonialApiHost = 'ravencolonial.net';

/// Shared by project lookups and uploads.
final ravenColonialLimiter = RateLimiter(
  'Raven Colonial',
  minGap: const Duration(seconds: 2),
);

/// The fields needed by older clients that show the project summary.
const ravenProjectFields = [
  'buildId',
  'buildName',
  'architectName',
  'timeDue',
  'complete',
  'commodities',
  'commanders',
  'linkedFC',
];

/// A link target for a construction project at Raven Colonial.
final class RavenProject {
  const RavenProject({required this.buildId});

  final String buildId;

  Uri get url => Uri.parse(
    ravenColonialSite,
  ).replace(path: '/', fragment: 'build=${Uri.encodeQueryComponent(buildId)}');

  static RavenProject? tryFromJson(final Object? json) => switch (json) {
    {'buildId': final String id} when id.trim().isNotEmpty => RavenProject(
      buildId: id,
    ),
    _ => null,
  };
}

/// The project at Raven Colonial for the construction site [depot], `null`
/// if commanders track none there - or if the system of the site is not
/// known yet (the player has not docked there since E.D.N.A. kept it).
/// Servers ask Raven Colonial, clients their server; both keep the answer
/// for a while, see [RemoteData].
Future<RavenProject?> fetchRavenProject(
  final ConstructionDepot depot, {
  final RemoteData? data,
}) async {
  final system = depot.systemAddress;
  if (system == null) return null;
  final answer = await (data ?? RemoteData.instance).get(
    DataKind.ravenProject,
    {'systemAddress': system, 'marketId': depot.marketId, 'linkOnly': true},
  );
  return RavenProject.tryFromJson(answer);
}
