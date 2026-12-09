import 'dart:math' as math;

import 'package:edna/exploration/exploration_tracker.dart'
    show ExplorationState;
import 'package:edna/l10n/numbers.dart';
import 'package:edna/system_map/body_value.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/status/telemetry_widgets.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:material_ui/material_ui.dart';

/// The bodies of the system the player is in, laid out like the system map of
/// the game: the stars, and below each of them what orbits it - planets with
/// their moons - with the distance from the arrival star.
///
/// What is shown comes from the player journal and from EDSM, see
/// `SystemMapService`; bodies the player scanned are marked.
class SystemMapPage extends StatelessWidget {
  const SystemMapPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: Listenable.merge([session, PlayerJournal()]),
        builder: (final context, _) {
          if (session.isLoading) {
            return const EliteSpinner(size: 80);
          }
          final map = session.systemMap;
          if (map == null) {
            return Center(
              child: Text(
                tr(
                  'The system is not known yet.\nJump or log in to see it here.',
                ),
                textAlign: TextAlign.center,
              ),
            );
          }
          return SystemMapView(
            map: map,
            exploration: session.exploration,
            destination: destinationText(PlayerJournal().status),
          );
        },
      ),
    );
  }
}

/// A [SystemMap] as header and tree of bodies.
class SystemMapView extends StatelessWidget {
  const SystemMapView({
    super.key,
    required this.map,
    this.destination,
    this.exploration = const ExplorationState(),
  });

  /// Unsold data and organic samples, shown in the header.
  final ExplorationState exploration;

  /// The selected destination of the game, shown above the bodies.
  final String? destination;

  final SystemMap map;

  @override
  Widget build(final BuildContext context) {
    final bodies = map.bodies;
    final tree = BodyTree.of(bodies);
    final maxDistance = bodies
        .map((final b) => b.distanceLs ?? 0)
        .fold<double>(1, math.max);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        EdnaTheme.buildPanel(
          children: [
            EdnaTheme.buildHeader(map.name, Icons.public),
            if (destination != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  tr('Destination: {name}', {'name': destination!}),
                  key: const ValueKey('system-map-destination'),
                ),
              ),
            Text(_summary(map)),
            if (_worth(map) case final worth?)
              Text(
                tr('Worth about {credits} when scanned', {
                  'credits': formatCredits(worth),
                }),
                key: const ValueKey('system-worth'),
              ),
            if (exploration.unsoldBodies > 0 || exploration.unsoldOrganisms > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  [
                    if (exploration.unsoldBodies > 0)
                      tr('Unsold: {bodies} bodies, estimated {credits}', {
                        'bodies': exploration.unsoldBodies,
                        'credits': formatCredits(exploration.unsoldScans),
                      }),
                    if (exploration.unsoldOrganisms > 0)
                      tr('{count} organisms analysed', {
                        'count': exploration.unsoldOrganisms,
                      }),
                  ].join(' · '),
                  key: const ValueKey('exploration-unsold'),
                ),
              ),
            if (exploration.organic case final o?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  [
                    '${o.genus}${o.species == null ? '' : ' · ${o.species}'}',
                    tr('sample {n} of 3', {'n': o.samples}),
                    if (o.minDistance != null)
                      tr('{m} m between samples', {'m': o.minDistance}),
                  ].join(' · '),
                  key: const ValueKey('exploration-organic'),
                ),
              ),
            if (_edsmNote(map.edsm) case final note?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(note, style: Theme.of(context).textTheme.bodySmall),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (bodies.every((final b) => b.kind == BodyKind.barycentre))
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              tr(
                'No body of this system is known yet. Use the discovery '
                'scanner, or wait for EDSM.',
              ),
            ),
          ),
        for (final root in tree.roots)
          _BodyNode(node: root, depth: 0, maxDistance: maxDistance),
      ],
    );
  }

  /// What the scans of all known bodies are worth, `null` if nothing is.
  static int? _worth(final SystemMap map) {
    var sum = 0;
    for (final b in map.bodies) {
      sum += estimateScanValue(b) ?? 0;
    }
    return sum == 0 ? null : sum;
  }

  static String _summary(final SystemMap map) {
    final known = map.knownBodies;
    final total = map.bodyCount;
    final scanned = map.bodies.where((final b) => b.scannedByPlayer).length;
    return [
      total == null
          ? tr('{known} bodies known', {'known': known})
          : tr('{known} of {total} bodies known', {
              'known': known,
              'total': total,
            }),
      if (scanned > 0) tr('{count} scanned by you', {'count': scanned}),
      if (map.allBodiesFound) tr('all bodies found'),
    ].join(' · ');
  }

  static String? _edsmNote(final EdsmStatus status) => switch (status) {
    EdsmStatus.unknown => tr('Asking EDSM…'),
    EdsmStatus.ok => null,
    EdsmStatus.stale => tr(
      'EDSM could not be reached, showing what it said before.',
    ),
    EdsmStatus.notKnown => tr('EDSM does not know this system.'),
    EdsmStatus.unavailable => tr(
      'EDSM could not be reached, showing only what you scanned.',
    ),
  };
}

/// A body with what orbits it.
final class BodyNode {
  BodyNode(this.body);
  final SystemBody body;
  final List<BodyNode> children = [];
}

/// The bodies of a system as the tree of who orbits whom.
///
/// Barycentres are not shown as nodes: their children hang off the next body
/// above them, the way the in-game map lists the bodies of a binary pair.
final class BodyTree {
  BodyTree._(this.roots);

  final List<BodyNode> roots;

  factory BodyTree.of(final List<SystemBody> bodies) {
    final nodes = {
      for (final b in bodies)
        if (b.kind != BodyKind.barycentre && b.id != null) b.id!: BodyNode(b),
    };
    final roots = <BodyNode>[];
    for (final body in bodies) {
      if (body.kind == BodyKind.barycentre) continue;
      final node = body.id != null ? nodes[body.id!]! : BodyNode(body);
      final parentId = body.orbitedBody?.id;
      final parent = parentId == null ? null : nodes[parentId];
      if (parent != null && parent != node) {
        parent.children.add(node);
      } else {
        roots.add(node);
      }
    }
    return BodyTree._(roots);
  }
}

class _BodyNode extends StatelessWidget {
  const _BodyNode({
    required this.node,
    required this.depth,
    required this.maxDistance,
  });

  final BodyNode node;
  final int depth;
  final double maxDistance;

  @override
  Widget build(final BuildContext context) {
    final body = node.body;
    return Padding(
      padding: EdgeInsets.only(left: depth == 0 ? 0 : 20),
      child: DecoratedBox(
        decoration: depth == 0
            ? const BoxDecoration()
            : BoxDecoration(
                border: Border(left: BorderSide(color: EdnaTheme.panelBorder)),
              ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _BodyTile(body: body, maxDistance: maxDistance),
            for (final child in node.children)
              _BodyNode(
                node: child,
                depth: depth + 1,
                maxDistance: maxDistance,
              ),
          ],
        ),
      ),
    );
  }
}

class _BodyTile extends StatelessWidget {
  const _BodyTile({required this.body, required this.maxDistance});

  final SystemBody body;
  final double maxDistance;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context);
    final distance = body.distanceLs;
    return ExpansionTile(
      key: PageStorageKey('body-${body.id}-${body.name}'),
      tilePadding: const EdgeInsets.symmetric(horizontal: 8),
      shape: const Border(),
      collapsedShape: const Border(),
      leading: _Glyph(body: body),
      title: Row(
        children: [
          Flexible(
            child: Text(
              body.name,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: EdnaTheme.orange),
            ),
          ),
          if (body.scannedByPlayer)
            Padding(
              padding: EdgeInsets.only(left: 6),
              child: Icon(Icons.radar, size: 14, color: EdnaTheme.orange),
            ),
        ],
      ),
      subtitle: Text(
        [
          if (body.subType != null) body.subType!,
          if (estimateScanValue(body) case final v?) '≈ ${formatCredits(v)}',
          if (estimateMappingValue(body) case final v?)
            tr('mapped ≈ {credits}', {
              'credits': formatCredits(v + (estimateScanValue(body) ?? 0)),
            }),
          if (distance != null && body.kind == BodyKind.star ||
              distance != null && distance > 0)
            _ls(distance),
        ].join(' · '),
        style: theme.textTheme.bodySmall,
      ),
      trailing: Wrap(
        spacing: 4,
        children: [
          if (body.landable == true)
            Tooltip(
              message: tr('Landable'),
              child: Icon(Icons.flight_land, size: 16),
            ),
          if (body.isTerraformable)
            Tooltip(
              message: tr('Terraformable'),
              child: Icon(Icons.eco_outlined, size: 16),
            ),
          if (body.rings.isNotEmpty)
            Tooltip(
              message: tr('Rings'),
              child: Icon(Icons.trip_origin, size: 16),
            ),
          if (body.volcanism != null)
            Tooltip(
              message: tr('Volcanism'),
              child: Icon(Icons.local_fire_department_outlined, size: 16),
            ),
        ],
      ),
      childrenPadding: const EdgeInsets.fromLTRB(56, 0, 16, 12),
      expandedAlignment: Alignment.centerLeft,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (distance != null && maxDistance > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: LinearProgressIndicator(
              // Distances between bodies differ by orders of magnitude.
              value: math.log(1 + distance) / math.log(1 + maxDistance),
              minHeight: 3,
              color: EdnaTheme.orange,
              backgroundColor: EdnaTheme.panelBorder,
            ),
          ),
        for (final (label, value) in _facts(body))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 130,
                  child: Text(label, style: theme.textTheme.bodySmall),
                ),
                Expanded(child: Text(value)),
              ],
            ),
          ),
        if (body.materials.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(tr('Materials'), style: theme.textTheme.bodySmall),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final m
                  in (body.materials.entries.toList()
                    ..sort((final a, final b) => b.value.compareTo(a.value))))
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text('${_cap(m.key)} ${m.value.toStringAsFixed(1)}%'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// The facts of [body] a player cares about, as label and value.
List<(String, String)> _facts(final SystemBody b) => [
  if (b.spectralClass != null) (tr('Spectral class'), b.spectralClass!),
  if (b.luminosity != null) (tr('Luminosity'), b.luminosity!),
  if (b.isScoopable != null)
    (tr('Fuel scoop'), b.isScoopable! ? tr('Yes') : tr('No')),
  if (b.ageMillionYears != null)
    (
      tr('Age'),
      tr('{value} million years', {'value': _n(b.ageMillionYears!, 0)}),
    ),
  if (b.solarMasses != null)
    (tr('Mass'), tr('{value} solar masses', {'value': _n(b.solarMasses!, 3)})),
  if (b.earthMasses != null)
    (tr('Mass'), tr('{value} Earth masses', {'value': _n(b.earthMasses!, 4)})),
  if (b.solarRadii != null)
    (tr('Radius'), tr('{value} solar radii', {'value': _n(b.solarRadii!, 3)})),
  if (b.radiusKm != null) (tr('Radius'), '${_n(b.radiusKm!, 0)} km'),
  if (b.gravityG != null) (tr('Gravity'), '${_n(b.gravityG!, 2)} g'),
  if (b.temperatureK != null)
    (tr('Temperature'), '${_n(b.temperatureK!, 0)} K'),
  if (b.pressureAtm != null) (tr('Pressure'), '${_n(b.pressureAtm!, 3)} atm'),
  if (b.atmosphere != null) (tr('Atmosphere'), b.atmosphere!),
  if (b.volcanism != null) (tr('Volcanism'), b.volcanism!),
  if (b.terraformState != null) (tr('Terraforming'), b.terraformState!),
  if (b.landable != null) (tr('Landable'), b.landable! ? tr('Yes') : tr('No')),
  if (b.semiMajorAxisAu != null)
    (tr('Orbit'), '${_n(b.semiMajorAxisAu!, 3)} AU'),
  if (b.eccentricity != null) (tr('Eccentricity'), _n(b.eccentricity!, 3)),
  if (b.orbitalPeriodDays != null)
    (
      tr('Orbital period'),
      tr('{value} days', {'value': _n(b.orbitalPeriodDays!, 2)}),
    ),
  if (b.rotationPeriodDays != null)
    (
      tr('Rotation'),
      b.tidallyLocked == true
          ? tr('{value} days (tidally locked)', {
              'value': _n(b.rotationPeriodDays!, 2),
            })
          : tr('{value} days', {'value': _n(b.rotationPeriodDays!, 2)}),
    ),
  if (b.rings.isNotEmpty)
    (
      tr('Rings'),
      b.rings
          .map((r) => r.type == null ? r.name : '${r.name} (${r.type})')
          .join(', '),
    ),
  if (b.wasDiscovered == false)
    (tr('Discovery'), tr('First discovered by you')),
];

String _n(final double v, final int digits) => v.toStringAsFixed(digits);

String _ls(final double ls) => ls >= 100000
    ? '${(ls / 31557600).toStringAsFixed(2)} ly'
    : '${ls.toStringAsFixed(ls < 10 ? 2 : 0)} ls';

String _cap(final String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// The round symbol of a body, coloured by what it is.
class _Glyph extends StatelessWidget {
  const _Glyph({required this.body});

  final SystemBody body;

  @override
  Widget build(final BuildContext context) => Container(
    width: 28,
    height: 28,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: _colorOf(body),
      boxShadow: body.kind == BodyKind.star
          ? [
              BoxShadow(
                color: _colorOf(body).withValues(alpha: 0.6),
                blurRadius: 8,
              ),
            ]
          : null,
    ),
  );

  static Color _colorOf(final SystemBody b) {
    final type = (b.subType ?? '').toLowerCase();
    if (b.kind == BodyKind.star) {
      if (type.contains('black hole')) return const Color(0xFF202020);
      if (type.contains('neutron')) return const Color(0xFFB0D8FF);
      if (type.contains('white dwarf')) return const Color(0xFFEFF4FF);
      return switch ((b.spectralClass ?? '').isEmpty
          ? ' '
          : b.spectralClass![0]) {
        'O' || 'B' => const Color(0xFF9DB4FF),
        'A' => const Color(0xFFCAD7FF),
        'F' => const Color(0xFFF8F7FF),
        'G' => const Color(0xFFFFF4D6),
        'K' => const Color(0xFFFFD2A1),
        'M' || 'L' || 'T' || 'Y' => const Color(0xFFFF8A5B),
        _ => const Color(0xFFFFF4D6),
      };
    }
    if (type.contains('gas giant')) return const Color(0xFFD9A066);
    if (type.contains('earth-like')) return const Color(0xFF4CAF50);
    if (type.contains('water world')) return const Color(0xFF2E7DD1);
    if (type.contains('ammonia')) return const Color(0xFFB59B3A);
    if (type.contains('icy')) return const Color(0xFFBFE3F0);
    if (type.contains('metal')) return const Color(0xFF9C7B66);
    return const Color(0xFF8A8F98);
  }
}
