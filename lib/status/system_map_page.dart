import 'dart:async';

import 'package:async/async.dart' show StreamGroup;
import 'package:edna/exploration/exploration_tracker.dart'
    show ExplorationState;
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/galaxy_map/galaxy_cell_changes.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/system_lookup.dart';
import 'package:edna/galaxy_map/view/saved_view.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/telemetry_widgets.dart';
import 'package:edna/system_map/body_value.dart';
import 'package:edna/system_map/orrery_view.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_orbits.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:material_ui/material_ui.dart';

/// The Galaxy Map selection, or the commander's live system by default.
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
          final selected = selectedOtherSystem(context, map);
          if (selected != null) {
            return _SelectedSystem(
              key: ValueKey((
                selected.addressKey,
                selected.name,
                session.cmdr?.fid,
              )),
              system: selected,
            );
          }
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
            survey: session.survey,
            destination: destinationText(PlayerJournal().status),
          );
        },
      ),
    );
  }
}

/// Keep one lookup across telemetry updates. Changing the selection or
/// arriving at this system disposes the pending view and its result.
class _SelectedSystem extends StatefulWidget {
  const _SelectedSystem({required super.key, required this.system});
  final GalaxySystem system;

  @override
  State<_SelectedSystem> createState() => _SelectedSystemState();
}

class _SelectedSystemState extends State<_SelectedSystem> {
  final _lookup = SystemLookup();
  StreamSubscription<Set<int>>? _changes;
  SystemMap? _preview;
  SystemMap? _stored;
  SystemMap? _map;
  SystemSurvey _survey = const SystemSurvey();
  bool _reading = false;
  bool _pending = false;

  @override
  void initState() {
    super.initState();
    final system = widget.system;
    if (system.addressKey != null) {
      _changes =
          StreamGroup.mergeBroadcast([
            GalaxyCellChanges.local.scans,
            GalaxyCellChanges.remote.scans,
          ]).listen((addresses) {
            if (addresses.contains(system.address)) unawaited(_refresh());
          });
      unawaited(_refresh());
    }
    unawaited(
      _lookup.bodies(system).then((map) {
        if (!mounted) return;
        _preview = map;
        setState(_merge);
      }),
    );
  }

  Future<void> _refresh() async {
    // A commit during a query needs a fresh read after the in-flight
    // request has finished. It never needs a second EDSM request.
    if (_reading) {
      _pending = true;
      return;
    }
    _reading = true;
    try {
      final stored = await _lookup.scans(widget.system);
      if (!mounted) return;
      setState(() {
        _stored = stored?.map;
        _survey = stored?.survey ?? const SystemSurvey();
        _merge();
      });
    } on Object {
      // Keep the last snapshot on a temporary connection failure.
    } finally {
      _reading = false;
      if (mounted && _pending) {
        _pending = false;
        unawaited(_refresh());
      }
    }
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    super.dispose();
  }

  // Keep the map stable across unrelated telemetry rebuilds.
  void _merge() {
    final local = _stored;
    final preview = _preview;
    _map = local == null
        ? preview
        : preview == null
        ? local
        : SystemMap(
            name: local.name,
            address: local.address,
            addressKey: local.addressKey,
            bodyCount: local.bodyCount ?? preview.bodyCount,
            allBodiesFound: local.allBodiesFound,
            bodies: SystemMap.mergeBodies(preview.bodies, local.bodies),
            edsm: preview.edsm,
          );
  }

  @override
  Widget build(BuildContext context) {
    final map = _map;
    if (map == null) return const EliteSpinner(size: 80);
    return SystemMapView(map: map, survey: _survey, catalogueOnly: true);
  }
}

/// A [SystemMap] as header and tree of bodies.
class SystemMapView extends StatefulWidget {
  const SystemMapView({
    super.key,
    required this.map,
    this.catalogueOnly = false,
    this.destination,
    this.exploration = const ExplorationState(),
    this.survey = const SystemSurvey(),
  });

  /// Unsold data and organic samples, shown in the header.
  final ExplorationState exploration;

  /// Local journal observations for the body details.
  final SystemSurvey survey;

  /// The selected destination of the game, shown above the bodies.
  final String? destination;

  final SystemMap map;
  final bool catalogueOnly;

  @override
  State<SystemMapView> createState() => _SystemMapViewState();
}

class _SystemMapViewState extends State<SystemMapView> {
  bool _orrery = false;

  @override
  Widget build(final BuildContext context) {
    final map = widget.map;
    final survey = widget.survey;
    final confirmed = <SurveyBody>[
      if (survey.matchesMap(map))
        for (final body in survey.bodies)
          body.predictedSpecies.isEmpty
              ? body
              : body.copyWith(predictedSpecies: const []),
    ];
    final destination = widget.destination;
    final exploration = widget.exploration;
    if (_orrery) {
      return OrreryView(
        key: ValueKey(map.addressKey ?? map.name),
        map: map,
        surveyBodies: confirmed,
        onBack: () => setState(() => _orrery = false),
      );
    }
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
                  tr('Destination: {name}', {'name': destination}),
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
            if (_edsmNote(map) case final note?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(note, style: Theme.of(context).textTheme.bodySmall),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (map.knownBodies == 0 && !widget.catalogueOnly)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              tr(
                'No body of this system is known yet. Use the discovery '
                'scanner, or wait for EDSM.',
              ),
            ),
          )
        else if (map.knownBodies > 0)
          EdnaPanel(
            title: tr('Bodies'),
            trailing: TextButton.icon(
              onPressed: () => setState(() => _orrery = true),
              icon: const Icon(Icons.blur_circular),
              label: Text(tr('Orrery')),
            ),
            children: [
              SystemOrbits(
                key: ValueKey(map.addressKey ?? map.name),
                system: map.name,
                bodies: map.bodies,
                bodyCount: map.bodyCount,
                surveyBodies: confirmed,
              ),
            ],
          ),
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
    final scanned = map.bodies
        .where((final b) => b.countsForDiscovery && b.scannedByPlayer)
        .length;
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

  String? _edsmNote(final SystemMap map) => switch (map.edsm) {
    EdsmStatus.unknown => tr('Asking EDSM…'),
    EdsmStatus.ok when widget.catalogueOnly =>
      map.edsmBodies == 0
          ? tr('EDSM has no body scans for this system yet.')
          : tr('EDSM bodies loaded: {count}', {'count': map.edsmBodies}),
    EdsmStatus.ok => null,
    EdsmStatus.stale => tr(
      'EDSM could not be reached, showing what it said before.',
    ),
    EdsmStatus.notKnown => tr('This system is not listed in EDSM.'),
    EdsmStatus.unavailable when widget.catalogueOnly => tr(
      'Could not check whether EDSM lists this system.',
    ),
    EdsmStatus.unavailable => tr(
      'EDSM could not be reached, showing only what you scanned.',
    ),
  };
}
