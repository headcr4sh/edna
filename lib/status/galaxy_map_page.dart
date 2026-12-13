import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/galaxy_map/bookmark_commands.dart';
import 'package:edna/galaxy_map/bookmarks.dart';
import 'package:edna/galaxy_map/fleet_locations.dart';
import 'package:edna/galaxy_map/galaxy_cells.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:edna/galaxy_map/nav_route.dart';
import 'package:edna/galaxy_map/star_buffer.dart';
import 'package:edna/galaxy_map/view/annotations.dart';
import 'package:edna/galaxy_map/view/camera.dart';
import 'package:edna/galaxy_map/view/grid.dart';
import 'package:edna/galaxy_map/view/layer_panel.dart';
import 'package:edna/galaxy_map/view/map_layers.dart';
import 'package:edna/galaxy_map/view/navigation.dart';
import 'package:edna/galaxy_map/view/overview.dart';
import 'package:edna/galaxy_map/view/scene.dart';
import 'package:edna/galaxy_map/view/search.dart';
import 'package:edna/galaxy_map/view/surface_native.dart'
    if (dart.library.js_interop) 'package:edna/galaxy_map/view/surface_web.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show galaxyMapFocus;
import 'package:edna/status/session_storage.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';

class GalaxyMapPage extends StatelessWidget {
  const GalaxyMapPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return ListenableBuilder(
      listenable: session,
      builder: (final context, _) => GalaxyMapView(
        key: const PageStorageKey('galaxy-view'),
        current: session.currentGalaxySystem,
        commander: session.cmdr?.fid,
        route: session.navRoute,
        bookmarks: session.bookmarks,
        fleet: session.fleetLocations,
      ),
    );
  }
}

/// The journal supplies the initial viewpoint and the live route.
class GalaxyMapView extends StatefulWidget {
  const GalaxyMapView({
    super.key,
    this.current,
    this.commander,
    this.route = const NavRoute(),
    this.bookmarks = const [],
    this.fleet = const [],
    this.catalogue,
    this.surface = GalaxySurface.new,
  });

  final GalaxySystem? current;
  final String? commander;
  final NavRoute route;
  final List<Bookmark> bookmarks;
  final List<FleetLocation> fleet;
  final GalaxyStars? catalogue;
  final Widget Function({
    required GalaxyFrame frame,
    required void Function(Object, StackTrace) onError,
  })
  surface;

  @override
  State<GalaxyMapView> createState() => _GalaxyMapViewState();
}

class _GalaxyMapViewState extends State<GalaxyMapView>
    with SingleTickerProviderStateMixin {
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
  late final StreamSubscription<void> _visitSubscription;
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
  bool _showHistory = false;
  int _historyLimit = 100;
  final _historyInput = TextEditingController();
  final _historyFocus = FocusNode();
  Set<String> get _bookmarkAddresses => {
    for (final bookmark in widget.bookmarks) bookmark.systemAddress,
  };
  bool _bookmarksDirty = false;
  bool _historyDirty = false;
  final _layers = MapLayers();
  bool _layersDirty = false;
  bool _panelOpen = false;
  bool _showSelection = false;
  bool _loadingOverlays = false;
  Timer? _overlayRefresh;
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
    if (_storage?.readState(context, identifier: #galaxyHistory) case (
      final bool show,
      final int limit,
    )) {
      _showHistory = show;
      _historyLimit = limit;
    }
    _historyInput.text = '$_historyLimit';
    if (_storage?.readState(context, identifier: #galaxyLayers)
        case final Set<MapLayer> layers) {
      _layers.enabled = layers;
      _layers.rebuild(widget.fleet, refreshFleet: true);
    }
    _refreshOverlays(history: _showHistory);
    final saved = _storage?.readState(context, identifier: #galaxyCameraPose);
    final current = widget.current;
    if (saved case (
      final GalaxyCameraPose pose,
      final GalaxySystem? selected,
      final bool following,
    )) {
      _orbit = OrbitCamera(pose: pose);
      _selected = selected;
      if (following) {
        _camera.centerOn(
          current == null ? pose.focus : systemFocus(current.position),
          animate: false,
          follow: true,
        );
        _saveView();
      }
    } else {
      _orbit = OrbitCamera(
        focus: current == null
            ? (x: 0, y: 0, z: 0)
            : systemFocus(current.position),
      );
      _saveView();
    }
  }

  void _saveView() => _storage?.writeState(context, (
    _camera.pose,
    _selected,
    _camera.following,
  ), identifier: #galaxyCameraPose);

  @override
  void initState() {
    super.initState();
    galaxyMapFocus.addListener(_focusRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusRequest());
    _cellSubscription = _catalogue.changes.listen(_onCellsChanged);
    _visitSubscription = _catalogue.visits.listen((_) {
      _refreshOverlays(history: true);
    });
    _historyFocus.addListener(() {
      if (!_historyFocus.hasFocus) _applyHistoryLimit();
    });
    _refreshOverlays(bookmarks: widget.bookmarks.isNotEmpty);
    unawaited(_loadOverview());
  }

  @override
  void didUpdateWidget(final GalaxyMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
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
    if (widget.fleet != oldWidget.fleet) {
      _layers.rebuild(widget.fleet, refreshFleet: true);
      _refreshOverlays();
    }
    final current = widget.current;
    if (_camera.following &&
        current != null &&
        current.position != oldWidget.current?.position) {
      _follow(current);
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
            _loadHistory(widget.commander!, _historyLimit),
        ]);
      }
    } finally {
      _loadingOverlays = false;
    }
  }

  void _toggleLayer(MapLayer layer) {
    setState(() {
      final enabled = {..._layers.enabled};
      if (!enabled.remove(layer)) enabled.add(layer);
      _layers.enabled = enabled;
      _layers.failed = false;
      _layers.rebuild(widget.fleet, refreshFleet: layer.fleet);
      _storage?.writeState(context, enabled, identifier: #galaxyLayers);
    });
    _refreshOverlays();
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
      _layers.rebuild(widget.fleet);
      final marker = _layers.markers[_selected?.addressKey];
      if (marker != null) {
        _selected = marker.star;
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

  Future<void> _loadHistory(final String commander, final int limit) async {
    try {
      final history = await _catalogue.history(commander, limit);
      if (mounted &&
          _showHistory &&
          commander == widget.commander &&
          limit == _historyLimit) {
        setState(() => _setHistory(history));
      }
    } catch (error, stack) {
      app.log('Galaxy history unavailable', error: error, stackTrace: stack);
    }
  }

  void _setHistory(final List<GalaxySystem?> history) {
    _history = history;
    _historyCells = {
      for (final s in history)
        if (s != null) ?galaxyCell(s.x, s.y, s.z),
    };
    _historyHasGaps = history.contains(null);
  }

  void _saveHistorySettings() => _storage?.writeState(context, (
    _showHistory,
    _historyLimit,
  ), identifier: #galaxyHistory);

  void _toggleHistory() {
    setState(() {
      _showHistory = !_showHistory;
      if (!_showHistory) _setHistory(const []);
    });
    _saveHistorySettings();
    _refreshOverlays(history: true);
  }

  void _applyHistoryLimit() {
    final limit = math.max(
      1,
      int.tryParse(_historyInput.text) ?? _historyLimit,
    );
    if (_historyInput.text != '$limit') _historyInput.text = '$limit';
    if (limit == _historyLimit || !mounted) return;
    setState(() => _historyLimit = limit);
    _saveHistorySettings();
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
    galaxyMapFocus.removeListener(_focusRequest);
    unawaited(_cellSubscription.cancel());
    unawaited(_visitSubscription.cancel());
    _overlayRefresh?.cancel();
    _historyFocus.dispose();
    _historyInput.dispose();
    _annotationCache.dispose();
    _orbit?.dispose();
    _fade.dispose();
    super.dispose();
  }

  void _redraw() => setState(() => _frame = null);

  void _cameraChanged() {
    _saveView();
    _view = null;
    _redraw();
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

  void _follow(final GalaxySystem current) => _camera.centerOn(
    systemFocus(current.position),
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
            ? {'name': star.name, 'systemAddress': star.addressKey}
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

  void _fitRoute(final Size size, final List<GalaxyPoint> points) {
    // Keep the route away from the search field and the camera controls.
    final edge = math.min(24.0, size.shortestSide / 8);
    final area = Rect.fromLTRB(
      edge,
      math.min(64.0, size.height / 4),
      size.width - math.min(72.0, size.width / 4),
      size.height - edge,
    );
    _camera.fitRoute(
      size,
      area,
      points,
      animate: !MediaQuery.disableAnimationsOf(context),
    );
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
        if (_view?.size != size) {
          _view = _camera.view(size);
          _frame = null;
          _request(_view!);
        }
        final view = _view!;
        if (_grid?.covers(view) != true) _grid = GalaxyGrid(view);
        final regions = _layers.regions;
        if (_frame?.dpr != dpr ||
            _frame?.regionBoundaries != regions?.vertices) {
          _frame = null;
        }
        final frame = _frame ??= GalaxyFrame(
          view: view,
          grid: _grid!,
          dpr: dpr,
          seconds: _seconds,
          systems: _points,
          overview: _overview,
          regionBoundaries: regions?.vertices,
        );
        final annotations = GalaxyAnnotations(
          cache: _annotationCache,
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
          view: view,
          grid: _grid!,
          stars: _stars,
          selected: _selected,
          current: widget.current,
          pointer: _pointer,
          route: widget.route,
          bookmarks: _bookmarkAnchors,
          history: _history,
          markers: _layers.markers,
          regions: regions,
          controlBounds: [
            Rect.fromCenter(
              center: Offset(size.width / 2, 35),
              width: 360,
              height: 48,
            ),
            Rect.fromLTWH(size.width - 60, 72, 48, 248),
            Rect.fromLTWH(
              12,
              72,
              _panelOpen ? 320 : 48,
              _panelOpen ? size.height - 144 : 48,
            ),
          ],
        );
        final selection = _selected;
        final address = selection?.addressKey;
        final marker = _layers.markers[address];
        final panelWidth = math.min(320.0, math.max(1.0, size.width - 84));
        final bookmark = address == null
            ? null
            : widget.bookmarks
                  .where(
                    (b) =>
                        b.kind == BookmarkKind.system &&
                        b.systemAddress == address,
                  )
                  .firstOrNull;
        final controlsColor = Theme.of(
          context,
        ).colorScheme.surface.withValues(alpha: 0.94);
        final remainingRoute = [
          for (final stop in widget.route.stops.skip(
            math.max(0, widget.route.position),
          ))
            ?stop.position,
        ];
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
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      child: widget.surface(frame: frame, onError: _error),
                    ),
                    GalaxyPositionMarker(
                      key: const ValueKey('galaxy-selection-marker'),
                      center: annotations.selectionMarker,
                    ),
                    GalaxyPositionMarker(
                      key: const ValueKey('galaxy-player-marker'),
                      center: annotations.playerMarker,
                      color: galaxyPlayerColor,
                    ),
                    RepaintBoundary(child: CustomPaint(painter: annotations)),
                  ],
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                top: 12,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: GalaxySearch(
                      catalogue: _catalogue,
                      onSelected: (star) => _select(star, center: true),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 12,
                top: 72,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Material(
                      color: controlsColor,
                      borderRadius: BorderRadius.circular(8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: tr('Current Position'),
                            icon: const Icon(Icons.my_location),
                            isSelected: _camera.following,
                            onPressed: widget.current == null
                                ? null
                                : () {
                                    _selectionRequest++;
                                    _follow(widget.current!);
                                  },
                          ),
                          IconButton(
                            tooltip: tr('Zoom Out'),
                            icon: const Icon(Icons.zoom_out),
                            onPressed: () => _camera.topView(
                              size,
                              animate: !MediaQuery.disableAnimationsOf(context),
                            ),
                          ),
                          IconButton(
                            tooltip: tr('Zoom In'),
                            icon: const Icon(Icons.zoom_in),
                            onPressed: () => _camera.resetView(
                              animate: !MediaQuery.disableAnimationsOf(context),
                            ),
                          ),
                          IconButton(
                            tooltip: tr('Fit Remaining Route'),
                            icon: const Icon(Icons.route_outlined),
                            onPressed:
                                widget.route.isEmpty ||
                                    remainingRoute.length < 2
                                ? null
                                : () => _fitRoute(size, remainingRoute),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Material(
                      color: controlsColor,
                      borderRadius: BorderRadius.circular(8),
                      child: IconButton(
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
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 12,
                top: 72,
                child: _panelOpen
                    ? SizedBox(
                        width: panelWidth,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: math.max(1, size.height - 144),
                          ),
                          child: GalaxyLayerPanel(
                            layers: _layers,
                            current: widget.current,
                            selection: marker,
                            showSelection: _showSelection,
                            onClose: () => setState(() => _panelOpen = false),
                            onToggle: _toggleLayer,
                            onFit: (stars) {
                              setState(() => _panelOpen = false);
                              final positions = stars
                                  .map((star) => star.position)
                                  .toSet();
                              if (positions.length == 1) {
                                _select(stars.first, center: true);
                              } else {
                                _fitRoute(size, positions.toList());
                              }
                            },
                            onRetry: () {
                              setState(() => _layers.failed = false);
                              _refreshOverlays();
                            },
                            onSelect: (star) {
                              if (size.width < 850) _panelOpen = false;
                              _select(star, center: true);
                            },
                          ),
                        ),
                      )
                    : Material(
                        color: controlsColor,
                        borderRadius: BorderRadius.circular(8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: tr('Map layers'),
                              icon: const Icon(Icons.layers_outlined),
                              selectedIcon: const Icon(Icons.layers),
                              isSelected: _layers.enabled.isNotEmpty,
                              onPressed: () => setState(() {
                                _showSelection = false;
                                _panelOpen = true;
                              }),
                            ),
                            if (marker != null)
                              TextButton.icon(
                                onPressed: () => setState(() {
                                  _showSelection = true;
                                  _panelOpen = true;
                                }),
                                icon: Icon(
                                  marker.layer.icon,
                                  color: marker.layer.color,
                                ),
                                label: Text(
                                  size.width < 420
                                      ? marker.places.length.toString()
                                      : tr('In this system ({count})', {
                                          'count': marker.places.length,
                                        }),
                                ),
                              ),
                          ],
                        ),
                      ),
              ),
              if (regions?.regionAt(view.focus) case final region?)
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: IgnorePointer(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: math.max(
                          0,
                          size.width - (_showHistory ? 220 : 88),
                        ),
                      ),
                      child: Text(
                        region,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xfff3dfb6),
                          fontSize: 14,
                          shadows: [
                            Shadow(blurRadius: 4, color: Color(0xff000000)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 12,
                bottom: 12,
                child: Material(
                  color: controlsColor,
                  borderRadius: BorderRadius.circular(8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: tr('Flight history'),
                        icon: const Icon(Icons.history),
                        isSelected: _showHistory,
                        onPressed: _toggleHistory,
                      ),
                      if (_showHistory)
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: SizedBox(
                            width: 124,
                            child: TextField(
                              controller: _historyInput,
                              focusNode: _historyFocus,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: InputDecoration(
                                labelText: tr('Last visits'),
                                isDense: true,
                              ),
                              onSubmitted: (_) => _applyHistoryLimit(),
                              onTapOutside: (_) => _historyFocus.unfocus(),
                            ),
                          ),
                        ),
                    ],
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
