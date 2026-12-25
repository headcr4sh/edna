import 'dart:async';

import 'package:async/async.dart' show StreamGroup;
import 'package:edna/app_settings.dart';
import 'package:edna/exploration/honk_model.dart' show HonkPrediction;
import 'package:edna/pilot_activity.dart';
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/galaxy_map/galaxy_cell_changes.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:edna/galaxy_map/system_lookup.dart';
import 'package:edna/galaxy_map/view/saved_view.dart';
import 'package:edna/galaxy_map/view/search.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show systemMapFocus;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/local_news_page.dart' show showLocalNews;
import 'package:edna/status/session_storage.dart';
import 'package:edna/system_map/body_details.dart' show BodyRequest;
import 'package:edna/status/survey_page.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:material_ui/material_ui.dart';

/// The Galaxy Map selection, or the commander's live system by default.
class SystemMapPage extends StatefulWidget {
  const SystemMapPage({super.key});

  @override
  State<SystemMapPage> createState() => _SystemMapPageState();
}

class _SystemMapPageState extends State<SystemMapPage> {
  final _catalogue = GalaxyStars();
  final _searchKey = GlobalKey();
  int _selectionRequest = 0;

  void _select(GalaxySystem? star) {
    _selectionRequest++;
    selectOnGalaxyMap(context, star);
    setState(() => _request = null);
  }

  /// The body or facility to open, and the map it belongs to.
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
    final request = ++_selectionRequest;
    systemMapFocus.value = null;
    final (:name, :address, :body, :bodyId, :marketId) = target;
    final live = SessionStorage().systemMap;
    GalaxySystem? star;
    if (live == null || !_same(name, address, live.name, live.addressKey)) {
      try {
        star = address == null
            ? await _catalogue.byName(name, unique: true)
            : await _catalogue.byAddress(address);
      } on Object catch (error, stack) {
        app.log('System unavailable', error: error, stackTrace: stack);
      }
      // A later request, or the player went elsewhere.
      if (!mounted || request != _selectionRequest) return;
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
      _request = body == null && bodyId == null && marketId == null
          ? null
          : (
              name: name,
              address: address,
              body: BodyRequest(body, bodyId: bodyId, marketId: marketId),
            );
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
          final map =
              session.systemMap ??
              switch (session.survey.system) {
                final name? => SystemMap(
                  name: name,
                  address: session.survey.address,
                ),
                null => null,
              };
          final selected = selectedOtherSystem(context, map);
          final search = SystemSearchBar(
            key: _searchKey,
            catalogue: _catalogue,
            bookmarks: session.bookmarks,
            onSelected: _select,
            onCurrent: map == null || selected == null
                ? null
                : () => _select(null),
          );
          if (selected != null) {
            return _SelectedSystem(
              key: ValueKey((
                selected.addressKey,
                selected.name,
                session.cmdr?.fid,
              )),
              system: selected,
              search: search,
              bodyRequest: _bodyIn(selected.name, selected.addressKey),
            );
          }
          if (map == null) {
            return _waiting(
              search,
              Text(
                tr(
                  'The system is not known yet.\nJump or log in to see it here.',
                ),
                textAlign: TextAlign.center,
              ),
            );
          }
          return SystemMapView(
            map: map,
            search: search,
            bodyRequest: _bodyIn(map.name, map.addressKey),
            survey: session.survey,
            prediction: session.bodyPrediction,
            catalogueOnly:
                !session.hasActiveCommander || session.musicTrack == 'MainMenu',
            status: PlayerJournal().status,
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

Widget _waiting(Widget search, Widget content) => Stack(
  children: [
    Center(child: content),
    Positioned(top: 12, left: 12, right: 12, child: Center(child: search)),
  ],
);

/// Keep one lookup across telemetry updates. Changing the selection or
/// arriving at this system disposes the pending view and its result.
class _SelectedSystem extends StatefulWidget {
  const _SelectedSystem({
    required super.key,
    required this.system,
    required this.search,
    this.bodyRequest,
  });
  final GalaxySystem system;
  final Widget search;
  final BodyRequest? bodyRequest;

  @override
  State<_SelectedSystem> createState() => _SelectedSystemState();
}

class _SelectedSystemState extends State<_SelectedSystem> {
  final _lookup = SystemLookup();
  StreamSubscription<Set<int>>? _changes;
  StreamSubscription<String>? _edsmChanges;
  int _previewRead = 0;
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
    _edsmChanges =
        StreamGroup.mergeBroadcast([
          GalaxyCellChanges.local.edsmChanges,
          GalaxyCellChanges.remote.edsmChanges,
        ]).listen((name) {
          if (name == system.name.toLowerCase()) {
            unawaited(_loadPreview(cacheOnly: true));
          }
        });
    unawaited(_loadPreview());
  }

  Future<void> _loadPreview({bool cacheOnly = false}) async {
    final request = ++_previewRead;
    final map = await _lookup.bodies(widget.system, cacheOnly: cacheOnly);
    if (!mounted || request != _previewRead) return;
    _preview = map;
    setState(_merge);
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
      if (mounted && _map == null) setState(_merge);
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
    unawaited(_edsmChanges?.cancel());
    super.dispose();
  }

  // Keep the map stable across unrelated telemetry rebuilds.
  void _merge() {
    final local =
        _stored ??
        SystemMap(
          name: widget.system.name,
          address: widget.system.address,
          addressKey: widget.system.addressKey,
        );
    final preview = _preview;
    _map = preview == null
        ? local
        : local.withEdsm(preview.bodies, preview.bodyCount, preview.edsm);
  }

  @override
  Widget build(BuildContext context) {
    final map = _map;
    if (map == null) {
      return _waiting(widget.search, const EliteSpinner(size: 80));
    }
    return SystemMapView(
      map: map,
      survey: _survey,
      catalogueOnly: true,
      search: widget.search,
      bodyRequest: widget.bodyRequest,
    );
  }
}

/// The selected system in schematic or Orrery mode.
class SystemMapView extends StatelessWidget {
  const SystemMapView({
    super.key,
    required this.map,
    this.catalogueOnly = false,
    this.prediction,
    this.search,
    this.status,
    this.survey = const SystemSurvey(),
    this.onNews,
    this.bodyRequest,
  });

  /// A body whose details should open.
  final BodyRequest? bodyRequest;

  /// Opens the local news of the system, `null` if there are none.
  final VoidCallback? onNews;

  /// Local journal observations for the body details.
  final SystemSurvey survey;

  /// Live navigation data is available only in the commander's system.
  final Status? status;

  final SystemMap map;
  final bool catalogueOnly;
  final HonkPrediction? prediction;
  final Widget? search;

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: EdnaAppSettings(),
    builder: (context, _) {
      final matches = survey.matchesMap(map);
      final exploration =
          EdnaAppSettings().pilotActivity == PilotActivity.exploration &&
          (matches || survey.isEmpty);
      final colonising =
          EdnaAppSettings().pilotActivity == PilotActivity.colonisation;
      final colonies = SessionStorage().colonisation;
      return SurveyView(
        colonising: colonising,
        colonyOwned: colonies.ownedSystems.contains(map.addressKey),
        sites: [
          if (colonising)
            for (final site in colonies.depots)
              if (!site.failed &&
                  (site.systemAddress != null && map.addressKey != null
                      ? site.systemAddress.toString() == map.addressKey
                      : site.system == map.name))
                site,
        ],
        exploration: exploration,
        survey: matches
            ? survey
            : SystemSurvey(system: map.name, address: map.address),
        systemMap: map,
        status: catalogueOnly ? null : status,
        bodyPrediction: matches && !catalogueOnly ? prediction : null,
        search: search,
        bodyRequest: bodyRequest,
        onNews: onNews,
        live: !catalogueOnly,
      );
    },
  );
}
