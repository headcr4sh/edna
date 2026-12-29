import 'package:edna/colonisation/colonisation_tracker.dart'
    show ConstructionDepot;
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_station.dart';

typedef EconomyTerm = ({String reason, double points, String? source});

typedef EconomyConnection = ({
  SystemStation source,
  SystemStation target,
  String economy,
  int tier,
});

extension ConnectionStrength on EconomyConnection {
  bool get strong => source.parentId == target.parentId;
}

typedef EconomyLink = ({
  SystemStation source,
  SystemStation target,
  String economy,
  bool strong,
  List<EconomyTerm> terms,
});

extension EconomyTerms on List<EconomyTerm> {
  double get total => fold<double>(0, (sum, term) => sum + term.points);
}

/// Estimated percentage points, never a replacement for StationEconomies.
/// Community measurements and facility influences:
/// https://wiki.herzbube.ch/wiki/EDColonisation#Strong_and_weak_links
/// https://github.com/njthomson/RavenColonialWeb/blob/main/src/economy-model2.ts
class EconomyWeights {
  EconomyWeights._network(
    this.map,
    Iterable<SurveyBody> survey, {
    this.planned,
  }) {
    for (final body in survey) {
      if (body.bio > 0) _bio.add(body.id);
      if (body.hasGeology) _geo.add(body.id);
    }
  }

  /// Map and station details share receiver selection and economy rules.
  static List<EconomyConnection> connections(
    SystemMap map,
    Iterable<SurveyBody> survey,
  ) => EconomyWeights._network(map, survey)._connections().toList();

  factory EconomyWeights(
    SystemMap map,
    SystemStation station, [
    Iterable<SurveyBody> survey = const [],
  ]) => EconomyWeights._network(map, survey).._calculate(station);

  static SystemStation projectSite(ConstructionDepot site) =>
      SystemStation.fromJson({
        'market_id': site.marketId,
        'name': site.siteName ?? site.siteType,
        'planned_type': site.plan.type,
        'subtype': site.plan.subtype,
        'layout': site.plan.layout,
        'parent_body_id': site.parentId,
        'primary_port': site.primaryPort ? 1 : 0,
        'surface': site.surface ? 1 : 0,
      }, projected: true);

  /// Preview one completed site without changing the map or its live links.
  factory EconomyWeights.forSite(
    SystemMap map,
    ConstructionDepot site, [
    Iterable<SurveyBody> survey = const [],
  ]) => EconomyWeights.forPlan(map, projectSite(site), survey);

  factory EconomyWeights.forPlan(
    SystemMap map,
    SystemStation planned,
    Iterable<SurveyBody> survey,
  ) {
    return EconomyWeights._network(map, survey, planned: planned)
      .._calculate(planned);
  }

  final SystemStation? planned;
  bool get simulating => map.stations.any((s) => s.projected);

  void _calculate(SystemStation station) {
    final id = station.parentId;
    final bases = _bases(station);
    for (final base in bases.entries) {
      final terms = _terms[base.key] = <EconomyTerm>[
        (reason: base.value.$1, points: base.value.$2.toDouble(), source: null),
      ];
      _effects(
        terms,
        base.key,
        id,
        settlement: station.resolvedType == 'OnFootSettlement',
      );
    }
    if (id != null) {
      _links(station);
    }
    // Rank the model before breakdown adds the journal correction.
    final totals = _terms.entries.map(
      (entry) => (entry.key, entry.value.total),
    );
    // Links alone cannot identify the economy of an unclassified port.
    if (simulating && bases.isNotEmpty) {
      primaryEconomy = station.leadingEconomy(totals);
      secondaryEconomy = primaryEconomy == null
          ? null
          : station.leadingEconomy(totals, excluding: primaryEconomy);
    } else {
      primaryEconomy =
          station.economy ??
          (bases.isEmpty ? null : station.leadingEconomy(totals));
      secondaryEconomy = station.secondaryEconomyFrom(
        totals,
        estimatedPrimary: primaryEconomy,
      );
    }
  }

  Iterable<MapEntry<String, List<EconomyTerm>>> get estimates => _terms.entries;
  late final String? primaryEconomy;
  late final String? secondaryEconomy;
  final SystemMap map;
  final _bio = <int>{}, _geo = <int>{};
  late final _bodies = {
    for (final b in map.bodies)
      if (b.id != null) b.id!: b,
  };
  final _terms = <String, List<EconomyTerm>>{};

  final incoming = <EconomyLink>[];
  final outgoing = <EconomyLink>[];

  List<EconomyTerm> breakdown(String journalKey, num share) {
    final terms = _terms[economyKey(journalKey)];
    if (terms == null) return const [];
    final difference = share * 100.0 - terms.total;
    return [
      ...terms,
      if (difference.abs() >= .00005)
        (reason: 'Unknown factors', points: difference, source: null),
    ];
  }

  Iterable<EconomyConnection> _connections([SystemStation? selected]) sync* {
    final preview = planned;
    final stations =
        preview == null ||
            map.stations.any((s) => s.marketId == preview.marketId)
        ? map.stations
        : [...map.stations, preview];
    // On equal tiers the first completed port precedes construction sites
    // and plans. Among future ports the projection supplies the build order.
    final contenders = stations
        .where((s) => !s.projected || s.primaryPort)
        .toList();
    // A null receiver means a tie with no known construction order. Do not
    // fall back to the opposite layer when there is an unresolved tie.
    final ports = <(int, bool), SystemStation?>{};
    for (final s in stations) {
      final tier = portTier(s.resolvedType);
      if (s.parentId == null || tier == null) continue;
      final key = (s.parentId!, isSurfaceFacility(s.resolvedType));
      if (tier > (portTier(ports[key]?.resolvedType) ?? 0)) ports[key] = s;
    }
    for (final key in ports.keys.toList()) {
      final tie = ports[key]!.linkTie(contenders, key.$1);
      if (tie != null) ports[key] = tie.receiver;
    }
    // The info panel only needs links touching the selected facility.
    for (final target in ports.values.whereType<SystemStation>()) {
      final sources = selected == null || target.marketId == selected.marketId
          ? stations
          : [selected];
      final id = target.parentId!;
      final surface = isSurfaceFacility(target.resolvedType);
      for (final s in sources) {
        final parent = s.parentId;
        if (parent == null || s.marketId == target.marketId) continue;
        final layer = isSurfaceFacility(s.resolvedType);
        final local = (parent, layer);
        final tier = portTier(s.resolvedType);
        final receiver = ports[local];
        if (ports.containsKey(local) &&
            receiver == null &&
            (tier != null || parent == id)) {
          continue;
        }
        // A local surface port forwards its own and its supporting economies
        // to the orbital receiver. Other winning ports are not emitters.
        if (receiver?.marketId == s.marketId &&
            !(parent == id && layer && !surface)) {
          continue;
        }
        if (parent == id && surface && !layer && receiver != null) continue;
        final level = tier ?? facilityTier(s.resolvedType, s.subtype);
        if (level == null) continue;
        final keys = tier != null ? _bases(s).keys : [?_support(s)];
        for (final key in keys) {
          yield (source: s, target: target, economy: key, tier: level);
        }
      }
    }
  }

  void _links(SystemStation selected) {
    for (final link in _connections(selected)) {
      final id = link.target.parentId!;
      final strong = link.strong;
      final terms = <EconomyTerm>[
        (
          reason: strong ? 'Strong link' : 'Weak link',
          points: strong ? 40.0 * link.tier : 5.0,
          source: link.source.name,
        ),
      ];
      if (strong) _effects(terms, link.economy, id);
      final weighted = (
        source: link.source,
        target: link.target,
        economy: link.economy,
        strong: strong,
        terms: terms,
      );
      if (link.target.marketId == selected.marketId) {
        incoming.add(weighted);
        (_terms[link.economy] ??= []).add((
          reason: terms.first.reason,
          points: terms.total,
          source: link.source.name,
        ));
      } else {
        outgoing.add(weighted);
      }
    }
    int compare(EconomyLink a, EconomyLink b) {
      if (a.strong != b.strong) return a.strong ? -1 : 1;
      final economy = a.economy.compareTo(b.economy);
      if (economy != 0) return economy;
      final target = a.target.name.compareTo(b.target.name);
      return target != 0 ? target : a.source.name.compareTo(b.source.name);
    }

    incoming.sort(compare);
    outgoing.sort(compare);
  }

  static String? _support(SystemStation station) {
    final sub = station.subtype;
    if (sub == null) return null;
    return switch (station.resolvedType) {
      'Installation' => switch (sub) {
        'Space Farm' => 'agriculture',
        'Pirate Base' => 'service',
        'Mining/Industrial' => 'extraction',
        'Relay' => 'hightech',
        'Military' || 'Security' => 'military',
        'Medical' || 'Research' => 'hightech',
        'Tourist' || 'Space Bar' => 'tourism',
        _ => null,
      },
      'Hub' => switch (sub) {
        'Extraction' ||
        'Industrial' ||
        'Military' ||
        'Refinery' => sub.toLowerCase(),
        'Scientific' || 'High Tech' => 'hightech',
        'Exploration' => 'tourism',
        _ => null,
      },
      'OnFootSettlement' => switch (sub.split(' • ').first) {
        'Bio' => 'hightech',
        'Tourist' => 'tourism',
        'Mining' => 'extraction',
        final name => name.toLowerCase(),
      },
      _ => null,
    };
  }

  static const _remnants = ['Black hole', 'Neutron star', 'White dwarf'];
  bool _compact(String world) =>
      _remnants.any((r) => world.contains(r.toLowerCase()));

  Map<String, (String, int)> _bases(SystemStation s) {
    final type = s.resolvedType;
    if (type == 'OnFootSettlement') {
      return {?_support(s): ('Base weight', s.layout == 'Annona' ? 60 : 100)};
    }
    if (portTier(type) == null) return {};
    if (type == 'AsteroidBase') return {'extraction': ('Base weight', 100)};
    if (type == 'Outpost' || type == 'CraterOutpost') {
      final fixed = switch (s.subtype) {
        'Industrial' => 'industrial',
        'Scientific' => 'hightech',
        'Military' => 'military',
        'Pirate' => 'service',
        _ => null,
      };
      if (fixed != null) {
        return {fixed: ('Base weight', type == 'CraterOutpost' ? 50 : 100)};
      }
      if (s.subtype != 'Commercial' && s.subtype != 'Civilian') return {};
    }
    final b = _bodies[s.parentId];
    final world = b?.subType?.toLowerCase() ?? '';
    final keys = <String>{
      if (b?.kind == BodyKind.star)
        ...(_compact(world) ? ['hightech', 'tourism'] : ['military'])
      else if (world.contains('earth')) ...[
        'agriculture',
        'hightech',
        'military',
        'tourism',
      ] else if (world == 'water world') ...[
        'agriculture',
        'tourism',
      ] else if (world == 'ammonia world') ...[
        'hightech',
        'tourism',
      ] else if (world.contains('giant')) ...[
        'hightech',
        'industrial',
      ] else if (world.contains('metal'))
        'extraction'
      else if (world.startsWith('rocky ice')) ...[
        'industrial',
        'refinery',
      ] else if (world.startsWith('rocky'))
        'refinery'
      else if (world.startsWith('icy'))
        'industrial',
    };
    final bases = {for (final key in keys) key: (b!.subType ?? 'Star', 100)};
    if (b?.rings.isNotEmpty ?? false) bases['extraction'] ??= ('Rings', 100);
    if (_geo.contains(s.parentId)) {
      bases['extraction'] ??= ('Geological signals', 100);
      bases['industrial'] ??= ('Geological signals', 100);
    }
    if (_bio.contains(s.parentId)) {
      bases['agriculture'] ??= ('Biological signals', 100);
      bases['terraforming'] = ('Biological signals', 100);
    }
    return bases;
  }

  bool _lockedToStar(SystemBody? body) {
    final seen = <int?>{};
    while (body?.tidallyLocked == true && seen.add(body?.id)) {
      final parent = body!.parents.firstOrNull;
      if (parent?.kind == BodyKind.star) return true;
      if (parent?.kind != BodyKind.planet) break;
      body = _bodies[parent!.id];
    }
    return false;
  }

  void _effects(
    List<EconomyTerm> terms,
    String key,
    int? id, {
    bool settlement = false,
  }) {
    final b = _bodies[id];
    final world = b?.subType?.toLowerCase() ?? '';
    final earth = world.contains('earth');
    final water = world == 'water world';
    final bio = _bio.contains(id);
    final geo = _geo.contains(id);
    final source = terms.first.source;
    var total = terms.first.points;
    void effect(String reason, [int points = 40]) {
      total += points;
      // Show a body's inherited weight and its own bonus as one amount.
      // Keep modifiers on individual links with the emitting facility.
      if (source == null && terms.first.reason == reason) {
        terms.first = (
          reason: reason,
          points: terms.first.points + points,
          source: null,
        );
      } else {
        terms.add((reason: reason, points: points.toDouble(), source: source));
      }
    }

    if (const {'extraction', 'industrial', 'refinery'}.contains(key)) {
      final level = map.reserveLevel;
      if (level == 'Pristine' || level == 'Major') effect('Resource reserves');
      if (!settlement && (level == 'Low' || level == 'Depleted')) {
        effect('Resource reserves', -40);
      }
      if (key == 'extraction' &&
          !const {
            '',
            'none',
            'no volcanism',
          }.contains(b?.volcanism?.toLowerCase() ?? '')) {
        effect('Volcanism');
      }
    }
    if (key == 'agriculture') {
      // Settlements have a fixed layout weight instead.
      if (!settlement && (earth || water)) {
        effect(b!.subType!, earth ? 80 : 40);
      }
      if (bio) effect('Biological signals');
      if (b?.isTerraformable == true) effect('Terraformable');
      if (!settlement || bio || b?.isTerraformable == true) {
        if (world == 'icy body') {
          effect('Icy body', -40);
        } else if (_lockedToStar(b)) {
          effect('Tidally locked to star', -40);
        }
      }
    }
    if (key == 'hightech' || key == 'tourism') {
      final stack = source != null || (settlement && key == 'hightech');
      if (bio) effect('Biological signals');
      if (geo && (!bio || stack)) effect('Geological signals');
      if ((stack || (!bio && !geo)) &&
          (earth || world == 'ammonia world' || (water && key == 'tourism'))) {
        effect(b!.subType!);
      }
      if (key == 'tourism') {
        for (final kind in _remnants) {
          if (map.bodies.any(
            (star) =>
                star.kind == BodyKind.star &&
                (star.subType ?? '').toLowerCase().contains(kind.toLowerCase()),
          )) {
            effect(kind);
          }
        }
      }
    }
    if (total <= 0) effect('Minimum weight', 10 - total.toInt());
  }
}
