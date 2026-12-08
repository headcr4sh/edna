import 'package:edna/l10n/tr.dart';
import 'package:edna/data/direct_fetchers.dart' show DirectFetchers;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

/// What EDSM knows about a system besides where it is.
final class SystemDetails {
  const SystemDetails({
    this.allegiance,
    this.government,
    this.faction,
    this.factionState,
    this.population,
    this.security,
    this.economy,
    this.secondEconomy,
    this.primaryStarType,
    this.primaryStarScoopable,
    this.permit,
  });

  final String? allegiance;
  final String? government;
  final String? faction;
  final String? factionState;
  final int? population;
  final String? security;
  final String? economy;
  final String? secondEconomy;

  /// The class of the main star, e.g. `K (Yellow-Orange) Star`.
  final String? primaryStarType;
  final bool? primaryStarScoopable;

  /// The name of the permit needed to enter, `null` if none.
  final String? permit;

  /// Whether EDSM knows anything about the system.
  bool get isEmpty =>
      allegiance == null &&
      government == null &&
      faction == null &&
      population == null &&
      security == null &&
      economy == null &&
      primaryStarType == null &&
      permit == null;

  /// From the answer of `api-v1/system` with `showInformation`,
  /// `showPrimaryStar` and `showPermit`; empty if EDSM knows nothing.
  static SystemDetails fromEdsm(final Object? json) {
    if (json is! Map) return const SystemDetails();
    final info = json['information'];
    final star = json['primaryStar'];
    String? text(final Object? v) => v is String && v.isNotEmpty ? v : null;
    final i = info is Map ? info : const {};
    final s = star is Map ? star : const {};
    return SystemDetails(
      allegiance: text(i['allegiance']),
      government: text(i['government']),
      faction: text(i['faction']),
      factionState: text(i['factionState']),
      population: i['population'] is num
          ? (i['population'] as num).toInt()
          : null,
      security: text(i['security']),
      economy: text(i['economy']),
      secondEconomy: text(i['secondEconomy']),
      primaryStarType: text(s['type']),
      primaryStarScoopable: s['isScoopable'] is bool
          ? s['isScoopable'] as bool
          : null,
      permit: json['requirePermit'] == true
          ? (text(json['permitName']) ?? tr('Permit required'))
          : null,
    );
  }
}

/// Looks systems up at EDSM: by (the beginning of) a name, and the details of
/// one system. Servers ask EDSM, clients their server; both cache the answers,
/// see `RemoteData`.
class SystemLookup {
  SystemLookup({final http.Client? client, final String host = 'www.edsm.net'})
    : _data = client == null
          ? RemoteData.instance
          : RemoteData(
              direct: DirectFetchers(client: client, edsmHost: host).fetch,
              persist: false,
            );

  final RemoteData _data;

  /// Systems whose name starts with [prefix], at most [limit]; empty if there
  /// are none, `null` if EDSM cannot be reached.
  Future<List<GalaxySystem>?> search(
    final String prefix, {
    final int limit = 8,
  }) async {
    final name = prefix.trim();
    if (name.length < 3) return const [];
    try {
      final decoded = await _data.get(DataKind.edsmSearch, {
        'prefix': name.toLowerCase(),
      });
      if (decoded is! List) return const [];
      return [
        for (final s in decoded)
          if (s is Map<String, dynamic>)
            if (GalaxySystem.fromEdsm(s) case final system?) system,
      ].take(limit).toList();
    } on Object catch (error) {
      debugPrint('E.D.N.A. EDSM: search for $name: $error');
      return null;
    }
  }

  /// What EDSM knows about [systemName], `null` if it cannot be reached.
  Future<SystemDetails?> details(final String systemName) async {
    try {
      return SystemDetails.fromEdsm(
        await _data.get(DataKind.edsmSystem, {'name': systemName}),
      );
    } on Object catch (error) {
      debugPrint('E.D.N.A. EDSM: details of $systemName: $error');
      return null;
    }
  }
}
