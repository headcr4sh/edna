import 'dart:async';

import 'package:async/async.dart' show StreamGroup;
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/exploration/exploration_tracker.dart'
    show ExplorationState;
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/galaxy_map/galaxy_cell_changes.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:edna/galaxy_map/system_lookup.dart';
import 'package:edna/galaxy_map/view/saved_view.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show systemMapFocus;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/local_news_page.dart' show showLocalNews;
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/telemetry_widgets.dart';
import 'package:edna/system_map/body_details.dart' show BodyRequest;
import 'package:edna/system_map/body_value.dart';
import 'package:edna/system_map/system_bodies_panel.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:material_ui/material_ui.dart';

/// The Galaxy Map selection, or the commander's live system by default.
class SystemMapPage extends StatefulWidget {
  const SystemMapPage({super.key});

  @override
  State<SystemMapPage> createState() => _SystemMapPageState();
}

class _SystemMapPageState extends State<SystemMapPage> {
  /// The body to open, and the map it belongs to.
  ({String name, String? address, BodyRequest body})? _request;

  @override
  void initState() {
    super.initState();
    systemMapFocus.addListener(_onFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onFocus());
  }

  @override
  void dispose() {
    systemMapFocus.removeListener(_onFocus);
    super.dispose();
  }

  static bool _same(
    final String name,
    final String? address,
    final String otherName,
    final String? otherAddress,
  ) => address != null && otherAddress != null
      ? address == otherAddress
      : name.toLowerCase() == otherName.toLowerCase();

  Future<void> _onFocus() async {
    final target = systemMapFocus.value;
    if (!mounted || target == null) return;
    systemMapFocus.value = null;
    final (:name, :address, :body) = target;
    final live = SessionStorage().systemMap;
    GalaxySystem? star;
    if (live == null || !_same(name, address, live.name, live.addressKey)) {
      final stars = GalaxyStars();
      try {
        star = address == null
            ? await stars.byName(name, unique: true)
            : await stars.byAddress(address);
      } on Object catch (error, stack) {
        app.log('System unavailable', error: error, stackTrace: stack);
      }
      // A later request, or the player went elsewhere.
      if (!mounted || systemMapFocus.value != null) return;
      if (star == null) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              tr('E.D.N.A. does not know where {system} is.', {'system': name}),
            ),
          ),
        );
        return;
      }
    }
    selectOnGalaxyMap(context, star);
    setState(() {
      _request = body == null
          ? null
          : (name: name, address: address, body: BodyRequest(body));
    });
  }

  BodyRequest? _bodyIn(final String name, final String? address) {
    final request = _request;
    return request != null &&
            _same(request.name, request.address, name, address)
        ? request.body
        : null;
  }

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
              bodyRequest: _bodyIn(selected.name, selected.addressKey),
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
            bodyRequest: _bodyIn(map.name, map.addressKey),
            exploration: session.exploration,
            survey: session.survey,
            // Live data is stale while the game is not running.
            status: session.isGameRunning ? PlayerJournal().status : null,
            // The local news is of the system the player is in.
            onNews: session.localNews.current?.system == map.name
                ? () => showLocalNews(context)
                : null,
          );
        },
      ),
    );
  }
}

/// Keep one lookup across telemetry updates. Changing the selection or
/// arriving at this system disposes the pending view and its result.
class _SelectedSystem extends StatefulWidget {
  const _SelectedSystem({
    required super.key,
    required this.system,
    this.bodyRequest,
  });
  final GalaxySystem system;
  final BodyRequest? bodyRequest;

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
            stations: local.stations,
            bodies: SystemMap.mergeBodies(preview.bodies, local.bodies),
            edsm: preview.edsm,
          );
  }

  @override
  Widget build(BuildContext context) {
    final map = _map;
    if (map == null) return const EliteSpinner(size: 80);
    return SystemMapView(
      map: map,
      survey: _survey,
      catalogueOnly: true,
      bodyRequest: widget.bodyRequest,
    );
  }
}

/// A [SystemMap] with a compact summary over the upper left of the map.
class SystemMapView extends StatelessWidget {
  const SystemMapView({
    super.key,
    required this.map,
    this.catalogueOnly = false,
    this.status,
    this.exploration = const ExplorationState(),
    this.survey = const SystemSurvey(),
    this.onNews,
    this.bodyRequest,
  });

  /// A body whose details should open.
  final BodyRequest? bodyRequest;

  /// Opens the local news of the system, `null` if there are none.
  final VoidCallback? onNews;

  /// Unsold data and organic samples, shown in the header.
  final ExplorationState exploration;

  /// Local journal observations for the body details.
  final SystemSurvey survey;

  /// Live navigation data is available only in the commander's system.
  final Status? status;

  final SystemMap map;
  final bool catalogueOnly;

  @override
  Widget build(final BuildContext context) {
    final live = catalogueOnly ? null : status;
    final destination = live == null ? null : destinationText(live);
    final confirmed = <SurveyBody>[
      if (survey.matchesMap(map))
        for (final body in survey.bodies)
          body.predictedSpecies.isEmpty
              ? body
              : body.copyWith(predictedSpecies: const []),
    ];
    return SystemBodiesPanel(
      map: map,
      status: live,
      surveyBodies: confirmed,
      bodyRequest: bodyRequest,
      topLeft: DefaultTextStyle.merge(
        style: const TextStyle(
          color: EdnaTheme.textHighEmphasis,
          fontSize: EdnaTheme.fontBody,
          height: 1.3,
          shadows: [Shadow(blurRadius: 4, color: Colors.black)],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 3,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: EdnaHeading(map.name, level: HeadingLevel.section),
                ),
                if (onNews case final open?)
                  IconButton(
                    key: const ValueKey('system-local-news'),
                    tooltip: tr('Local News'),
                    icon: const Icon(Icons.newspaper),
                    color: EdnaTheme.orange,
                    visualDensity: VisualDensity.compact,
                    onPressed: open,
                  ),
              ],
            ),
            if (destination case final target?)
              Text(
                tr('Destination: {name}', {'name': target}),
                key: const ValueKey('system-map-destination'),
              ),
            Wrap(
              spacing: 16,
              runSpacing: 3,
              children: [
                Text(_summary(map)),
                if (_worth(map) case final worth?)
                  Text(
                    tr('Worth about {credits} when scanned', {
                      'credits': formatCredits(worth),
                    }),
                    key: const ValueKey('system-worth'),
                    style: TextStyle(
                      color: Color.lerp(EdnaTheme.orange, Colors.white, .5),
                    ),
                  ),
              ],
            ),
            if (exploration.unsoldBodies > 0 || exploration.unsoldOrganisms > 0)
              Text(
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
            if (exploration.organic case final o?)
              Text(
                [
                  '${o.genus}${o.species == null ? '' : ' · ${o.species}'}',
                  tr('sample {n} of 3', {'n': o.samples}),
                  if (o.minDistance != null)
                    tr('{m} m between samples', {'m': o.minDistance}),
                ].join(' · '),
                key: const ValueKey('exploration-organic'),
              ),
            if (_edsmNote(map) case final note?)
              Text(
                note,
                style: const TextStyle(
                  color: EdnaTheme.textMediumEmphasis,
                  fontSize: EdnaTheme.fontSmall,
                ),
              ),
            if (map.knownBodies == 0 && !catalogueOnly)
              Text(
                tr(
                  'No body of this system is known yet. Use the discovery '
                  'scanner, or wait for EDSM.',
                ),
              ),
          ],
        ),
      ),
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
    EdsmStatus.ok when catalogueOnly =>
      map.edsmBodies == 0
          ? tr('EDSM has no body scans for this system yet.')
          : tr('EDSM bodies loaded: {count}', {'count': map.edsmBodies}),
    EdsmStatus.ok => null,
    EdsmStatus.stale => tr(
      'EDSM could not be reached, showing what it said before.',
    ),
    EdsmStatus.notKnown => tr('This system is not listed in EDSM.'),
    EdsmStatus.unavailable when catalogueOnly => tr(
      'Could not check whether EDSM lists this system.',
    ),
    EdsmStatus.unavailable => tr(
      'EDSM could not be reached, showing only what you scanned.',
    ),
  };
}
