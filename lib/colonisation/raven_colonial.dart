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

/// The construction types published by Raven Colonial for its planner.
const ravenBuildTypesUrl =
    'https://raw.githubusercontent.com/njthomson/RavenColonialWeb/main/'
    'src/assets/colonization-costs2.json';

typedef RavenBuildType = ({String name, bool orbital, Set<String> layouts});
typedef RavenBuildTypes = Map<String, RavenBuildType>;
typedef RavenRegistrationSubmit =
    Future<RavenProject> Function(
      ConstructionDepot depot, {
      required String buildName,
      String? buildType,
      String? planId,
    });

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

  Map<String, Object?> toJson() => {'buildId': buildId};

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

/// A project that already exists, or the choices for registering a new one.
final class RavenRegistration {
  const RavenRegistration({
    this.project,
    this.canCreate = false,
    this.types = const {},
    this.plans = const {},
  });

  final RavenProject? project;
  final bool canCreate;
  final Map<String, String> types;
  final Map<String, String> plans;

  Map<String, Object?> toJson() => {
    if (project case final existing?) 'project': existing.toJson(),
    'canCreate': canCreate,
    'types': types,
    'plans': plans,
  };

  factory RavenRegistration.fromJson(final Map<String, Object?> json) =>
      RavenRegistration(
        project: RavenProject.tryFromJson(json['project']),
        canCreate: json['canCreate'] == true,
        types: (json['types'] as Map).cast<String, String>(),
        plans: (json['plans'] as Map).cast<String, String>(),
      );
}

/// An expected restriction reported by the server to the registration dialog.
final class RavenRegistrationException implements Exception {
  const RavenRegistrationException(this.reason);

  final String reason;

  @override
  String toString() => 'Raven Colonial registration: $reason';
}

Map<String, Object?> ravenProjectParams(
  final ConstructionDepot depot, {
  final bool linkOnly = true,
}) => {
  'systemAddress': depot.systemAddress,
  'marketId': depot.marketId,
  if (linkOnly) 'linkOnly': true,
};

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
    ravenProjectParams(depot),
  );
  return RavenProject.tryFromJson(answer);
}

/// Loads the choices from the EDNA server, without exposing its API key.
Future<RavenRegistration> fetchRavenRegistration(
  final ConstructionDepot depot,
) async {
  final answer = await _registrationRequest(DataKind.ravenRegistration, depot);
  final options = RavenRegistration.fromJson(answer);
  if (options.project case final project?) {
    await rememberRavenProject(depot, project);
  }
  return options;
}

/// Registers the depot through the player's server after confirmation.
Future<RavenProject> registerRavenProject(
  final ConstructionDepot depot, {
  required final String buildName,
  final String? buildType,
  final String? planId,
}) async {
  final answer = await _registrationRequest(DataKind.ravenRegister, depot, {
    'buildName': buildName,
    'buildType': ?buildType,
    'planId': ?planId,
  });
  final project = RavenProject.tryFromJson(answer);
  if (project == null) throw const FormatException('Missing Raven project ID');
  await rememberRavenProject(depot, project);
  return project;
}

Future<Map<String, Object?>> _registrationRequest(
  final DataKind kind,
  final ConstructionDepot depot, [
  final Map<String, Object?> fields = const {},
]) async {
  final answer = await RemoteData.instance.get(kind, {
    'marketId': depot.marketId,
    ...fields,
  });
  if (answer case {'error': final String reason}) {
    throw RavenRegistrationException(reason);
  }
  if (answer is! Map<String, Object?>) {
    throw const FormatException('Invalid Raven registration response');
  }
  return answer;
}

/// A successful registration replaces any cached "no project" answer.
Future<void> rememberRavenProject(
  final ConstructionDepot depot,
  final RavenProject project,
) => RemoteData.instance.remember(
  DataKind.ravenProject,
  ravenProjectParams(depot),
  project.toJson(),
);
