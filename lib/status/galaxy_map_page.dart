import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:edna/widgets/session_builder.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/camera/gallery.dart' show GalleryEntry;
import 'package:edna/carrier/carrier_tracker.dart' show CarrierJumpPlan;
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/galaxy_map/bookmark_commands.dart';
import 'package:edna/galaxy_map/bookmarks.dart';
import 'package:edna/galaxy_map/fleet_locations.dart';
import 'package:edna/galaxy_map/flight_history.dart';
import 'package:edna/galaxy_map/galactic_centre.dart' show galacticCentre;
import 'package:edna/galaxy_map/galaxy_cells.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/galaxy_map/nav_route_service.dart';
import 'package:edna/galaxy_map/service_search_sheet.dart';
import 'package:edna/galaxy_map/star_buffer.dart';
import 'package:edna/galaxy_map/procedural_names.dart' show boxelNameAt;
import 'package:edna/galaxy_map/view/annotations.dart';
import 'package:edna/galaxy_map/view/bookmark_colors.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
import 'package:edna/galaxy_map/view/history_options.dart';
import 'package:edna/galaxy_map/view/layer_panel.dart';
import 'package:edna/galaxy_map/view/map_layers.dart';
import 'package:edna/galaxy_map/view/navigation.dart';
import 'package:edna/galaxy_map/view/options_panel.dart';
import 'package:edna/galaxy_map/view/overview.dart';
import 'package:edna/galaxy_map/view/saved_view.dart';
import 'package:edna/galaxy_map/view/scene.dart';
import 'package:edna/galaxy_map/view/search.dart';
import 'package:edna/galaxy_map/view/surface.dart';
import 'package:edna/l10n/dates.dart' show formatCountdown;
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show galaxyMapFocus;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

class GalaxyMapPage extends StatelessWidget {
  const GalaxyMapPage({super.key});

  @override
  Widget build(final BuildContext context) {
    return SessionBuilder(
      shows: (s) => [
        s.currentGalaxySystem,
        s.isGameRunning,
        s.isLoading,
        PlayerJournal().status.telepresenceMulticrew,
        s.hyperspaceJump,
        s.cmdr?.fid,
        s.bookmarks,
        s.fleetLocations,
        s.gallery,
        s.carrier,
        s.coloniesEnabled,
      ],
      builder: (final context, session) => GalaxyMapView(
        key: const PageStorageKey('galaxy-view'),
        current: session.currentGalaxySystem,
        jump:
            session.isGameRunning &&
                !session.isLoading &&
                !PlayerJournal().status.telepresenceMulticrew
            ? session.hyperspaceJump
            : null,
        commander: session.cmdr?.fid,
        bookmarks: session.bookmarks,
        fleet: session.fleetLocations,
        screenshots: session.gallery,
        carrierJump: session.carrier.jump,
        colonies: session.coloniesEnabled,
      ),
    );
  }
}

/// Camera behaviour for passive galaxy maps in the game overlay.
enum GalaxyMapHud { orbit, hyperspace }

/// The journal supplies the initial viewpoint and the live route.
class GalaxyMapView extends StatefulWidget {
  const GalaxyMapView({
    super.key,
    this.current,
    this.jump,
    this.commander,
    this.bookmarks = const [],
    this.fleet = const [],
    this.screenshots = const [],
    this.carrierJump,
    this.colonies = false,
    this.catalogue,
    this.hud,
    this.now,
    this.surface = GalaxySurface.new,
  });

  final GalaxySystem? current;
  final HyperspaceLeg? jump;
  final String? commander;
  final List<Bookmark> bookmarks;
  final List<FleetLocation> fleet;
  final List<GalleryEntry> screenshots;
  final CarrierJumpPlan? carrierJump;

  /// Whether colonies may be asked for, see `SessionStorage.coloniesEnabled`.
  final bool colonies;
  final GalaxyStars? catalogue;

  /// A passive HUD view without the interactive map controls.
  final GalaxyMapHud? hud;
  final DateTime Function()? now;
  final Widget Function({
    required GalaxyFrame frame,
    required void Function(Object, StackTrace) onError,
  })
  surface;

  @override
  State<GalaxyMapView> createState() => _GalaxyMapViewState();
}

enum _MapPanel { layers, selection, options }

class _GalaxyMapViewState extends State<GalaxyMapView>
    with TickerProviderStateMixin {
  final _route = NavRouteService.instance.route;
  late final _catalogue = widget.catalogue ?? GalaxyStars();
  OrbitCamera? _orbit;
  OrbitCamera get _camera => _orbit!;
  PageStorageBucket? _storage;
  late final _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
  )..addListener(_redraw);
  final _annotationCache = GalaxyAnnotationCache();
  final _clock = Stopwatch()..start();
  late final StreamSubscription<Set<int>> _cellSubscription;
  StreamSubscription<void>? _visitSubscription;
  ViewProjection? _view;
  GalaxyGrid? _grid;
  GalaxyFrame? _frame;
  Offset? _pointer;
  GalaxySystem? _selected;
  bool _bookmarkBusy = false;
  List<GalaxySystem> _bookmarkAnchors = const [];
  List<GalaxySystem?> _history = const [];
  Set<int> _historyCells = const {};
  bool _historyHasGaps = false;
  bool get _showHistory => _layers.enabled.contains(MapLayer.history);
  FlightHistoryFilter _historyFilter = EdnaAppSettings().galaxyHistoryFilter;
  Timer? _historyExpiry;
  Timer? _departureTick;
  (DateTime, String, String?, GalaxyPoint)? _jumpKey;
  GalaxyJump? _jump;
  Ticker? _jumpTicker;
  NavRoute? _jumpRoute;
  NavRoute get _displayedRoute => _jumpRoute ?? _route.value;
  bool _hyperspaceCameraInitialized = false;
  Ticker? _hudOrbit;
  double _hudOrbitSeconds = 0;
  double _nextHudRetry = 0;
  bool get _isHud => widget.hud != null;
  DateTime get _now => widget.now?.call() ?? DateTime.now();
  Set<String> get _bookmarkAddresses => {
    for (final bookmark in widget.bookmarks) bookmark.systemAddress,
  };

  List<({GalaxySystem star, Color color})> get _bookmarkPins {
    final anchors = {
      for (final star in _bookmarkAnchors) ?star.addressKey: star,
    };
    return [
      for (final bookmark in widget.bookmarks)
        if (anchors[bookmark.systemAddress] case final star?)
          (star: star, color: bookmarkCategoryColor(bookmark.category)),
    ];
  }

  bool _bookmarksDirty = false;
  bool _historyDirty = false;
  final _layers = MapLayers();
  bool _layersDirty = false;
  _MapPanel? _panel;
  bool get _layersOpen =>
      _panel == _MapPanel.layers || _panel == _MapPanel.selection;
  bool _loadingOverlays = false;
  Timer? _overlayRefresh;
  Timer? _refineNebulae;
  Timer? _cameraRest;
  int _selectionRequest = 0;
  bool _unavailable = false;

  List<int>? _wanted;
  bool _loading = false;
  bool _readFailed = false;
  bool _refreshPending = false;
  List<GalaxySystem> _stars = const [];
  List<GalaxyStarCell> _visible = const [];
  List<Float32List> _points = const [];
  // The working set and inactive LRU own the cell lifetimes. A cached cell
  // coming back into view still has its original vertex data.
  final _buffers = Expando<Float32List>();
  GalaxyOverview? _overview;

  double get _seconds =>
      _clock.elapsedMicroseconds / Duration.microsecondsPerSecond;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_orbit != null) return;
    if (widget.key is PageStorageKey) _storage = PageStorage.maybeOf(context);
    final saved = _storage == null ? null : savedGalaxyView(context);
    final current = widget.current;
    final options = EdnaAppSettings().galaxyMapOptions;
    if (saved case (:final pose, :final selected, :final following)) {
      _orbit = OrbitCamera(pose: pose, options: options);
      _selected = selected;
      if (following) {
        _camera.centerOn(
          current == null
              ? pose.focus
              : systemFocus(_jump?.position ?? current.position),
          animate: false,
          follow: true,
        );
        _saveView();
      }
    } else {
      _orbit = OrbitCamera(
        options: options,
        focus: current == null
            ? (x: 0, y: 0, z: 0)
            : systemFocus(current.position),
      );
      _saveView();
    }
    if (_isHud) {
      _selected = current;
      _camera.centerOn(
        current == null ? _camera.focus : systemFocus(current.position),
        animate: false,
        follow: true,
      );
      if (widget.hud == GalaxyMapHud.orbit) {
        _hudOrbit = createTicker((elapsed) {
          final seconds =
              elapsed.inMicroseconds / Duration.microsecondsPerSecond;
          _camera.rotate(
            (_hudOrbitSeconds - seconds) * galaxyKeyboardTurnRate / 4,
            0,
          );
          _hudOrbitSeconds = seconds;
          _cameraChanged();
        })..start();
      }
    } else {
      _layers.lookForColonies(_camera.pose.focus);
    }
  }

  void _saveView() => _storage?.writeState(context, (
    pose: _camera.pose,
    selected: _selected,
    following: _camera.following,
  ), identifier: galaxyViewKey);

  @override
  void initState() {
    super.initState();
    _route.addListener(_onRouteChanged);
    _cellSubscription = _catalogue.changes.listen(_onCellsChanged);
    _syncJump();
    if (_isHud) {
      _layers.enabled = {MapLayer.route};
      unawaited(_loadOverview());
      return;
    }
    galaxyMapFocus.addListener(_focusRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusRequest());
    _visitSubscription = _catalogue.visits.listen((_) {
      _refreshOverlays(history: true);
    });
    final saved = EdnaAppSettings().galaxyLayers;
    if (saved != null) {
      _layers.enabled = {
        for (final layer in MapLayer.values)
          if (saved.contains(layer.name)) layer,
      };
    }
    _layers
      ..commander = widget.current?.position
      ..coloniesAllowed = widget.colonies;
    _rebuildLayers(refreshFleet: true);
    _refreshOverlays(
      bookmarks: widget.bookmarks.isNotEmpty,
      history: _showHistory,
    );
    unawaited(_loadOverview());
  }

  @override
  void didUpdateWidget(final GalaxyMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isHud) {
      final current = _selected = widget.current;
      _syncJump();
      if (current != null) {
        final focus = _camera.focus;
        _camera.updateFollow(systemFocus(_jump?.position ?? current.position));
        if (_camera.focus != focus) _view = null;
      }
      return;
    }
    if (widget.bookmarks != oldWidget.bookmarks) {
      final addresses = _bookmarkAddresses;
      _bookmarkAnchors = _bookmarkAnchors
          .where((star) => addresses.contains(star.addressKey))
          .toList();
      if (_bookmarkAnchors.length < addresses.length) {
        _refreshOverlays(bookmarks: true);
      }
    }
    if (widget.commander != oldWidget.commander) {
      _setHistory(const []);
      _refreshOverlays(history: true);
    }
    if (widget.fleet != oldWidget.fleet ||
        widget.screenshots != oldWidget.screenshots ||
        widget.carrierJump != oldWidget.carrierJump) {
      _rebuildLayers(refreshFleet: true);
      _refreshOverlays();
    }
    if (widget.colonies != oldWidget.colonies) {
      _layers.coloniesAllowed = widget.colonies;
      _rebuildLayers();
      _refreshOverlays();
    }
    final current = widget.current;
    if (current?.position != _layers.commander) {
      _layers.commander = current?.position;
      _refreshOverlays();
    }
    final wasFlying = _jump != null;
    _syncJump();
    if (!_camera.following || current == null) return;
    if (wasFlying && _jump == null) {
      // Arrival or cancellation supersedes our estimated position immediately.
      _camera.updateFollow(systemFocus(current.position));
    } else if (current.position != oldWidget.current?.position) {
      _follow(current);
    }
  }

  void _stopJump() {
    _jumpTicker?.dispose();
    _jumpTicker = null;
    _jump?.dispose();
    _jump = null;
    _jumpKey = null;
    _jumpRoute = null;
  }

  void _onRouteChanged() => setState(() {
    if (widget.jump != null) _syncJump();
  });

  void _syncJump() {
    final leg = widget.jump;
    final origin = widget.current;
    if (leg == null || leg.carrier != null || origin == null) {
      _stopJump();
      return;
    }
    // Clients can receive the same leg in successive state snapshots.
    final address = leg.destinationAddressKey;
    final key = (leg.startedAt, leg.destination, address, origin.position);
    final changed = _jumpKey != key;
    if (changed) {
      _stopJump();
      _jumpKey = key;
    }
    _rememberJumpRoute(leg, origin);
    if (_jump != null) return;

    void start(GalaxySystem target) {
      final elapsed = _now.difference(leg.startedAt);
      final jump = _jump = GalaxyJump(origin, target, elapsed);
      _jumpTicker = createTicker((sinceStart) {
        jump.value = elapsed + sinceStart;
        final focus = _camera.focus;
        _camera.updateFollow(systemFocus(jump.position));
        if (widget.hud == GalaxyMapHud.hyperspace && _camera.focus != focus) {
          _cameraChanged();
        }
      })..start();
    }

    // NavRoute may also arrive after StartJump. Prefer it to a pending lookup.
    final target =
        leg.itinerary.firstOrNull?.galaxySystem ??
        _route.value.stops
            .where(
              (s) =>
                  s.hasPosition &&
                  (address != null && s.addressKey != null
                      ? s.addressKey == address
                      : s.system == leg.destination),
            )
            .firstOrNull
            ?.galaxySystem;
    if (target != null) {
      start(target);
    } else if (changed) {
      // A direct jump does not require a plotted route.
      final lookup = address == null
          ? _catalogue.byName(leg.destination, unique: true)
          : _catalogue.byAddress(address);
      unawaited(
        lookup.then(
          (star) {
            if (mounted && _jumpKey == key && _jump == null && star != null) {
              setState(() => start(star));
            }
          },
          onError: (Object error, StackTrace stack) {
            app.log(
              'Galaxy jump destination unavailable',
              error: error,
              stackTrace: stack,
            );
          },
        ),
      );
    }
  }

  void _rememberJumpRoute(final HyperspaceLeg leg, final GalaxySystem origin) {
    if (_jumpRoute != null) return;

    // NavRouteClear can arrive while the final plotted jump is still flying.
    // Keep the route lines until the active leg ends.
    final liveRoute = _route.value;
    if (!liveRoute.isEmpty &&
        _remainingRoute(liveRoute).any((point) => point != origin.position)) {
      _jumpRoute = liveRoute;
    } else if (leg.itinerary.any((stop) => stop.hasPosition)) {
      // The map can open after the game has already cleared the route.
      _jumpRoute = NavRoute(
        stops: [
          RouteStop(
            system: origin.name,
            address: origin.address,
            x: origin.x,
            y: origin.y,
            z: origin.z,
            starClass: origin.starClass,
          ),
          ...leg.itinerary,
        ],
      );
    }
  }

  // Group committed imports, keeping one read in flight and retrying once
  // more when another update arrived during the read.
  void _refreshOverlays({
    final bool bookmarks = false,
    final bool history = false,
  }) {
    _bookmarksDirty |= bookmarks;
    _historyDirty |= history && _showHistory && widget.commander != null;
    _layersDirty |= _layers.needsLoad && !_layers.failed;
    if (!_loadingOverlays &&
        (_bookmarksDirty || _historyDirty || _layersDirty)) {
      _overlayRefresh ??= Timer(const Duration(milliseconds: 75), () {
        _overlayRefresh = null;
        unawaited(_readOverlays());
      });
    }
  }

  Future<void> _readOverlays() async {
    _loadingOverlays = true;
    try {
      while (mounted && (_bookmarksDirty || _historyDirty || _layersDirty)) {
        final bookmarks = _bookmarksDirty;
        final history = _historyDirty;
        final layers = _layersDirty;
        _bookmarksDirty = _historyDirty = _layersDirty = false;
        await Future.wait([
          if (layers && _layers.needsLoad) _loadLayers(),
          if (bookmarks) _loadBookmarks(),
          if (history && _showHistory && widget.commander != null)
            _loadHistory(widget.commander!, _historyFilter),
        ]);
      }
    } finally {
      _loadingOverlays = false;
    }
  }

  void _rebuildLayers({bool refreshFleet = false}) {
    _departureTick?.cancel();
    final now = _now;
    final jump = widget.carrierJump;
    _layers.rebuild(
      widget.fleet,
      refreshFleet: refreshFleet,
      screenshots: widget.screenshots,
      carrierJump: jump != null && jump.departure.isAfter(now) ? jump : null,
    );
    final departure = _layers.carrierDeparture;
    if (departure != null) _scheduleDeparture(departure, now);
  }

  // Align ticks with the scheduled departure. A tick only changes the text,
  // so keep the resolved stars and layer lists until the plan expires.
  void _scheduleDeparture(DateTime departure, DateTime now) {
    final remaining = departure.difference(now).inMicroseconds;
    final delay = (remaining - 1) % Duration.microsecondsPerSecond ~/ 1000 + 1;
    _departureTick = Timer(Duration(milliseconds: delay), () {
      final now = _now;
      if (!departure.isAfter(now)) {
        setState(() => _rebuildLayers());
        return;
      }
      if (_layersOpen ||
          _layers.markers[_selected?.addressKey]?.isDestination == true) {
        setState(() {});
      }
      _scheduleDeparture(departure, now);
    });
  }

  void _lookForColonies() {
    final asked = _layers.coloniesAskedAt;
    final wait = asked == null
        ? Duration.zero
        : asked.add(MapLayers.colonyInterval).difference(DateTime.now());
    if (wait > Duration.zero) {
      _cameraRest = Timer(wait, _lookForColonies);
      return;
    }
    _cameraRest = null;
    _layers.lookForColonies(_camera.pose.focus);
    _refreshOverlays();
  }

  void _toggleLayer(MapLayer layer) {
    setState(() {
      final enabled = _layers.enabled;
      if (!enabled.remove(layer)) enabled.add(layer);
      if (layer == MapLayer.history && !_showHistory) _setHistory(const []);
      if (layer == MapLayer.colonies) {
        _layers.lookForColonies(_camera.pose.focus);
      }
      if (layer.hasPlaces || layer == MapLayer.regions) {
        _layers.failed = false;
        _rebuildLayers(
          refreshFleet: layer.fleet || layer == MapLayer.screenshots,
        );
      }
      EdnaAppSettings().galaxyLayers = {
        for (final layer in enabled) layer.name,
      };
    });
    _refreshOverlays(history: layer == MapLayer.history);
  }

  Future<void> _loadLayers() async {
    try {
      await _layers.load(_catalogue);
    } catch (error, stack) {
      app.log('Galaxy layers unavailable', error: error, stackTrace: stack);
      _layers.failed = true;
    }
    if (!mounted) return;
    setState(() {
      _rebuildLayers();
      final address = _selected?.addressKey;
      final star =
          _layers.markers[address]?.star ?? _layers.nebulae[address]?.star;
      if (star != null) {
        _selected = star;
        _saveView();
      }
    });
  }

  Future<void> _loadBookmarks() async {
    try {
      final stars = await _catalogue.byAddresses(_bookmarkAddresses);
      if (!mounted) return;
      final addresses = _bookmarkAddresses;
      setState(() {
        _bookmarkAnchors = stars
            .where((s) => addresses.contains(s.addressKey))
            .toList();
        final selected = _selected?.addressKey;
        for (final star in _bookmarkAnchors) {
          if (star.addressKey != selected) continue;
          _selected = star;
          _saveView();
          break;
        }
      });
    } catch (error, stack) {
      app.log('Galaxy bookmarks unavailable', error: error, stackTrace: stack);
    }
  }

  Future<void> _loadHistory(
    final String commander,
    final FlightHistoryFilter filter,
  ) async {
    try {
      final range = filter.range(_now);
      final history = await _catalogue.history(
        commander,
        from: range.from,
        to: range.to,
      );
      if (mounted &&
          _showHistory &&
          commander == widget.commander &&
          filter == _historyFilter) {
        setState(() => _setHistory(history));
      }
    } catch (error, stack) {
      app.log('Galaxy history unavailable', error: error, stackTrace: stack);
    }
  }

  void _setHistory(final List<GalaxySystem?> history) {
    _historyExpiry?.cancel();
    _history = history;
    _historyCells = {
      for (final s in history)
        if (s != null) ?galaxyCell(s.x, s.y, s.z),
    };
    _historyHasGaps = history.contains(null);
    _scheduleHistoryExpiry();
  }

  // Expire old points without polling the database while the ship is idle.
  void _scheduleHistoryExpiry() {
    if (_historyFilter.from != null || _historyFilter.to != null) return;
    final first = _history.nonNulls.firstOrNull?.lastVisit;
    if (first == null) return;
    final expiry = first.add(
      _historyFilter.period.duration + const Duration(seconds: 1),
    );
    final delay = expiry.difference(_now);
    // Browser timers cannot represent an entire month or year.
    const day = Duration(days: 1);
    _historyExpiry = Timer(delay > day ? day : delay, () {
      final start = _historyFilter.range(_now).from;
      var skip = 0;
      for (final (index, star) in _history.indexed) {
        if (star == null) continue;
        if (!star.lastVisit!.isBefore(start)) break;
        skip = index + 1;
      }
      if (skip > 0) {
        setState(() => _setHistory(_history.sublist(skip)));
      } else {
        _scheduleHistoryExpiry();
      }
    });
  }

  void _applyHistoryFilter(FlightHistoryFilter filter) {
    setState(() {
      _historyFilter = filter;
      _setHistory(const []);
    });
    EdnaAppSettings().galaxyHistoryFilter = filter;
    _refreshOverlays(history: true);
  }

  void _onCellsChanged(final Set<int> cells) {
    _catalogue.invalidate(cells);
    if (_unavailable) return;
    _layers.invalidate(cells);
    _refreshOverlays(
      bookmarks:
          _bookmarkAnchors.length < _bookmarkAddresses.length ||
          _bookmarkAnchors.any(
            (s) => cells.contains(galaxyCell(s.x, s.y, s.z)),
          ),
      history: _historyHasGaps || cells.any(_historyCells.contains),
    );
    if (_wanted?.any(cells.contains) == true) {
      _refreshPending = true;
      if (!_loading) unawaited(_loadCells());
    }
  }

  @override
  void dispose() {
    _route.removeListener(_onRouteChanged);
    _hudOrbit?.dispose();
    _stopJump();
    galaxyMapFocus.removeListener(_focusRequest);
    unawaited(_cellSubscription.cancel());
    unawaited(_visitSubscription?.cancel());
    _overlayRefresh?.cancel();
    _refineNebulae?.cancel();
    _cameraRest?.cancel();
    _historyExpiry?.cancel();
    _departureTick?.cancel();
    _annotationCache.dispose();
    _orbit?.dispose();
    _fade.dispose();
    super.dispose();
  }

  void _redraw() => setState(() => _frame = null);

  void _cameraChanged() {
    // Appearance sliders need a new frame but the same projection. Keep the
    // current cells even with a wide field of view and a distant far plane.
    final previous = _view;
    final options = _camera.options;
    if (previous != null &&
        previous.options != options &&
        previous.options.fieldOfView == options.fieldOfView &&
        previous.options.starNear == options.starNear &&
        previous.options.starFar == options.starFar) {
      _view = _camera.view(previous.size);
      _redraw();
      return;
    }
    // Limit expensive volume sampling while navigating. After the last
    // gesture, draw once more at full quality, even for an empty star cell.
    if (_layers.nebulae.isNotEmpty) {
      _refineNebulae?.cancel();
      _refineNebulae = Timer(const Duration(milliseconds: 120), () {
        _refineNebulae = null;
        _redraw();
      });
    }
    // Ask for colonies where the camera comes to rest, not on its way.
    if (_layers.showColonies) {
      _cameraRest?.cancel();
      _cameraRest = Timer(const Duration(seconds: 2), _lookForColonies);
    }
    _saveView();
    _view = null;
    _redraw();
  }

  /// Tells the page title what the map is centred on, once this frame is done.
  void _tellCenter(final ViewProjection view) {
    final (:x, :y, :z) = view.focus;
    // The focus is a bit below a centred system, see [systemFocus].
    final point = (x: x, y: y + 0.5, z: z);
    final center = (
      // As much of the sector as is in view from top to bottom.
      boxel: boxelNameAt(point, 2 * view.distance / view.focalLength),
      x: point.x.round(),
      y: point.y.round(),
      z: point.z.round(),
    );
    if (center == galaxyMapCenter.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) galaxyMapCenter.value = center;
    });
  }

  void _request(final ViewProjection view) {
    final frustum = view.frustum;
    final low = frustum.low;
    final high = frustum.high;
    final ids = galaxyCellsInBox(
      low.x,
      low.y,
      low.z,
      high.x,
      high.y,
      high.z,
      include: (final x, final y, final z, final side) => frustum.intersects(
        (x: x, y: y, z: z),
        (x: x + side, y: y + side, z: z + side),
      ),
    );
    if (!listEquals(ids, _wanted)) {
      _wanted = ids;
      _refreshPending = true;
    }
    if (_isHud && _readFailed && _seconds < _nextHudRetry) return;
    if (!_loading && (_refreshPending || _readFailed)) unawaited(_loadCells());
  }

  // Coalesce rapid camera changes into one outstanding query and the latest
  // requested volume. Keep the last buffers on screen until their replacement.
  Future<void> _loadCells() async {
    _loading = true;
    try {
      while (mounted && _wanted != null) {
        final ids = _wanted!;
        _refreshPending = false;
        final cells = await _catalogue.cells(ids);
        if (!mounted) return;
        _readFailed = false;
        if (ids != _wanted || _refreshPending) continue;
        final previousSelection = _selected;
        final current = _selected;
        if (current != null) {
          final cellId = galaxyCell(current.x, current.y, current.z);
          final home = cells.where((c) => c.id == cellId).firstOrNull;
          if (home != null) {
            _selected =
                home.stars
                    .where(
                      (star) => current.addressKey != null
                          ? star.addressKey == current.addressKey
                          : star.position == current.position &&
                                star.name == current.name,
                    )
                    .firstOrNull ??
                _selected;
          }
        }
        if (previousSelection != _selected) _saveView();
        if (listEquals(cells, _visible)) {
          if (previousSelection != _selected) setState(() {});
          break;
        }
        final animate = !MediaQuery.disableAnimationsOf(context);
        final now = _seconds;
        var added = false;
        final points = <Float32List>[];
        for (final cell in cells) {
          if (cell.stars.isEmpty) continue;
          var buffer = _buffers[cell];
          if (buffer == null) {
            // A live import may extend a visible cell. Fade in just its
            // additions, leaving already visible stars at full brightness.
            final previous = _visible.where((c) => c.id == cell.id).firstOrNull;
            added |= animate;
            buffer = _buffers[cell] = packStars(
              cell.stars,
              arrival: animate ? now : -1,
              previous: previous?.stars.map((s) => s.addressKey).toSet(),
            );
          }
          points.add(buffer);
        }
        _visible = cells;
        _stars = [for (final cell in cells) ...cell.stars];
        _points = points;
        if (added) _fade.forward(from: 0);
        _redraw();
        break;
      }
    } catch (error, stack) {
      app.log('Galaxy cells unavailable', error: error, stackTrace: stack);
      _readFailed = true;
      _nextHudRetry = _seconds + 1;
    } finally {
      _loading = false;
      if (mounted && _refreshPending) unawaited(_loadCells());
    }
  }

  Future<void> _loadOverview() async {
    try {
      final overview = await GalaxyOverview.load();
      if (mounted) {
        _overview = overview;
        _redraw();
      }
    } catch (error, stack) {
      app.log('Galaxy overview unavailable', error: error, stackTrace: stack);
    }
  }

  Future<void> _focusRequest() async {
    final target = galaxyMapFocus.value;
    if (!mounted || target == null) return;
    galaxyMapFocus.value = null;
    final address = target.address;
    await _lookup(
      address != null
          ? _catalogue.byAddress(address)
          : _catalogue.byName(target.name),
      center: true,
    );
  }

  Future<void> _lookup(
    final Future<GalaxySystem?> result, {
    required final bool center,
  }) async {
    final request = ++_selectionRequest;
    try {
      final star = await result;
      if (mounted && request == _selectionRequest && star != null) {
        _select(star, center: center);
      }
    } catch (error, stack) {
      app.log('Galaxy system unavailable', error: error, stackTrace: stack);
    }
  }

  void _select(final GalaxySystem? star, {final bool center = false}) {
    _selectionRequest++;
    setState(() => _selected = star);
    _saveView();
    if (star != null && center) {
      _camera.centerOn(
        systemFocus(star.position),
        animate: !MediaQuery.disableAnimationsOf(context),
      );
    }
  }

  void _visitPlace(GalaxySystem star, MapLayer layer, Size size) {
    final cloud = _layers.nebulae[star.addressKey];
    if (layer != MapLayer.volumes || cloud == null) {
      if (size.width < 850) _panel = null;
      _select(star, center: true);
      return;
    }
    _panel = null;
    _select(star);
    // Avoid a nearly edge-on grid through the cloud.
    final pitch = cloud.elevation;
    _camera.fitSphere(
      cloud.center,
      cloud.radius,
      size,
      azimuth: cloud.azimuth,
      elevation: pitch.abs() < .22 ? (pitch < 0 ? -.22 : .22) : pitch,
      animate: !MediaQuery.disableAnimationsOf(context),
    );
  }

  void _follow(final GalaxySystem current) => _camera.centerOn(
    systemFocus(_jump?.position ?? current.position),
    animate: !MediaQuery.disableAnimationsOf(context),
    follow: true,
  );

  Future<void> _toggleBookmark(
    final GalaxySystem star,
    final Bookmark? bookmark,
  ) async {
    setState(() => _bookmarkBusy = true);
    try {
      await BookmarkCommands.instance.run(
        bookmark == null ? BookmarkOp.add : BookmarkOp.remove,
        bookmark == null
            ? {'systemName': star.name, 'systemAddress': star.addressKey}
            : {'id': bookmark.id},
      );
    } catch (error, stack) {
      app.log('Galaxy bookmark unavailable', error: error, stackTrace: stack);
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(tr('Could not update bookmark.'))),
        );
      }
    } finally {
      if (mounted) setState(() => _bookmarkBusy = false);
    }
  }

  void _tap(
    final GalaxyAnnotations annotations,
    final Offset point,
    final bool center,
    final bool nearest,
  ) {
    final star = annotations.systemAt(point);
    if (star == null && nearest) {
      final p = _camera.gridPoint(point, annotations.view.size);
      if (p != null) {
        unawaited(_lookup(_catalogue.nearest(p.x, p.y, p.z), center: false));
        return;
      }
    }
    _select(star, center: center);
  }

  void _fitRoute(
    final Size size,
    final List<GalaxyPoint> points, {
    final bool faceGalacticCentre = true,
  }) {
    // Keep the route away from the search field and the camera controls.
    final edge = math.min(24.0, size.shortestSide / 8);
    final area = Rect.fromLTRB(
      edge,
      _isHud ? edge : math.min(64.0, size.height / 4),
      size.width - (_isHud ? edge : math.min(72.0, size.width / 4)),
      size.height - edge,
    );
    _camera.fitRoute(
      size,
      area,
      points,
      lookTowards: faceGalacticCentre ? galacticCentre.position : null,
      animate: !_isHud && !MediaQuery.disableAnimationsOf(context),
    );
  }

  List<GalaxyPoint> _remainingRoute(final NavRoute route) => [
    for (final stop in route.stops.skip(math.max(0, route.position)))
      ?stop.position,
  ];

  void _fitInitialHyperspaceRoute(final Size size) {
    final route = _displayedRoute;
    final points = <GalaxyPoint>{
      if (widget.current case final current?) current.position,
      if (!route.isEmpty) ..._remainingRoute(route),
    };
    if (points.length >= 2) _fitRoute(size, points.toList());
  }

  void _error(final Object error, final StackTrace stack) {
    app.log(
      'Galaxy renderer unavailable',
      error: error,
      stackTrace: stack,
      level: 1000,
    );
    setState(() => _unavailable = true);
  }

  Widget _viewToolbar(Size size, Color controlsColor, NavRoute route) {
    final animate = !MediaQuery.disableAnimationsOf(context);
    final selection = _selected;
    final address = selection?.addressKey;
    final bookmark = address == null
        ? null
        : widget.bookmarks
              .where(
                (b) =>
                    b.kind == BookmarkKind.system && b.systemAddress == address,
              )
              .firstOrNull;
    final remainingRoute = _remainingRoute(route);
    return Positioned(
      left: 12,
      bottom: 12,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: math.max(0, size.width - 24)),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Material(
                color: controlsColor,
                shape: const HudBorder(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: tr('Zoom Out'),
                      icon: const Icon(Icons.zoom_out),
                      onPressed: () => _camera.topView(size, animate: animate),
                    ),
                    IconButton(
                      tooltip: tr('Zoom In'),
                      icon: const Icon(Icons.zoom_in),
                      onPressed: () => _camera.resetView(animate: animate),
                    ),
                    IconButton(
                      tooltip: tr('Fit Remaining Route'),
                      icon: const Icon(Icons.route_outlined),
                      onPressed: remainingRoute.length < 2
                          ? null
                          : () => _fitRoute(size, remainingRoute),
                    ),
                    IconButton(
                      tooltip: tr('Find nearest…'),
                      icon: const Icon(Icons.travel_explore),
                      onPressed: () => showServiceSearch(
                        context,
                        reference: (_selected ?? widget.current)?.name,
                        colonies: widget.colonies,
                      ),
                    ),
                    IconButton(
                      tooltip: tr('Map layers'),
                      icon: const Icon(Icons.layers_outlined),
                      selectedIcon: const Icon(Icons.layers),
                      isSelected: _layersOpen,
                      onPressed: () => setState(() {
                        _panel = _layersOpen ? null : _MapPanel.layers;
                      }),
                    ),
                    IconButton(
                      tooltip: tr('Map options'),
                      icon: const Icon(Icons.tune),
                      isSelected: _panel == _MapPanel.options,
                      onPressed: () => setState(() {
                        _panel = _panel == _MapPanel.options
                            ? null
                            : _MapPanel.options;
                      }),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: controlsColor,
                shape: const HudBorder(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: bookmark == null
                          ? tr('Add Bookmark')
                          : tr('Remove Bookmark'),
                      icon: Icon(
                        bookmark == null
                            ? Icons.bookmark_add_outlined
                            : Icons.bookmark_remove_outlined,
                      ),
                      onPressed: address == null || _bookmarkBusy
                          ? null
                          : () => _toggleBookmark(selection!, bookmark),
                    ),
                    IconButton(
                      tooltip: tr('Copy the system name'),
                      icon: const Icon(Icons.copy),
                      onPressed: selection == null
                          ? null
                          : () => Clipboard.setData(
                              ClipboardData(text: selection.name),
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(final BuildContext context) {
    if (_unavailable) {
      return Center(child: Text(tr('3D rendering is unavailable.')));
    }
    final dpr = math.min(2.0, MediaQuery.devicePixelRatioOf(context));
    return LayoutBuilder(
      builder: (final context, final constraints) {
        final size = constraints.biggest;
        if (size.isEmpty) return const SizedBox.shrink();
        if (widget.hud == GalaxyMapHud.hyperspace &&
            !_hyperspaceCameraInitialized) {
          _hyperspaceCameraInitialized = true;
          _fitInitialHyperspaceRoute(size);
        }
        if (_view?.size != size) {
          _view = _camera.view(size);
          _frame = null;
          _request(_view!);
        }
        final view = _view!;
        if (!_isHud) _tellCenter(view);
        if (_grid?.covers(view) != true) _grid = GalaxyGrid(view);
        final regions = _layers.regions;
        if (_frame?.dpr != dpr ||
            _frame?.nebulae != _layers.nebulae ||
            _frame?.regionBoundaries != regions?.vertices) {
          _frame = null;
        }
        final frame = _frame ??= GalaxyFrame(
          view: view,
          grid: _grid!,
          dpr: dpr,
          seconds: _seconds,
          systems: _points,
          background: !_isHud,
          overview: _overview,
          regionBoundaries: regions?.vertices,
          moving: _refineNebulae != null,
          nebulaAtlas: _layers.atlas,
          nebulae: _layers.nebulae,
        );
        final route = _layers.enabled.contains(MapLayer.route)
            ? _displayedRoute
            : const NavRoute();
        final panelWidth = math.min(320.0, math.max(1.0, size.width - 24));
        final panelOpen = _panel != null;
        final hideSearch = panelOpen && size.height < 560;
        final panelTop = hideSearch ? 12.0 : 72.0;
        final searchWidth = (size.width - 24).clamp(0.0, SystemSearchBar.width);
        final searchLeft = (size.width - searchWidth) / 2;
        const toolbarWidth = 8 * kMinInteractiveDimension + 8;
        final marker = _layers.selectable[_selected?.addressKey];
        final departure = _layersOpen || marker?.isDestination == true
            ? _layers.carrierDeparture
            : null;
        final countdown = departure == null
            ? null
            : tr('departs in {time}', {
                'time': formatCountdown(departure.difference(_now)),
              });
        final annotations = GalaxyAnnotations(
          cache: _annotationCache,
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
          view: view,
          grid: _grid!,
          stars: _stars,
          selected: _selected,
          current: widget.current,
          jump: _jump,
          pointer: _pointer,
          route: route,
          bookmarks: _bookmarkPins,
          history: _history,
          markers: _layers.markers,
          carrierCountdown: marker?.isDestination == true ? countdown : null,
          nebulae: _layers.nebulae,
          regions: regions,
          controlBounds: _isHud
              ? const []
              : [
                  if (!hideSearch)
                    Rect.fromLTWH(searchLeft, 12, searchWidth, 48),
                  Rect.fromLTWH(12, size.height - 60, toolbarWidth, 48),
                  if (panelOpen)
                    Rect.fromLTWH(
                      12,
                      panelTop,
                      panelWidth,
                      math.max(0, size.height - panelTop - 68),
                    )
                  else if (marker != null)
                    Rect.fromLTWH(12, 72, size.width < 420 ? 76 : 200, 48),
                ],
        );
        final map = Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: widget.surface(frame: frame, onError: _error),
            ),
            if (_jump case final jump?)
              IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(painter: GalaxyJumpLine(view, jump)),
                ),
              ),
            GalaxyPositionMarker(
              key: const ValueKey('galaxy-selection-marker'),
              center: annotations.selectionMarker,
            ),
            ListenableBuilder(
              listenable: _jump ?? const AlwaysStoppedAnimation(0),
              builder: (context, _) => GalaxyPositionMarker(
                key: const ValueKey('galaxy-player-marker'),
                center: annotations.playerMarker,
                color: galaxyPlayerColor,
              ),
            ),
            RepaintBoundary(child: CustomPaint(painter: annotations)),
          ],
        );
        if (_isHud) return ClipRect(child: map);
        final controlsColor = Theme.of(
          context,
        ).colorScheme.surface.withValues(alpha: 0.94);
        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              GalaxyNavigation(
                camera: _camera,
                onChanged: _cameraChanged,
                onClear: () => _select(null),
                onHover: (final p) {
                  if (_pointer != p) setState(() => _pointer = p);
                },
                onSelect: (point, center, nearest) =>
                    _tap(annotations, point, center, nearest),
                overStar: annotations.hovered != null,
                child: map,
              ),
              Positioned(
                left: searchLeft,
                width: searchWidth,
                top: 12,
                child: Visibility(
                  visible: !hideSearch,
                  maintainState: true,
                  child: SystemSearchBar(
                    catalogue: _catalogue,
                    bookmarks: widget.bookmarks,
                    following: _camera.following,
                    onCurrent: widget.current == null
                        ? null
                        : () {
                            _selectionRequest++;
                            _follow(widget.current!);
                          },
                    onSelected: (star) => _select(star, center: true),
                  ),
                ),
              ),
              if (regions?.regionAt(view.focus) case final region?)
                Positioned(
                  right: 12,
                  bottom: size.width < toolbarWidth + 240 ? 68 : 12,
                  child: IgnorePointer(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: math.max(0, size.width - 88),
                      ),
                      child: Text(
                        region,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xfff3dfb6),
                          fontSize: EdnaTheme.fontBody,
                          shadows: [
                            Shadow(blurRadius: 4, color: Color(0xff000000)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              _viewToolbar(size, controlsColor, route),
              if (panelOpen)
                Positioned(
                  left: 12,
                  width: panelWidth,
                  top: panelTop,
                  bottom: 68,
                  child: _panel == _MapPanel.options
                      ? GalaxyOptionsPanel(
                          anchor: Alignment.bottomLeft,
                          options: _camera.options,
                          onChanged: (options) =>
                              _camera.applyOptions(options, size),
                          onCommit: () => EdnaAppSettings().galaxyMapOptions =
                              _camera.options,
                          onClose: () => setState(() => _panel = null),
                        )
                      : GalaxyLayerPanel(
                          anchor: Alignment.bottomLeft,
                          layers: _layers,
                          current: widget.current,
                          selection: marker,
                          carrierCountdown: countdown,
                          showSelection: _panel == _MapPanel.selection,
                          onClose: () => setState(() => _panel = null),
                          onToggle: _toggleLayer,
                          onFit: (stars) {
                            setState(() => _panel = null);
                            final positions = stars
                                .map((star) => star.position)
                                .toSet();
                            if (positions.length == 1) {
                              _select(stars.first, center: true);
                            } else {
                              _fitRoute(
                                size,
                                positions.toList(),
                                faceGalacticCentre: false,
                              );
                            }
                          },
                          onRetry: () {
                            setState(() => _layers.failed = false);
                            _refreshOverlays();
                          },
                          onSelect: (star, layer) =>
                              _visitPlace(star, layer, size),
                          historyOptions: FlightHistoryOptions(
                            filter: _historyFilter,
                            now: widget.now ?? DateTime.now,
                            onChanged: _applyHistoryFilter,
                          ),
                        ),
                )
              else if (marker != null)
                Positioned(
                  left: 12,
                  top: 72,
                  child: Material(
                    color: controlsColor,
                    shape: const HudBorder(),
                    child: TextButton.icon(
                      onPressed: () =>
                          setState(() => _panel = _MapPanel.selection),
                      icon: marker.layer.icon(
                        destination: marker.isDestination,
                      ),
                      label: Text(
                        size.width < 420
                            ? marker.places.length.toString()
                            : tr('In this system ({count})', {
                                'count': marker.places.length,
                              }),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
