import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/exploration/survey_value.dart';
import 'package:edna/system_map/system_body.dart';

/// The target summary relayed during a jump. Full body and commander records
/// stay on the server until the player actually arrives.
final class JumpExploration {
  const JumpExploration({
    this.catalogueDistanceLy,
    this.edsm = EdsmStatus.unknown,
    this.listed = 0,
    this.known = 0,
    this.total,
    this.value,
    this.historyAvailable,
    this.lastVisit,
    this.frontierVisit = false,
    this.scanned = 0,
    this.fssDone = false,
    this.mappingLeft,
    this.bioLeft,
  });

  final EdsmStatus edsm;
  final double? catalogueDistanceLy;
  final int listed;
  final int known;

  /// Only a discovery scan in the commander's journal confirms the total.
  final int? total;
  final int? value;

  /// Null while loading. An unavailable history is distinct from no visit.
  final bool? historyAvailable;
  final DateTime? lastVisit;

  /// Whether Frontier includes the system in the commander's visited list.
  final bool frontierVisit;

  final int scanned;
  final bool fssDone;
  final int? mappingLeft;
  final int? bioLeft;

  /// Only the EDSM bodies enter the cartographic estimate. The commander's
  /// journal determines completion and which known targets are still open.
  factory JumpExploration.summarize(
    SystemMap catalogue, {
    double? catalogueDistanceLy,
    SystemSurvey? local,
    DateTime? lastVisit,
    bool frontierVisit = false,
    bool historyUnavailable = false,
  }) {
    final listed = catalogue.knownBodies;
    final value = SurveyPayout.estimate(
      const SystemSurvey(),
      catalogue,
    ).potential.high;
    final progress = local?.withMapTargets(catalogue);
    final bodies = local?.bodies ?? const <SurveyBody>[];
    final ids = {for (final body in bodies) body.id};
    final names = {for (final body in bodies) body.name.toLowerCase()};
    // Equal list lengths need not mean that both sources saw the same bodies.
    var known = bodies.length;
    for (final body in catalogue.bodies) {
      if (!body.countsForDiscovery) continue;
      final seen = body.id == null
          ? names.contains(body.name.toLowerCase())
          : ids.contains(body.id);
      if (!seen) known++;
    }
    final scanned = bodies.where((b) => b.scanned || b.mapped).length;
    final count = local?.bodyCount;
    final total = count != null && count > 0 ? count : null;
    final complete =
        local?.allFound == true || (total != null && scanned >= total);
    final mapping = progress?.mapTargets.where((body) => !body.mapped).length;
    final bio = progress?.bioTargets.fold<int>(
      0,
      (count, body) => count + body.bioRemaining,
    );
    // FSSAllBodiesFound can be recorded without the individual scans.
    // Avoid claiming that nothing remains when observations are missing.
    final covered = total != null && scanned >= total && scanned >= known;
    return JumpExploration(
      catalogueDistanceLy: catalogueDistanceLy,
      edsm: catalogue.edsm,
      listed: listed,
      known: known,
      total: total,
      value: value > 0 ? value : null,
      historyAvailable: local != null
          ? true
          : historyUnavailable
          ? false
          : null,
      lastVisit: lastVisit,
      frontierVisit: frontierVisit,
      scanned: scanned,
      fssDone: complete,
      mappingLeft: mapping == 0 && !covered ? null : mapping,
      bioLeft: bio == 0 && !covered ? null : bio,
    );
  }

  Map<String, Object?> toJson() => {
    'catalogueDistanceLy': ?catalogueDistanceLy,
    'edsm': edsm.name,
    'listed': listed,
    'known': known,
    'total': ?total,
    'value': ?value,
    'historyAvailable': ?historyAvailable,
    'lastVisit': ?lastVisit?.toUtc().toIso8601String(),
    if (frontierVisit) 'frontierVisit': true,
    'scanned': scanned,
    'fssDone': fssDone,
    'mappingLeft': ?mappingLeft,
    'bioLeft': ?bioLeft,
  };

  static JumpExploration? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final time = json['lastVisit'];
    return JumpExploration(
      catalogueDistanceLy: (json['catalogueDistanceLy'] as num?)?.toDouble(),
      edsm: EdsmStatus.values.asNameMap()[json['edsm']] ?? EdsmStatus.unknown,
      listed: json['listed'] as int? ?? 0,
      known: json['known'] as int? ?? 0,
      total: json['total'] as int?,
      value: json['value'] as int?,
      historyAvailable: json['historyAvailable'] as bool?,
      lastVisit: time is String ? DateTime.tryParse(time) : null,
      frontierVisit: json['frontierVisit'] == true,
      scanned: json['scanned'] as int? ?? 0,
      fssDone: json['fssDone'] == true,
      mappingLeft: json['mappingLeft'] as int?,
      bioLeft: json['bioLeft'] as int?,
    );
  }
}
