import 'package:edna/exploration/exploration_tracker.dart'
    show ExplorationState;
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/telemetry_widgets.dart';
import 'package:edna/system_map/body_value.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_orbits.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:material_ui/material_ui.dart';

/// The current system and the known orbits of its bodies.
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
            survey: session.survey,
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
    this.survey = const SystemSurvey(),
  });

  /// Unsold data and organic samples, shown in the header.
  final ExplorationState exploration;

  /// Local journal observations for the body details.
  final SystemSurvey survey;

  /// The selected destination of the game, shown above the bodies.
  final String? destination;

  final SystemMap map;

  @override
  Widget build(final BuildContext context) {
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
        if (!map.bodies.any((final body) => body.countsForDiscovery))
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              tr(
                'No body of this system is known yet. Use the discovery '
                'scanner, or wait for EDSM.',
              ),
            ),
          )
        else
          EdnaPanel(
            title: tr('Bodies'),
            children: [
              SystemOrbits(
                key: ValueKey(map.address ?? map.name),
                system: map.name,
                bodies: map.bodies,
                bodyCount: map.bodyCount,
                surveyBodies: survey.matchesMap(map) ? survey.bodies : const [],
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

  static String? _edsmNote(final EdsmStatus status) => switch (status) {
    EdsmStatus.unknown => tr('Asking EDSM…'),
    EdsmStatus.ok => null,
    EdsmStatus.stale => tr(
      'EDSM could not be reached, showing what it said before.',
    ),
    EdsmStatus.notKnown => tr('This system is not listed in EDSM.'),
    EdsmStatus.unavailable => tr(
      'EDSM could not be reached, showing only what you scanned.',
    ),
  };
}
