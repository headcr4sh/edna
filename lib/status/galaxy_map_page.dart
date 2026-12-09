import 'dart:async' show Timer;
import 'dart:math' as math;

import 'package:edna/galaxy_map/service_search_sheet.dart';
import 'dart:ui' as ui;

import 'package:edna/galaxy_map/galactic_centre.dart';
import 'package:edna/galaxy_map/nav_route.dart' show NavRoute;
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/system_lookup.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show galaxyMapFocus;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:edna/widgets/hud_search.dart';
import 'package:material_ui/material_ui.dart';

/// Which part of the galaxy is on screen: the point of the galaxy in the
/// middle of the widget and how many pixels a light year is.
///
/// The map looks down on the galactic plane: `x` of a system goes to the right
/// and `z` - towards the galactic centre - up the screen.
final class GalaxyViewport {
  const GalaxyViewport({
    required this.centerX,
    required this.centerZ,
    required this.pixelsPerLy,
  });

  final double centerX;
  final double centerZ;
  final double pixelsPerLy;

  /// The whole galaxy fits a phone: about 100,000 light years.
  static const double minScale = 0.003;

  /// A system next to the next, a few light years in 100 pixels.
  static const double maxScale = 40;

  Offset toScreen(final double x, final double z, final Size size) => Offset(
    size.width / 2 + (x - centerX) * pixelsPerLy,
    size.height / 2 - (z - centerZ) * pixelsPerLy,
  );

  (double, double) toWorld(final Offset p, final Size size) => (
    centerX + (p.dx - size.width / 2) / pixelsPerLy,
    centerZ - (p.dy - size.height / 2) / pixelsPerLy,
  );

  GalaxyViewport movedByPixels(final Offset delta) => GalaxyViewport(
    centerX: centerX - delta.dx / pixelsPerLy,
    centerZ: centerZ + delta.dy / pixelsPerLy,
    pixelsPerLy: pixelsPerLy,
  );

  /// Zooms by [factor], keeping the point of the galaxy under [focus] under it.
  GalaxyViewport zoomed(
    final double factor,
    final Offset focus,
    final Size size,
  ) {
    final scale = (pixelsPerLy * factor).clamp(minScale, maxScale);
    final (wx, wz) = toWorld(focus, size);
    return GalaxyViewport(
      centerX: wx - (focus.dx - size.width / 2) / scale,
      centerZ: wz + (focus.dy - size.height / 2) / scale,
      pixelsPerLy: scale,
    );
  }

  GalaxyViewport withScale(final double scale) => GalaxyViewport(
    centerX: centerX,
    centerZ: centerZ,
    pixelsPerLy: scale.clamp(minScale, maxScale),
  );
}

/// The galaxy as the player has seen it: the route they flew, the systems they
/// visited and - zoomed in - the systems around them. Drag to move, pinch or
/// scroll to zoom, tap a system to see what is known of it.
///
/// What is shown comes from the player journal, from the systems visited in
/// earlier sessions and from EDSM, see `GalaxyService`.
class GalaxyMapPage extends StatelessWidget {
  const GalaxyMapPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) {
          if (session.isLoading) return const EliteSpinner(size: 80);
          return GalaxyMapView(
            map: session.galaxyMap ?? const GalaxyMap(),
            route: session.navRoute,
            jumpRange: session.ship?.maxJumpRange,
          );
        },
      ),
    );
  }
}

class GalaxyMapView extends StatefulWidget {
  GalaxyMapView({
    super.key,
    required this.map,
    this.route = const NavRoute(),
    this.jumpRange,
    final SystemLookup? lookup,
  }) : lookup = lookup ?? SystemLookup();

  final GalaxyMap map;

  /// How far the ship of the player jumps at most (`MaxJumpRange` of the
  /// loadout), in ly; drawn around them, with the systems within it marked
  /// by whether they lead away from the galactic centre or towards it.
  final double? jumpRange;

  /// The plotted route, drawn ahead of the player.
  final NavRoute route;

  /// Where the details of systems and the search come from beyond the map.
  final SystemLookup lookup;

  @override
  State<GalaxyMapView> createState() => _GalaxyMapViewState();
}

class _GalaxyMapViewState extends State<GalaxyMapView> {
  GalaxyViewport? _view;
  GalaxySystem? _selected;
  String? _centeredOn;

  /// Whether the player moved or zoomed the map: it then stays where it is when
  /// the ship jumps on.
  bool _userMoved = false;

  // The state of the gesture in progress. These live here and not in `build`,
  // which runs again after every update of the gesture.
  Offset? _lastFocal;
  double _lastScale = 1;

  final _searchController = TextEditingController();
  List<GalaxySystem> _results = const [];

  /// What became of asking EDSM for the query, shown below the results.
  _RemoteSearch _remote = _RemoteSearch.idle;
  Timer? _searchTimer;
  int _searchRound = 0;
  final Map<String, Future<SystemDetails?>> _details = {};

  GalaxyViewport get _viewport =>
      _view ??
      const GalaxyViewport(centerX: 0, centerZ: 12000, pixelsPerLy: 0.006);

  @override
  void initState() {
    super.initState();
    galaxyMapFocus.addListener(_onFocusRequest);
    // Asked for before the map was built - the page is built for it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _onFocusRequest());
  }

  @override
  void dispose() {
    galaxyMapFocus.removeListener(_onFocusRequest);
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// Shows the system some other page asked for, see [galaxyMapFocus]: the
  /// system if its place is known - or found at EDSM -, else the search for
  /// its name, which tells what became of it.
  Future<void> _onFocusRequest() async {
    final name = galaxyMapFocus.value;
    if (name == null || !mounted) return;
    galaxyMapFocus.value = null;
    bool exact(final GalaxySystem s) =>
        s.name.toLowerCase() == name.toLowerCase();
    var system = _localMatches(name).where(exact).firstOrNull;
    system ??= (await widget.lookup.search(name))?.where(exact).firstOrNull;
    if (!mounted) return;
    if (system != null) {
      _goTo(system);
    } else {
      _searchController.text = name;
      _onQueryChanged(name);
    }
  }

  /// The view which shows the player and the way they came: the last jumps
  /// fit the screen, and a handful of systems around are in view at least.
  GalaxyViewport _initialView(final Size size) {
    final current = widget.map.current!;
    final trail = widget.map.trail;
    final recent = trail.length > 25 ? trail.sublist(trail.length - 25) : trail;
    var minX = current.x, maxX = current.x, minZ = current.z, maxZ = current.z;
    for (final s in recent) {
      minX = math.min(minX, s.x);
      maxX = math.max(maxX, s.x);
      minZ = math.min(minZ, s.z);
      maxZ = math.max(maxZ, s.z);
    }
    final width = math.max(maxX - minX, 40);
    final height = math.max(maxZ - minZ, 40);
    final scale = math
        .min((size.width * 0.7) / width, (size.height * 0.7) / height)
        .clamp(0.05, 4.0)
        .toDouble();
    return GalaxyViewport(
      centerX: (minX + maxX) / 2,
      centerZ: (minZ + maxZ) / 2,
      pixelsPerLy: scale,
    );
  }

  /// Centres the map on the player when the first system is known, and again
  /// when the ship jumped while the map was not moved by hand.
  void _follow(final Size size) {
    final current = widget.map.current;
    if (current == null || _centeredOn == current.name) return;
    if (_view == null) {
      _view = _initialView(size);
    } else if (!_userMoved) {
      _view = GalaxyViewport(
        centerX: current.x,
        centerZ: current.z,
        pixelsPerLy: _view!.pixelsPerLy,
      );
    }
    _centeredOn = current.name;
  }

  void _recenter(final Size size) {
    if (widget.map.current == null) return;
    setState(() {
      _userMoved = false;
      _centeredOn = null;
      _view = null;
      _follow(size);
    });
  }

  void _zoomBy(final double factor, final Size size) => setState(() {
    _userMoved = true;
    _view = _viewport.zoomed(factor, size.center(Offset.zero), size);
  });

  /// Shows [system] in the middle of the map, selected.
  void _goTo(final GalaxySystem system) => setState(() {
    _userMoved = true;
    _selected = system;
    _searchController.clear();
    _results = const [];
    _remote = _RemoteSearch.idle;
    _view = GalaxyViewport(
      centerX: system.x,
      centerZ: system.z,
      pixelsPerLy: _viewport.pixelsPerLy < 0.2 ? 1.5 : _viewport.pixelsPerLy,
    );
  });

  /// What is known of the galaxy without asking anybody: where the query is
  /// part of the name, the names that start with it first.
  List<GalaxySystem> _localMatches(final String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final seen = <String>{};
    final found = <GalaxySystem>[];
    for (final s in [
      ...galaxyLandmarks,
      if (widget.map.current != null) widget.map.current!,
      ...widget.map.visited,
      ...widget.map.nearby,
    ]) {
      if (s.name.toLowerCase().contains(q) && seen.add(s.name.toLowerCase())) {
        found.add(s);
      }
    }
    found.sort((a, b) {
      final sa = a.name.toLowerCase().startsWith(q) ? 0 : 1;
      final sb = b.name.toLowerCase().startsWith(q) ? 0 : 1;
      return sa != sb ? sa - sb : a.name.compareTo(b.name);
    });
    return found.take(8).toList();
  }

  void _onQueryChanged(final String query) {
    final enough = query.trim().length >= 3;
    setState(() {
      _results = _localMatches(query);
      _remote = enough ? _RemoteSearch.searching : _RemoteSearch.idle;
    });
    _searchTimer?.cancel();
    final round = ++_searchRound;
    if (!enough) return;
    // EDSM knows far more systems than the map shows; ask it once the player
    // stopped typing.
    _searchTimer = Timer(const Duration(milliseconds: 400), () async {
      final remote = await widget.lookup.search(query);
      if (!mounted || round != _searchRound) return;
      final names = {for (final s in _results) s.name.toLowerCase()};
      setState(() {
        _remote = remote == null
            ? _RemoteSearch.unavailable
            : _RemoteSearch.done;
        _results = [
          ..._results,
          for (final s in remote ?? const <GalaxySystem>[])
            if (names.add(s.name.toLowerCase())) s,
        ].take(12).toList();
      });
    });
  }

  /// The system nearest to [position] within a finger's width, if any.
  GalaxySystem? _hit(final Offset position, final Size size) {
    GalaxySystem? best;
    var bestDistance = 20.0;
    void consider(final Iterable<GalaxySystem> systems) {
      for (final s in systems) {
        final d = (_viewport.toScreen(s.x, s.z, size) - position).distance;
        if (d < bestDistance) {
          bestDistance = d;
          best = s;
        }
      }
    }

    consider(galaxyLandmarks);
    if (_viewport.pixelsPerLy >= _nearbyScale) consider(widget.map.nearby);
    consider(widget.map.visited);
    final current = widget.map.current;
    if (current != null) consider([current]);
    return best;
  }

  /// From this zoom on, the systems around the player are drawn.
  static const double _nearbyScale = 0.8;

  @override
  Widget build(final BuildContext context) => LayoutBuilder(
    builder: (final context, final constraints) {
      final size = constraints.biggest;
      _follow(size);
      final view = _viewport;
      return Stack(
        children: [
          Positioned.fill(
            child: Listener(
              onPointerSignal: (final event) {
                if (event is PointerScrollEvent) {
                  setState(() {
                    _userMoved = true;
                    _view = view.zoomed(
                      math.exp(-event.scrollDelta.dy / 300),
                      event.localPosition,
                      size,
                    );
                  });
                }
              },
              child: GestureDetector(
                onScaleStart: (final d) {
                  _lastFocal = d.localFocalPoint;
                  _lastScale = 1;
                },
                onScaleUpdate: (final d) => setState(() {
                  _userMoved = true;
                  var next = _viewport;
                  final last = _lastFocal;
                  if (last != null) {
                    next = next.movedByPixels(d.localFocalPoint - last);
                  }
                  _lastFocal = d.localFocalPoint;
                  if (d.scale != _lastScale && _lastScale > 0) {
                    next = next.zoomed(
                      d.scale / _lastScale,
                      d.localFocalPoint,
                      size,
                    );
                  }
                  _lastScale = d.scale;
                  _view = next;
                }),
                onTapUp: (final d) =>
                    setState(() => _selected = _hit(d.localPosition, size)),
                child: CustomPaint(
                  painter: GalaxyPainter(
                    map: widget.map,
                    route: widget.route,
                    view: view,
                    selected: _selected,
                    accent: EdnaTheme.orange,
                    showNearby: view.pixelsPerLy >= _nearbyScale,
                    jumpRange: widget.jumpRange,
                  ),
                  size: size,
                ),
              ),
            ),
          ),
          // Below the search, at its right end: the field spans the width,
          // its matches show over the buttons.
          Positioned(
            right: HudSearch.padding.right,
            top: HudSearch.padding.top + HudSearch.height + HudSearch.gap,
            child: Column(
              spacing: HudSearch.gap,
              children: [
                HudToolButton(
                  icon: Icons.add,
                  tooltip: tr('Zoom in'),
                  onPressed: () => _zoomBy(1.6, size),
                ),
                HudToolButton(
                  icon: Icons.remove,
                  tooltip: tr('Zoom out'),
                  onPressed: () => _zoomBy(1 / 1.6, size),
                ),
                HudToolButton(
                  icon: Icons.my_location,
                  tooltip: tr('Where I am'),
                  onPressed: widget.map.current == null
                      ? null
                      : () => _recenter(size),
                ),
                HudToolButton(
                  icon: Icons.travel_explore,
                  tooltip: tr('Find nearest…'),
                  onPressed: () => showServiceSearch(
                    context,
                    reference: widget.map.current?.name,
                  ),
                ),
                HudToolButton(
                  icon: Icons.blur_circular,
                  tooltip: tr('The whole galaxy'),
                  onPressed: () => setState(() {
                    _userMoved = true;
                    _view = const GalaxyViewport(
                      centerX: 0,
                      centerZ: 12000,
                      pixelsPerLy: 0.0045,
                    );
                  }),
                ),
              ],
            ),
          ),
          Positioned(
            left: HudSearch.padding.left,
            right: HudSearch.padding.right,
            top: HudSearch.padding.top,
            child: _SearchPanel(
              controller: _searchController,
              results: _results,
              remote: _remote,
              from: widget.map.current,
              onChanged: _onQueryChanged,
              onPick: _goTo,
            ),
          ),
          Positioned(
            left: 12,
            bottom: 12,
            child: _ScaleBar(pixelsPerLy: view.pixelsPerLy),
          ),
          if (_selected != null)
            Positioned(
              left: 12,
              right: 12,
              bottom: 40,
              child: _SystemCard(
                key: ValueKey('card-${_selected!.name}'),
                system: _selected!,
                from: widget.map.current,
                jumpRange: widget.jumpRange,
                details: _details.putIfAbsent(
                  _selected!.name,
                  () => galaxyLandmarks.any((l) => l.name == _selected!.name)
                      ? Future.value(const SystemDetails())
                      : widget.lookup.details(_selected!.name),
                ),
                onClose: () => setState(() => _selected = null),
              ),
            ),
        ],
      );
    },
  );
}

/// Where asking EDSM for the query of the search stands.
enum _RemoteSearch { idle, searching, done, unavailable }

/// The field to search a system by name and the matches below it.
class _SearchPanel extends StatelessWidget {
  const _SearchPanel({
    required this.controller,
    required this.results,
    required this.remote,
    required this.from,
    required this.onChanged,
    required this.onPick,
  });

  final TextEditingController controller;
  final List<GalaxySystem> results;
  final _RemoteSearch remote;
  final GalaxySystem? from;
  final ValueChanged<String> onChanged;
  final ValueChanged<GalaxySystem> onPick;

  @override
  Widget build(final BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      // The same field as the search of the comms page.
      HudSearchField(
        key: const ValueKey('galaxy-search'),
        controller: controller,
        hintText: tr('Search a system…'),
        onChanged: onChanged,
      ),
      if (results.isNotEmpty || remote != _RemoteSearch.idle)
        Padding(
          padding: const EdgeInsets.only(top: HudSearch.resultsGap),
          child: Material(
            color: HudSearch.fill,
            shape: HudSearch.panelShape,
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final s in results)
                  ListTile(
                    key: ValueKey('result-${s.name}'),
                    dense: true,
                    title: Text(s.name),
                    subtitle: from == null
                        ? null
                        : Text(
                            tr('{distance} away', {
                              'distance': formatLightYears(s.distanceTo(from!)),
                            }),
                          ),
                    onTap: () => onPick(s),
                  ),
                if (switch (remote) {
                      _RemoteSearch.searching => tr('Asking EDSM…'),
                      _RemoteSearch.unavailable => tr(
                        'EDSM cannot be reached right now.',
                      ),
                      _RemoteSearch.done when results.isEmpty => tr(
                        'No system of this name is known.',
                      ),
                      _ => null,
                    }
                    case final note?)
                  Padding(
                    key: const ValueKey('search-note'),
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      note,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _ScaleBar extends StatelessWidget {
  const _ScaleBar({required this.pixelsPerLy});

  final double pixelsPerLy;

  @override
  Widget build(final BuildContext context) {
    final ly = niceDistance(80 / pixelsPerLy);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          formatLightYears(ly),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        Container(width: ly * pixelsPerLy, height: 3, color: EdnaTheme.orange),
      ],
    );
  }
}

class _SystemCard extends StatelessWidget {
  /// How far [system] is from the galactic centre and - seen from where the
  /// player is - whether it leads out or in, and whether it is in reach.
  Widget _centreLine(final TextTheme theme) {
    final s = system;
    final f = from;
    final away = from != null && f!.name != s.name;
    final jump = away ? s.distanceTo(f) : null;
    final range = jumpRange;
    return Wrap(
      key: const ValueKey('card-centre'),
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          tr('{distance} ly from the galactic centre', {
            'distance': formatNumber(distanceToCentre(s.x, s.y, s.z).round()),
          }),
          style: theme.bodySmall,
        ),
        if (away)
          CentreDeltaChip(
            delta: centreDelta(f.x, f.y, f.z, s.x, s.y, s.z),
            jump: jump,
          ),
        if (away && range != null && range > 0)
          Text(
            jump! <= range
                ? tr('in jump range')
                : tr('{n} jumps at least', {'n': (jump / range).ceil()}),
            key: const ValueKey('card-reach'),
            style: theme.bodySmall?.copyWith(
              color: jump <= range ? EdnaTheme.ok : EdnaTheme.label,
            ),
          ),
      ],
    );
  }

  const _SystemCard({
    super.key,
    required this.system,
    required this.from,
    this.jumpRange,
    required this.details,
    required this.onClose,
  });

  final GalaxySystem system;
  final GalaxySystem? from;
  final double? jumpRange;
  final Future<SystemDetails?> details;
  final VoidCallback onClose;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final here = from != null && from!.name == system.name;
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.5,
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: EdnaTheme.panelBg,
        border: Border.all(color: EdnaTheme.panelBorder, width: 1.5),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    system.name,
                    style: TextStyle(
                      color: EdnaTheme.orange,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '${system.x.toStringAsFixed(1)} / '
                    '${system.y.toStringAsFixed(1)} / '
                    '${system.z.toStringAsFixed(1)} ly',
                    style: theme.bodySmall,
                  ),
                  if (from != null && !here)
                    Text(
                      tr('{distance} from {name}', {
                        'distance': formatLightYears(system.distanceTo(from!)),
                        'name': from!.name,
                      }),
                      style: theme.bodySmall,
                    ),
                  if (here) Text(tr('You are here'), style: theme.bodySmall),
                  _centreLine(theme),
                  if (system.visits != null)
                    Text(
                      system.lastVisit == null
                          ? tr('Visited {count}×', {'count': system.visits})
                          : tr('Visited {count}×, last on {date}', {
                              'count': system.visits,
                              'date': system.lastVisit!
                                  .toLocal()
                                  .toString()
                                  .substring(0, 10),
                            }),
                      style: theme.bodySmall,
                    ),
                  FutureBuilder<SystemDetails?>(
                    future: details,
                    builder: (final context, final snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        );
                      }
                      final d = snapshot.data;
                      if (d == null) {
                        return Text(
                          tr('Details are not available right now.'),
                          style: theme.bodySmall,
                        );
                      }
                      if (d.isEmpty) return const SizedBox.shrink();
                      final rows = <(String, String)>[
                        if (d.primaryStarType != null)
                          (
                            tr('Star'),
                            d.primaryStarScoopable == true
                                ? tr('{type} · scoopable', {
                                    'type': d.primaryStarType,
                                  })
                                : '${d.primaryStarType}',
                          ),
                        if (d.allegiance != null)
                          (tr('Allegiance'), d.allegiance!),
                        if (d.government != null)
                          (tr('Government'), d.government!),
                        if (d.faction != null)
                          (
                            tr('Controlling faction'),
                            '${d.faction}'
                                '${d.factionState == null ? '' : ' (${d.factionState})'}',
                          ),
                        if (d.economy != null)
                          (
                            tr('Economy'),
                            '${d.economy}'
                                '${d.secondEconomy == null || d.secondEconomy == 'None' ? '' : ' / ${d.secondEconomy}'}',
                          ),
                        if (d.security != null) (tr('Security'), d.security!),
                        if (d.population != null)
                          (tr('Population'), formatNumber(d.population!)),
                        if (d.permit != null) (tr('Permit'), d.permit!),
                      ];
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final (label, value) in rows)
                              Text('$label: $value', style: theme.bodySmall),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          IconButton(icon: const Icon(Icons.close), onPressed: onClose),
        ],
      ),
    );
  }
}

/// [ly] rounded down to 1, 2 or 5 times a power of ten: a length for a scale
/// bar.
double niceDistance(final double ly) {
  if (ly <= 0 || ly.isNaN || ly.isInfinite) return 1;
  final magnitude = math.pow(10, (math.log(ly) / math.ln10).floor()).toDouble();
  final n = ly / magnitude;
  return magnitude * (n >= 5 ? 5 : (n >= 2 ? 2 : 1));
}

/// Draws [map] in [view].
class GalaxyPainter extends CustomPainter {
  GalaxyPainter({
    required this.map,
    this.route = const NavRoute(),
    required this.view,
    required this.selected,
    required this.accent,
    required this.showNearby,
    this.jumpRange,
  });

  /// See [GalaxyMapView.jumpRange].
  final double? jumpRange;

  final GalaxyMap map;
  final NavRoute route;
  final GalaxyViewport view;
  final GalaxySystem? selected;
  final Color accent;
  final bool showNearby;

  /// The disc of the galaxy: its centre (Sagittarius A*) and its radius.
  static const double _discX = 25;
  static const double _discZ = 25900;
  static const double _discRadius = 45000;

  @override
  void paint(final Canvas canvas, final Size size) {
    canvas.clipRect(Offset.zero & size);
    _disc(canvas, size);
    _grid(canvas, size);
    _visited(canvas, size);
    if (showNearby) _jumpRange(canvas, size);
    if (showNearby) _nearby(canvas, size);
    _trail(canvas, size);
    _route(canvas, size);
    _landmarks(canvas, size);
    _current(canvas, size);
    final s = selected;
    if (s != null) {
      final p = view.toScreen(s.x, s.z, size);
      canvas.drawCircle(p, 2.5, Paint()..color = Colors.white);
      canvas.drawCircle(
        p,
        10,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white,
      );
    }
  }

  void _disc(final Canvas canvas, final Size size) {
    final centre = view.toScreen(_discX, _discZ, size);
    final radius = _discRadius * view.pixelsPerLy;
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        centre,
        math.max(radius, 1),
        [
          accent.withValues(alpha: 0.22),
          accent.withValues(alpha: 0.07),
          accent.withValues(alpha: 0.0),
        ],
        const [0, 0.55, 1],
      );
    canvas.drawCircle(centre, radius, paint);
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = accent.withValues(alpha: 0.18),
    );
  }

  /// Lines every 1, 2 or 5 × 10ⁿ light years, as far apart as 60 pixels.
  void _grid(final Canvas canvas, final Size size) {
    final step = niceDistance(60 / view.pixelsPerLy);
    final (left, top) = view.toWorld(Offset.zero, size);
    final (right, bottom) = view.toWorld(Offset(size.width, size.height), size);
    final paint = Paint()
      ..color = EdnaTheme.panelBorder.withValues(alpha: 0.55)
      ..strokeWidth = 1;
    final line = Paint()..color = EdnaTheme.panelBorder;
    for (var x = (left / step).floor() * step; x <= right; x += step) {
      final sx = view.toScreen(x, 0, size).dx;
      canvas.drawLine(
        Offset(sx, 0),
        Offset(sx, size.height),
        x == 0 ? line : paint,
      );
    }
    for (var z = (bottom / step).floor() * step; z <= top; z += step) {
      final sy = view.toScreen(0, z, size).dy;
      canvas.drawLine(
        Offset(0, sy),
        Offset(size.width, sy),
        z == 0 ? line : paint,
      );
    }
  }

  void _visited(final Canvas canvas, final Size size) {
    final paint = Paint()..color = accent.withValues(alpha: 0.75);
    final radius = view.pixelsPerLy > 0.5 ? 2.5 : 1.5;
    for (final s in map.visited) {
      final p = view.toScreen(s.x, s.z, size);
      if (_onScreen(p, size)) canvas.drawCircle(p, radius, paint);
    }
  }

  /// A faint ring as far as the ship jumps, around the player.
  void _jumpRange(final Canvas canvas, final Size size) {
    final c = map.current;
    final range = jumpRange;
    if (c == null || range == null || range <= 0) return;
    final p = view.toScreen(c.x, c.z, size);
    final r = range * view.pixelsPerLy;
    if (r < 6) return;
    canvas
      ..drawCircle(p, r, Paint()..color = accent.withValues(alpha: 0.04))
      ..drawCircle(
        p,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = accent.withValues(alpha: 0.35),
      );
  }

  void _nearby(final Canvas canvas, final Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.55);
    final labels = view.pixelsPerLy >= 3;
    final c = map.current;
    final range = jumpRange;
    for (final s in map.nearby) {
      final p = view.toScreen(s.x, s.z, size);
      if (!_onScreen(p, size)) continue;
      // Within reach: lit by whether it leads out or in, see
      // `CentreHeading`.
      final jump = c == null ? null : s.distanceTo(c);
      if (c != null && range != null && jump! <= range && jump > 0) {
        final heading = CentreHeading.of(
          centreDelta(c.x, c.y, c.z, s.x, s.y, s.z),
          jump: jump,
        );
        canvas.drawCircle(
          p,
          2.4,
          Paint()..color = centreHeadingColor(heading).withValues(alpha: 0.9),
        );
        if (labels) _label(canvas, s.name, p + const Offset(5, -5), 10, 0.8);
        continue;
      }
      canvas.drawCircle(p, 1.6, paint);
      if (labels) _label(canvas, s.name, p + const Offset(5, -5), 10, 0.55);
    }
  }

  void _trail(final Canvas canvas, final Size size) {
    if (map.trail.length < 2) return;
    final n = map.trail.length;
    for (var i = 1; i < n; i++) {
      final a = view.toScreen(map.trail[i - 1].x, map.trail[i - 1].z, size);
      final b = view.toScreen(map.trail[i].x, map.trail[i].z, size);
      // The route fades towards the past.
      canvas.drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = 1.5
          ..color = accent.withValues(alpha: 0.2 + 0.7 * i / n),
      );
    }
  }

  /// The rest of the plotted route: dashes from stop to stop, a dot at each
  /// stop where fuel can be scooped.
  void _route(final Canvas canvas, final Size size) {
    if (route.isEmpty || route.arrived) return;
    final stops = [
      if (route.position >= 0) route.stops[route.position],
      ...route.ahead,
    ].where((s) => s.hasPosition).toList();
    final line = Paint()
      ..strokeWidth = 1.5
      ..color = Colors.white.withValues(alpha: 0.75);
    for (var i = 1; i < stops.length; i++) {
      final a = view.toScreen(stops[i - 1].x!, stops[i - 1].z!, size);
      final b = view.toScreen(stops[i].x!, stops[i].z!, size);
      final length = (b - a).distance;
      if (length < 1) continue;
      final step = (b - a) / length;
      for (var d = 0.0; d < length; d += 8) {
        canvas.drawLine(a + step * d, a + step * math.min(d + 4, length), line);
      }
    }
    for (final s in stops.skip(1)) {
      final p = view.toScreen(s.x!, s.z!, size);
      if (!_onScreen(p, size)) continue;
      canvas.drawCircle(
        p,
        s == stops.last ? 4 : 2,
        Paint()
          ..color = s.scoopable
              ? Colors.lightGreenAccent.withValues(alpha: 0.9)
              : Colors.white.withValues(alpha: 0.9),
      );
    }
  }

  void _landmarks(final Canvas canvas, final Size size) {
    for (final s in galaxyLandmarks) {
      final p = view.toScreen(s.x, s.z, size);
      if (!_onScreen(p, size)) continue;
      canvas.drawCircle(
        p,
        4,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white.withValues(alpha: 0.8),
      );
      _label(canvas, s.name, p + const Offset(8, -6), 11, 0.85);
    }
  }

  void _current(final Canvas canvas, final Size size) {
    final c = map.current;
    if (c == null) return;
    final p = view.toScreen(c.x, c.z, size);
    canvas.drawCircle(p, 9, Paint()..color = accent.withValues(alpha: 0.25));
    canvas.drawCircle(p, 4.5, Paint()..color = accent);
    canvas.drawCircle(
      p,
      9,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = accent,
    );
    if (view.pixelsPerLy >= 0.05) {
      _label(canvas, c.name, p + const Offset(12, 4), 12, 1, color: accent);
    }
  }

  bool _onScreen(final Offset p, final Size size) =>
      p.dx >= -10 &&
      p.dy >= -10 &&
      p.dx <= size.width + 10 &&
      p.dy <= size.height + 10;

  void _label(
    final Canvas canvas,
    final String text,
    final Offset at,
    final double fontSize,
    final double alpha, {
    final Color? color,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: (color ?? Colors.white).withValues(alpha: alpha),
          fontSize: fontSize,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter.paint(canvas, at);
  }

  @override
  bool shouldRepaint(final GalaxyPainter old) =>
      old.map != map ||
      old.route != route ||
      old.view.centerX != view.centerX ||
      old.view.centerZ != view.centerZ ||
      old.view.pixelsPerLy != view.pixelsPerLy ||
      old.selected != selected ||
      old.accent != accent ||
      old.showNearby != showNearby ||
      old.jumpRange != jumpRange;
}
