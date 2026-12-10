import 'package:edna/colonisation/colonisation_tracker.dart'
    show ConstructionDepot;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/network/protocol.dart' show DataKind;

/// Raven Colonial: colonisation projects which commanders plan and supply
/// together, <https://ravencolonial.com>. See `doc/ravencolonial.md`.
const ravenColonialSite = 'https://ravencolonial.com';

/// Where its API answers, see <https://ravencolonial.net/about>.
const ravenColonialApiHost = 'ravencolonial.net';

/// The fields of a project E.D.N.A. shows - and keeps: the rest of Raven
/// Colonial's answer is dropped when it arrives, see `DirectFetchers`.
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

/// A construction project at Raven Colonial, as far as E.D.N.A. shows it.
final class RavenProject {
  const RavenProject({
    required this.buildId,
    required this.name,
    this.architect,
    this.due,
    this.complete = false,
    this.need = const {},
    this.assigned = const {},
    this.carriers = const [],
  });

  final String buildId;
  final String name;

  /// The commander who planned the system.
  final String? architect;
  final DateTime? due;
  final bool complete;

  /// Tons still needed, by commodity symbol (`steel`), as the commanders of
  /// the project counted them.
  final Map<String, int> need;

  /// The commodities each commander took on, by commander.
  final Map<String, List<String>> assigned;

  /// The fleet carriers which supply the project, by name.
  final List<String> carriers;

  /// The page of the project.
  Uri get url => Uri.parse('$ravenColonialSite/#build=$buildId');

  /// Tons still needed in all.
  int get remaining => need.values.fold(0, (a, n) => a + n);

  /// What [commander] took on and is still needed, most first. Raven
  /// Colonial keeps names in lower case.
  List<MapEntry<String, int>> assignedTo(final String commander) {
    final name = commander.toLowerCase();
    final mine = {
      for (final e in assigned.entries)
        if (e.key.toLowerCase() == name) ...e.value,
    };
    return [
      for (final symbol in mine)
        if ((need[symbol] ?? 0) > 0) MapEntry(symbol, need[symbol]!),
    ]..sort((a, b) => b.value.compareTo(a.value));
  }

  static int? _int(final Object? v) => v is num
      ? v.toInt()
      : v is String
      ? int.tryParse(v)
      : null;

  /// Raven Colonial's answer, `null` if it is not one of a project.
  static RavenProject? tryFromJson(final Object? j) {
    if (j is! Map || j['buildId'] is! String) return null;
    final commodities = j['commodities'];
    final commanders = j['commanders'];
    final carriers = j['linkedFC'];
    return RavenProject(
      buildId: j['buildId'] as String,
      name: j['buildName'] is String ? j['buildName'] as String : '',
      architect: j['architectName'] is String && '${j['architectName']}' != ''
          ? j['architectName'] as String
          : null,
      due: DateTime.tryParse('${j['timeDue']}'),
      complete: j['complete'] == true,
      need: {
        if (commodities is Map)
          for (final e in commodities.entries)
            '${e.key}'.toLowerCase(): ?_int(e.value),
      },
      assigned: {
        if (commanders is Map)
          for (final e in commanders.entries)
            if (e.value is List)
              '${e.key}': [for (final c in e.value as List) '$c'.toLowerCase()],
      },
      carriers: [
        if (carriers is List)
          for (final fc in carriers)
            if (fc is Map)
              if (fc['displayName'] ?? fc['name'] case final String name
                  when name.isNotEmpty)
                name,
      ],
    );
  }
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
    {'systemAddress': system, 'marketId': depot.marketId},
  );
  return RavenProject.tryFromJson(answer);
}
