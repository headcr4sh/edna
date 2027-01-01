import 'dart:async';
import 'dart:math' as math;

import 'package:edna/colonisation/construction_points.dart';
import 'package:edna/colonisation/colonisation_commands.dart';
import 'package:edna/colonisation/colony_stats.dart';
import 'package:edna/colonisation/colony_planner.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/economy_weights.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/colonisation/facility_editor.dart';
import 'package:edna/colonisation/facility_warnings.dart';
import 'package:edna/colonisation/site_details.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/exploration/bio_signal_details.dart';
import 'package:edna/galaxy_map/bookmarks.dart' show BookmarkKind;
import 'package:edna/status/bookmarks_page.dart'
    show BookmarkButton, BookmarkTarget;
import 'package:edna/exploration/survey_system_signal.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/body_value.dart';
import 'package:edna/system_map/pulsar.dart';
import 'package:edna/system_map/surface_details.dart';
import 'package:edna/system_map/surface_position.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/detail_facts.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:edna/widgets/focus_visible.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart'
    show kDoubleTapTimeout, kDoubleTapTouchSlop;
import 'package:flutter/services.dart'
    show BrowserContextMenu, Clipboard, ClipboardData, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

final _gasGiantClass = RegExp(
  r'^(?:Sudarsky class|Class) (I{1,3}|IV|V) gas giant$',
);

/// Show the same planet class before and after a scan replaces EDSM data.
/// Keep the journal's PlanetClass intact for classification and prediction.
String bodyTypeLabel(String type) {
  final gasClass = _gasGiantClass.firstMatch(type)?[1];
  if (gasClass != null) {
    return tr('Class {class} gas giant', {'class': gasClass});
  }
  return switch (type.toLowerCase()) {
    'earthlike body' || 'earth-like world' => tr('Earth-like world'),
    'high metal content body' ||
    'high metal content world' => tr('High metal content world'),
    'metal rich body' || 'metal-rich body' => tr('Metal-rich body'),
    'rocky ice body' || 'rocky ice world' => tr('Rocky ice world'),
    'rocky body' => tr('Rocky body'),
    'icy body' => tr('Icy body'),
    'water giant' => tr('Water giant'),
    'helium gas giant' => tr('Helium gas giant'),
    'helium rich gas giant' ||
    'helium-rich gas giant' => tr('Helium-rich gas giant'),
    'gas giant with ammonia based life' ||
    'gas giant with ammonia-based life' => tr(
      'Gas giant with ammonia-based life',
    ),
    'gas giant with water based life' ||
    'gas giant with water-based life' => tr('Gas giant with water-based life'),
    _ => tr(type),
  };
}

/// Live sightings only give the label. The owner's journal can also locate it.
typedef MapCarrier = ({
  SystemSignalKind kind,
  String name,
  String? callsign,
  int? marketId,
  int? parentId,
});

typedef BodySelection = ({
  SystemBody body,
  BodyRing? ring,
  String name,
  SurveyBody? survey,
});

/// Each request opens the details once, even for the same body.
final class BodyRequest {
  const BodyRequest(this.name, {this.bodyId, this.marketId, this.position});
  final ({double latitude, double longitude})? position;
  final String? name;
  final int? bodyId, marketId;
}

typedef _BodyTap = ({Object source, TapUpDetails up});

typedef _Hover = ({Object source, SystemBody body});

Future<void> _copyName(String name) =>
    Clipboard.setData(ClipboardData(text: name));

class MapCopyButton extends StatelessWidget {
  const MapCopyButton(this.system, {super.key});

  final String system;

  @override
  Widget build(BuildContext context) {
    final body = BodyDetailsOverlay.selectionOf(context)?.body;
    return IconButton(
      tooltip: tr('Copy name'),
      icon: const Icon(Icons.copy),
      onPressed: () => _copyName(body?.name ?? system),
    );
  }
}

/// Only rebuild the affected tiles and rows when crossing a busy system.
class _SelectionScope extends InheritedModel<Object> {
  const _SelectionScope(this.selection, this.hover, {required super.child});

  final BodySelection? selection;
  final _Hover? hover;

  static _SelectionScope? of(BuildContext context, [SystemBody? body]) {
    // Flutter retains dependencies for the lifetime of a tile. Register
    // stable keys so rescans don't keep old body snapshots alive.
    if (body?.id case final id?) {
      InheritedModel.inheritFrom<_SelectionScope>(context, aspect: id);
    }
    return InheritedModel.inheritFrom<_SelectionScope>(
      context,
      aspect: body?.name,
    );
  }

  @override
  bool updateShouldNotify(_SelectionScope oldWidget) =>
      selection != oldWidget.selection || hover != oldWidget.hover;

  @override
  bool updateShouldNotifyDependent(
    _SelectionScope oldWidget,
    Set<Object> dependencies,
  ) {
    bool matches(SystemBody? body) =>
        body != null &&
        (dependencies.contains(body.id) || dependencies.contains(body.name));
    return matches(selection?.body) ||
        matches(oldWidget.selection?.body) ||
        matches(hover?.body) ||
        matches(oldWidget.hover?.body);
  }
}

/// A mouse exit or disposal must not clear a newer hover from another view.
mixin BodyHoverSource<T extends StatefulWidget> on State<T> {
  _BodyDetailsOverlayState? _host;
  SystemBody? _lastHover;

  void hoverBody(SystemBody? body) {
    if (body == _lastHover) return;
    _lastHover = body;
    _host ??= context.findAncestorStateOfType<_BodyDetailsOverlayState>();
    _host?._hover(this, body);
  }

  /// Update after painting if a moving orbit crossed a stationary pointer.
  void syncBodyHover(SystemBody? body) {
    if (body == _lastHover) return;
    final previous = _lastHover;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _lastHover == previous) hoverBody(body);
    });
  }

  @override
  void dispose() {
    // MouseRegion does not send an exit when a hovered row disappears.
    final host = _host;
    if (host != null && _lastHover != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (host.mounted) host._hover(this, null);
      });
    }
    super.dispose();
  }
}

/// A single details panel above the map, its controls and the survey lists.
class BodyDetailsOverlay extends StatefulWidget {
  const BodyDetailsOverlay({
    super.key,
    required this.builder,
    required this.orrery,
    required this.onFocus,
    required this.map,
    required this.surveyBodies,
    this.carriers = const [],
    this.sites = const [],
    this.colonising = false,
    this.showSurveyProgress = false,
    this.manageColony = false,
    this.editClassification = false,
    this.request,
  });

  final List<MapCarrier> carriers;
  final List<ConstructionDepot> sites;
  final bool colonising;
  final bool showSurveyProgress;
  final bool manageColony;
  final bool editClassification;
  static const panelWidth = 440.0;
  static Duration slideDuration(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 220);
  final Widget Function(
    Widget panel,
    bool showing,
    SystemStation? selected,
    ValueChanged<SystemStation> selectStation,
    int? selectedSite,
    ValueChanged<ConstructionDepot> selectSite,
    MapCarrier? selectedCarrier,
    ValueChanged<MapCarrier> selectCarrier,
  )
  builder;
  final bool orrery;
  final void Function(
    SystemBody body,
    BodyRing? belt, {
    int? facilityId,
    SurfaceSpot? spot,
  })
  onFocus;
  final SystemMap map;
  final Iterable<SurveyBody> surveyBodies;

  /// A body or facility to open as soon as the map knows it.
  final BodyRequest? request;

  /// Both views and the survey lists share one selection.
  static BodySelection? selectionOf(BuildContext context, [SystemBody? body]) =>
      _SelectionScope.of(context, body)?.selection;

  /// Follow direct body interactions, without treating a ring or a related
  /// facility's highlight as a selection of the planet.
  static bool isBodyActive(BuildContext context, int id) {
    final scope = InheritedModel.inheritFrom<_SelectionScope>(
      context,
      aspect: id,
    );
    final selection = scope?.selection;
    return scope?.hover?.body.id == id ||
        selection != null && selection.ring == null && selection.body.id == id;
  }

  static SystemBody? hoverFromOthers(BuildContext context, Object source) {
    final hover = _SelectionScope.of(context)?.hover;
    return hover?.source == source ? null : hover?.body;
  }

  static void openStation(BuildContext context, int marketId) {
    final state = context.findAncestorStateOfType<_BodyDetailsOverlayState>();
    if (state == null) return;
    final station = state.widget.map.stations
        .where((s) => s.marketId == marketId)
        .firstOrNull;
    if (station != null) {
      state._commit(null, station: station);
    } else {
      final site = state.widget.sites
          .where((s) => s.marketId == marketId)
          .firstOrNull;
      if (site != null) state._commit(null, site: site);
    }
  }

  static void close(BuildContext context) =>
      context.findAncestorStateOfType<_BodyDetailsOverlayState>()?._close();

  /// The Orrery already recognises double clicks through GalaxyNavigation.
  static void preview(
    BuildContext context,
    SystemBody body,
    BodyRing? ring, {
    SurfaceSpot? spot,
  }) => context.findAncestorStateOfType<_BodyDetailsOverlayState>()?._preview((
    body: body,
    ring: ring,
    name: body.name,
    survey: null,
  ), spot: spot);

  static SurfaceSpot? selectedSpot(BuildContext context) =>
      context.findAncestorStateOfType<_BodyDetailsOverlayState>()?._spot;

  static void setTime(BuildContext context, DateTime time) {
    final state = context.findAncestorStateOfType<_BodyDetailsOverlayState>();
    if (state != null &&
        state._clock.value.millisecondsSinceEpoch ~/ 1000 !=
            time.millisecondsSinceEpoch ~/ 1000) {
      state._clock.value = time;
    }
  }

  static void selectSpot(BuildContext context, SurfaceSpot spot) => context
      .findAncestorStateOfType<_BodyDetailsOverlayState>()
      ?._selectSpot(spot);

  static Future<void> showBodyMenu(
    BuildContext context,
    Offset point,
    BodySelection target,
    VoidCallback? focus,
  ) async => await context
      .findAncestorStateOfType<_BodyDetailsOverlayState>()
      ?._menu(point, body: target, focus: focus);

  static void showSpotMenu(
    BuildContext context,
    Offset point,
    SurfaceSpot spot,
  ) => context.findAncestorStateOfType<_BodyDetailsOverlayState>()?._menu(
    point,
    spot: spot,
  );

  static void cancelPreview(BuildContext context) => context
      .findAncestorStateOfType<_BodyDetailsOverlayState>()
      ?._cancelPreview();

  @override
  State<BodyDetailsOverlay> createState() => _BodyDetailsOverlayState();
}

({IconData icon, String label, VoidCallback run})? _pauseAction(
  ColonyPlannerState? planner,
  SystemStation? station,
  ConstructionDepot? site,
) {
  final bool paused;
  final VoidCallback run;
  if (site != null && site.active) {
    paused = site.paused;
    run = () => ColonisationCommands.instance.run(ColonisationOp.setEnabled, {
      'marketId': site.marketId,
      'enabled': paused,
    });
  } else if (planner != null && station != null && station.planId != null) {
    paused = station.paused;
    run = () => planner.togglePause(station);
  } else {
    return null;
  }
  return (
    icon: paused ? Icons.play_arrow : Icons.pause,
    label: paused ? tr('Resume') : tr('Pause'),
    run: run,
  );
}

class FacilityContextMenu extends StatelessWidget {
  const FacilityContextMenu({
    super.key,
    required this.station,
    required this.site,
    this.carrier,
    required this.child,
  }) : assert(
         station != null
             ? site == null && carrier == null
             : (site == null) != (carrier == null),
       );
  final MapCarrier? carrier;
  final SystemStation? station;
  final ConstructionDepot? site;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    void open(Offset point) => context
        .findAncestorStateOfType<_BodyDetailsOverlayState>()
        ?._menu(point, station: station, site: site, carrier: carrier);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (event) => open(event.globalPosition),
      onLongPressStart: (event) => open(event.globalPosition),
      child: child,
    );
  }
}

class _BodyDetailsOverlayState extends State<BodyDetailsOverlay> {
  BodySelection? _selection;
  SurfaceSpot? _spot;
  final _clock = ValueNotifier(DateTime.now().toUtc());

  void _selectSpot(SurfaceSpot spot) => _commit((
    body: spot.body,
    name: spot.body.name,
    ring: null,
    survey: null,
  ), spot: spot);

  List<BookmarkTarget> _spotTargets(SurfaceSpot spot) => [
    if (widget.map.addressKey case final address?)
      (
        kind: BookmarkKind.surface,
        label: '${spot.body.name} ${spot.coordinates}',
        params: {
          'systemAddress': address,
          'systemName': widget.map.name,
          'body': spot.body.name,
          'bodyId': ?spot.body.id,
          'lat': spot.latitude,
          'lon': spot.longitude,
          if (spot.body.physicalRadiusKm case final km?) 'radius': km * 1000,
        },
      ),
  ];
  SystemStation? _station;
  ConstructionDepot? _site;
  MapCarrier? _carrier, _candidateCarrier;
  bool get _showing =>
      _carrier != null ||
      _selection != null ||
      _station != null ||
      _site != null;
  BodySelection? _candidate;
  int? _firstFacility;
  SystemStation? _candidateStation;
  ConstructionDepot? _candidateSite;
  Timer? _confirmation;
  _BodyTap? _firstTap;
  late BodyRequest? _pending = widget.request;

  final _hovered = ValueNotifier<_Hover?>(null);

  void _hover(Object source, SystemBody? body) {
    if (body == null && _hovered.value?.source != source) return;
    _hovered.value = body == null ? null : (source: source, body: body);
  }

  final _restoreMenu = kIsWeb && BrowserContextMenu.enabled;

  @override
  void initState() {
    super.initState();
    if (_restoreMenu) BrowserContextMenu.disableContextMenu();
    _openRequested();
  }

  void _openRequested() {
    final request = _pending;
    if (request == null) return;
    if (request.marketId case final id?) {
      final station = widget.map.stations
          .where((s) => s.marketId == id)
          .firstOrNull;
      final site = station == null
          ? widget.sites.where((s) => s.marketId == id).firstOrNull
          : null;
      if (station == null && site == null) return;
      _pending = null;
      _clearPreview();
      _spot = null;
      _selection = null;
      _carrier = null;
      _station = station;
      _site = site;
      return;
    }
    for (final body in widget.map.bodies) {
      final ring = body.rings.where((r) => r.name == request.name).firstOrNull;
      final matches = request.bodyId != null
          ? body.id == request.bodyId
          : ring != null || body.name == request.name;
      if (!matches) continue;
      final name = ring?.name ?? body.name;
      _pending = null;
      _clearPreview();
      _station = null;
      _carrier = null;
      _site = null;
      _spot = null;
      if (request.position case final point? when body.landable == true) {
        final spot = (
          body: body,
          latitude: point.latitude,
          longitude: point.longitude,
        );
        _spot = spot;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _spot == spot) widget.onFocus(body, null, spot: spot);
        });
      }
      _selection = (body: body, ring: ring, name: name, survey: null);
      return;
    }
  }

  @override
  void dispose() {
    _confirmation?.cancel();
    if (_restoreMenu) BrowserContextMenu.enableContextMenu();
    _clock.dispose();
    _hovered.dispose();
    super.dispose();
  }

  void _focusBody(BodySelection target) {
    _cancelPreview();
    widget.onFocus(
      target.body,
      target.ring?.isBelt == true ? target.ring : null,
    );
  }

  void _click(BodySelection target, {required bool toggle, _BodyTap? tap}) {
    final deselect =
        toggle &&
        _selection?.ring == null &&
        _selection?.body.sameBody(target.body) == true;
    final next = deselect ? null : target;
    if (tap == null || !widget.map.bodies.any(target.body.sameBody)) {
      // Keyboard activation and signals without a map position are immediate.
      _commit(next);
      return;
    }
    final first = _firstTap;
    if (first != null &&
        first.source == tap.source &&
        first.up.kind == tap.up.kind &&
        (first.up.globalPosition - tap.up.globalPosition).distance <=
            kDoubleTapTouchSlop) {
      _focusBody(target);
      return;
    }
    _preview(next, tap: tap);
  }

  // Only the highlight follows the first release. Keep the existing details
  // until the click is confirmed, even when toggling off an active row.
  void _preview(
    BodySelection? next, {
    _BodyTap? tap,
    SurfaceSpot? spot,
    int? facilityId,
    SystemStation? station,
    ConstructionDepot? site,
    MapCarrier? carrier,
  }) {
    _clearPreview();
    setState(() {
      _candidate = next;
      _firstTap = tap;
      _firstFacility = facilityId;
      _candidateStation = station;
      _candidateSite = site;
      _candidateCarrier = carrier;
      _confirmation = Timer(
        kDoubleTapTimeout,
        () => _commit(
          _candidate,
          spot: spot,
          station: _candidateStation,
          site: _candidateSite,
          carrier: _candidateCarrier,
        ),
      );
    });
  }

  void _clearPreview() {
    _confirmation?.cancel();
    _confirmation = null;
    _candidate = null;
    _firstTap = null;
    _firstFacility = null;
    _candidateStation = null;
    _candidateSite = null;
    _candidateCarrier = null;
  }

  void _cancelPreview() {
    if (_confirmation != null) setState(_clearPreview);
  }

  VoidCallback? _facilityFocus(
    SystemStation? station,
    ConstructionDepot? site,
    MapCarrier? carrier,
  ) {
    final parentId = station?.parentId ?? site?.parentId ?? carrier?.parentId;
    if (parentId == null ||
        (site != null && site.surface && !site.hasCoordinates) ||
        (station != null && station.surface && !station.hasCoordinates)) {
      return null;
    }
    final parent = widget.map.bodies.where((b) => b.id == parentId).firstOrNull;
    if (parent == null) return null;
    return () {
      _cancelPreview();
      widget.onFocus(
        parent,
        null,
        facilityId: station?.marketId ?? site?.marketId ?? carrier!.marketId,
      );
    };
  }

  void _selectFacility(
    int? id, {
    MapCarrier? carrier,
    SystemStation? station,
    ConstructionDepot? site,
  }) {
    final focus = _facilityFocus(station, site, carrier);
    final nextCarrier = _carrier == carrier ? null : carrier;
    final nextStation = _station?.marketId == id ? null : station;
    final nextSite = _site?.marketId == id ? null : site;
    if (focus == null) {
      _commit(null, station: nextStation, site: nextSite, carrier: nextCarrier);
    } else if (_firstFacility == id) {
      focus();
    } else {
      _preview(
        null,
        facilityId: id,
        station: nextStation,
        site: nextSite,
        carrier: nextCarrier,
      );
    }
  }

  void _commit(
    BodySelection? next, {
    SurfaceSpot? spot,
    SystemStation? station,
    ConstructionDepot? site,
    MapCarrier? carrier,
  }) {
    setState(() {
      _carrier = carrier;
      _clearPreview();
      _pending = null;
      _spot = spot;
      _selection = next;
      _station = station;
      _site = site;
    });
  }

  void _close() {
    if (_showing || _confirmation != null) _commit(null);
  }

  @override
  void didUpdateWidget(BodyDetailsOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.map;
    final map = widget.map;
    if (oldWidget.request != widget.request) _pending = widget.request;
    if (old.name != map.name ||
        old.addressKey != null &&
            map.addressKey != null &&
            old.addressKey != map.addressKey) {
      _spot = null;
      _selection = null;
      _station = null;
      _carrier = null;
      _site = null;
      _clearPreview();
      _hovered.value = null;
      _openRequested();
      return;
    }
    if (oldWidget.orrery != widget.orrery) {
      _clearPreview();
      if (!widget.orrery) _spot = null;
    }
    if (_carrier != null && !widget.carriers.contains(_carrier)) {
      _carrier = null;
    }
    if (_candidateCarrier != null &&
        !widget.carriers.contains(_candidateCarrier)) {
      _clearPreview();
    }
    if (_site case final site?) {
      _site = widget.sites
          .where((s) => s.marketId == site.marketId)
          .firstOrNull;
    }
    if (_station case final selected?) {
      _station = map.stations
          .where((s) => s.marketId == selected.marketId)
          .firstOrNull;
    }
    if (_candidateStation case final candidate?) {
      _candidateStation = map.stations
          .where((s) => s.marketId == candidate.marketId)
          .firstOrNull;
      if (_candidateStation == null) _clearPreview();
    }
    if (_candidateSite case final candidate?) {
      _candidateSite = widget.sites
          .where((s) => s.marketId == candidate.marketId)
          .firstOrNull;
      if (_candidateSite == null) _clearPreview();
    }
    if (_selection case final selected?) {
      _selection = _refresh(selected, old);
      if (_spot case final spot?) {
        final body = _selection?.body;
        _spot = body?.landable == true
            ? (body: body!, latitude: spot.latitude, longitude: spot.longitude)
            : null;
      }
    }
    if (_candidate case final candidate?) {
      _candidate = _refresh(candidate, old);
      if (_candidate == null) _clearPreview();
    }
    _openRequested();
  }

  BodySelection? _refresh(BodySelection selected, SystemMap old) {
    // A rescan replaces body and ring objects. Keep the selection on the
    // same physical band even if the order of the rings changes.
    final body = widget.map.bodies.where(selected.body.sameBody).firstOrNull;
    if (body == null) {
      // A parent referenced by its children can still be awaiting a scan.
      return old.bodies.any(selected.body.sameBody) ? null : selected;
    }
    final ring = selected.ring == null
        ? null
        : body.rings.where((r) => r.name == selected.ring!.name).firstOrNull;
    if (ring == null && selected.ring != null) return null;
    return (
      body: body,
      ring: ring,
      name: body.name.isNotEmpty && body.name != selected.body.name
          ? body.name
          : selected.name,
      survey: selected.survey,
    );
  }

  List<BookmarkTarget> _facilityBookmarks(
    SystemStation? station,
    ConstructionDepot? site,
  ) {
    if (station?.planId != null) return const [];
    final kind = station == null
        ? BookmarkKind.constructionSite
        : station.group == StationGroup.settlements
        ? BookmarkKind.settlement
        : BookmarkKind.station;
    final marketId = station?.marketId ?? site!.marketId;
    final name = station?.name ?? site!.siteName ?? tr(site!.siteType);
    final map = widget.map;
    final address = map.addressKey;
    if (address == null) return const [];
    return [
      (
        kind: kind,
        label: name,
        params: {
          'systemAddress': address,
          'systemName': map.name,
          'station': name,
          'marketId': marketId,
        },
      ),
    ];
  }

  Future<void> _menu(
    Offset point, {
    SystemStation? station,
    ConstructionDepot? site,
    BodySelection? body,
    SurfaceSpot? spot,
    MapCarrier? carrier,
    VoidCallback? focus,
  }) async {
    final map = widget.map;
    final facility = station != null || site != null;
    if (facility || carrier != null) {
      focus = _facilityFocus(station, site, carrier);
    }
    _cancelPreview();
    RawTooltip.dismissAllToolTips();
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final bookmark = BookmarkButton(
      targets: switch ((body, spot)) {
        (final target?, _) => _bodyActions(target).bookmarks.take(1).toList(),
        (_, final position?) => _spotTargets(position),
        _ => facility ? _facilityBookmarks(station, site) : const [],
      },
    ).action(context);
    PopupMenuItem<VoidCallback> item(
      IconData icon,
      String label,
      VoidCallback run, {
      Color? color,
    }) => PopupMenuItem(
      value: run,
      child: Row(
        spacing: 12,
        children: [
          Icon(icon, color: color, size: 20),
          Flexible(
            child: Text(label, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
    final name =
        body?.body.name ??
        station?.name ??
        site?.siteName ??
        (carrier != null && carrier.name.isNotEmpty
            ? carrier.name
            : carrier?.callsign);
    final planner = ColonyPlanner.of(context);
    final marketId = station?.marketId ?? site?.marketId;
    final demolition =
        planner?.projection.demolitions.contains(marketId) == true;
    final items = <PopupMenuEntry<VoidCallback>>[
      if (focus != null)
        item(Icons.center_focus_strong, tr('Focus in Orrery'), focus),
      if (spot != null)
        item(
          Icons.copy,
          tr('Copy coordinates'),
          () => _copyName(spot.coordinates),
        ),
      if (carrier != null)
        item(Icons.info_outline, tr('Details'), () {
          if (widget.carriers.contains(carrier)) {
            _commit(null, carrier: carrier);
          }
        }),
      if (name != null && name.isNotEmpty)
        item(Icons.copy, tr('Copy name'), () => _copyName(name)),
      if (_pauseAction(planner, station, site) case final action?)
        item(action.icon, action.label, action.run),
      if (bookmark.run case final run?)
        item(bookmark.icon, bookmark.label, run),
      if (planner != null && body != null && body.ring == null)
        for (final (icon, label, action) in planner.actions(body.body))
          item(icon, label, action),
      if (station != null && station.planId != null) ...[
        if (planner != null) ...[
          item(Icons.edit, tr('Edit'), () => planner.edit(station)),
          item(
            Icons.delete_outline,
            tr('Delete'),
            () => planner.delete(station),
            color: EdnaTheme.danger,
          ),
        ],
      ] else if (facility) ...[
        item(
          Icons.tune,
          tr('Edit'),
          () => FacilityEditButton(
            bodies: map.bodies,
            stations: planner?.projection.actual.stations ?? map.stations,
            station: station,
            site: site,
            manageColony: widget.manageColony,
            editClassification: station != null && widget.editClassification,
          ).edit(context),
        ),
        if (station != null)
          item(
            Icons.edit,
            tr('Rename'),
            () => _editStation(context, station, delete: false),
          ),
        if (planner != null &&
            marketId != null &&
            station?.primaryPort != true &&
            site?.primaryPort != true &&
            (station != null || site?.active == true || demolition))
          item(
            demolition ? Icons.undo : Icons.close,
            demolition ? tr('Cancel demolition') : tr('Plan demolition'),
            () => planner.setDemolition(marketId, !demolition),
          ),
        item(
          Icons.delete_outline,
          tr('Delete'),
          () => station == null
              ? SiteDetails.remove(context, site!)
              : _editStation(context, station, delete: true),
          color: EdnaTheme.danger,
        ),
      ],
    ];
    if (items.isEmpty) return;
    final action = await showMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(point) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: items,
    );
    if (mounted &&
        (widget.map.addressKey ?? widget.map.name) ==
            (map.addressKey ?? map.name)) {
      action?.call();
    }
  }

  Widget? _details() {
    final projection = ColonyPlanner.of(context)?.projection;
    final model = projection?.calculated ?? widget.map;
    final actual = projection?.actual.stations ?? widget.map.stations;
    if (_carrier case final carrier?) {
      return _BodyCard(
        name: carrier.name.isEmpty
            ? carrier.callsign ?? tr(carrier.kind.label)
            : carrier.name,
        carrier: carrier,
        onClose: _close,
      );
    }
    if (_site case final site?) {
      final name = site.siteName ?? tr(site.siteType);
      return _BodyCard(
        bookmarks: _facilityBookmarks(null, site),
        weights:
            widget.manageColony &&
                site.plan.type != null &&
                projection?.excludes(site.marketId) != true
            ? EconomyWeights.forSite(model, site, widget.surveyBodies)
            : null,
        manageColony: widget.manageColony,
        bodies: widget.map.bodies,
        name: name,
        warnings: siteWarnings(site, manageColony: widget.manageColony),
        site: site,
        onClose: _close,
      );
    }
    if (_station case final station?) {
      final parent = station.parentId == null
          ? null
          : widget.map.bodies
                .where((b) => b.id == station.parentId && canParentFacility(b))
                .firstOrNull;
      final parentName = parent?.name ?? station.parentName;
      return _BodyCard(
        manageColony: widget.manageColony,
        bodies: widget.map.bodies,
        editClassification: widget.editClassification,
        name: station.name,
        weights:
            !widget.colonising || projection?.excludes(station.marketId) == true
            ? null
            : station.planId != null
            ? EconomyWeights.forPlan(model, station, widget.surveyBodies)
            : EconomyWeights(model, station, widget.surveyBodies),
        bookmarks: _facilityBookmarks(station, null),
        warnings: station.planId != null
            ? const []
            : stationWarnings(
                station,
                actual,
                manageColony: widget.manageColony,
              ),
        station: station,
        stations: actual,
        parentName: parentName == null
            ? null
            : parentBodyLabel(parentName, widget.map.name),
        onClose: _close,
      );
    }
    final selection = _selection;
    if (selection == null) return null;
    final actions = _bodyActions(selection);
    final spot = _spot;
    return _BodyCard(
      body: selection.body,
      surfaceDetails: spot == null
          ? null
          : SurfaceDetails(spot: spot, map: widget.map, clock: _clock),
      reserveLevel: widget.map.reserveLevel,
      ring: selection.ring,
      name: selection.ring?.name ?? selection.name,
      survey: actions.survey,
      showSurveyProgress: widget.showSurveyProgress,
      onClose: _close,
      onDelete: actions.onDelete,
      bookmarks: actions.bookmarks,
    );
  }

  ({SurveyBody? survey, VoidCallback? onDelete, List<BookmarkTarget> bookmarks})
  _bodyActions(BodySelection selection) {
    final (:body, :ring, :name, :survey) = selection;
    final live = widget.surveyBodies
        .where(
          (s) => body.id == null || s.id < 0
              ? s.name == body.name
              : s.id == body.id,
        )
        .firstOrNull;
    final address = widget.map.addressKey;
    final shown = ring?.name ?? name;
    BookmarkTarget target(
      final BookmarkKind kind,
      final String label, [
      final String? detail,
    ]) => (
      kind: kind,
      label: label,
      params: {
        'systemAddress': address,
        'systemName': widget.map.name,
        'body': shown,
        'bodyId': ?(ring == null ? body.id : null),
        'detail': ?detail,
      },
    );
    return (
      onDelete: ring == null && body.edsmOnly && body.edsmOnlyId != null
          ? () => _deleteBody(context, widget.map, body)
          : null,
      survey: live ?? survey,
      bookmarks: address == null
          ? const []
          : [
              target(
                ring == null ? BookmarkKind.body : BookmarkKind.ring,
                shown,
              ),
              if (ring == null)
                for (final genus
                    in (live ?? survey)?.genuses ?? const <SurveyGenus>[])
                  target(
                    BookmarkKind.organic,
                    '${genus.identifiedName ?? genus.name} · $shown',
                    genus.identifiedName ?? genus.name,
                  ),
            ],
    );
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      if (_showing || _confirmation != null)
        const SingleActivator(LogicalKeyboardKey.escape): _close,
    },
    child: ValueListenableBuilder(
      valueListenable: _hovered,
      builder: (context, hover, child) => _SelectionScope(
        _confirmation == null ? _selection : _candidate,
        hover,
        child: child!,
      ),
      child: widget.builder(
        IgnorePointer(
          ignoring: !_showing,
          child: AnimatedSwitcher(
            key: ValueKey((widget.map.name, widget.map.addressKey)),
            duration: BodyDetailsOverlay.slideDuration(context),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeOutCubic,
            transitionBuilder: _slide,
            child: _details(),
          ),
        ),
        _showing,
        _confirmation == null ? _station : _candidateStation,
        (s) => _selectFacility(s.marketId, station: s),
        (_confirmation == null ? _site : _candidateSite)?.marketId,
        (s) => _selectFacility(s.marketId, site: s),
        _confirmation == null ? _carrier : _candidateCarrier,
        (c) => _selectFacility(c.marketId, carrier: c),
      ),
    ),
  );

  Widget _slide(Widget child, Animation<double> animation) => ClipRect(
    child: SlideTransition(
      position: Tween(
        begin: const Offset(1, 0),
        end: Offset.zero,
      ).animate(animation),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: SizedBox(width: BodyDetailsOverlay.panelWidth, child: child),
      ),
    ),
  );
}

/// Opens the body's details by tap or keyboard activation.
class BodyDetails extends StatefulWidget {
  const BodyDetails({
    super.key,
    required this.body,
    required this.name,
    this.survey,
    this.focusOnDoubleTap = false,
    this.highlight,
    this.relatedHighlight,
    this.toggle = false,
    this.belt,
    this.ringAt,
    required this.child,
  });

  final SystemBody body;
  final String name;
  final SurveyBody? survey;
  final bool focusOnDoubleTap;
  final Widget Function(Color color)? highlight;
  final Color? relatedHighlight;
  final bool toggle;

  /// A belt has its own tile, but its measurements belong to the host body.
  final BodyRing? belt;
  final BodyRing? Function(Offset)? ringAt;
  final Widget child;

  @override
  State<BodyDetails> createState() => _BodyDetailsState();
}

class _BodyDetailsState extends State<BodyDetails> with BodyHoverSource {
  TapUpDetails? _release;
  bool _overBelt = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    FocusVisible.watch();
  }

  @override
  Widget build(final BuildContext context) {
    final scope = _SelectionScope.of(context, widget.body);
    final selection = scope?.selection;
    final selected =
        selection != null &&
        selection.ring?.name == widget.belt?.name &&
        selection.body.sameBody(widget.body);
    final hovered = widget.belt != null
        ? _overBelt
        : scope?.hover?.body.sameBody(widget.body) == true;
    final indicator = widget.highlight;
    final color = selected
        ? EdnaTheme.orange
        : hovered
        ? Colors.white
        : widget.relatedHighlight;
    BodySelection target(Offset? position) => (
      body: widget.body,
      name: widget.name,
      survey: widget.survey,
      ring:
          widget.belt ??
          (position == null ? null : widget.ringAt?.call(position)),
    );

    void menu(Offset global, Offset local) {
      final host = context.findAncestorStateOfType<_BodyDetailsOverlayState>();
      if (host == null) return;
      final selection = target(local);
      host._menu(
        global,
        body: selection,
        focus:
            widget.focusOnDoubleTap &&
                host.widget.map.bodies.any(widget.body.sameBody)
            ? () => host._focusBody(selection)
            : null,
      );
    }

    void open() {
      final up = _release;
      _release = null;
      context.findAncestorStateOfType<_BodyDetailsOverlayState>()?._click(
        target(up?.localPosition),
        toggle: widget.toggle,
        tap: widget.focusOnDoubleTap && up != null
            ? (source: this, up: up)
            : null,
      );
    }

    return Semantics(
      label: widget.name,
      excludeSemantics: !widget.toggle,
      selected: selected,
      button: true,
      onTap: open,
      child: GestureDetector(
        onSecondaryTapUp: (e) => menu(e.globalPosition, e.localPosition),
        onLongPressStart: (e) => menu(e.globalPosition, e.localPosition),
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          // Let the first tap win the gesture arena immediately. The overlay
          // defers the panel only, and a scroll or drag never reaches onTapUp.
          onTapUp: (up) => _release = up,
          onTap: open,
          onHover: (over) {
            if (widget.belt != null) {
              setState(() => _overBelt = over);
            } else {
              hoverBody(over ? widget.body : null);
            }
          },
          onFocusChange: indicator == null
              ? null
              : (value) => setState(() => _focused = value),
          focusColor: indicator == null ? null : Colors.transparent,
          hoverColor: indicator == null ? null : Colors.transparent,
          highlightColor: indicator == null ? null : Colors.transparent,
          splashFactory: indicator == null ? null : NoSplash.splashFactory,
          child: indicator == null
              ? widget.child
              : Stack(
                  fit: StackFit.passthrough,
                  clipBehavior: Clip.none,
                  children: [
                    widget.child,
                    if (color != null)
                      indicator(color)
                    else if (_focused)
                      ValueListenableBuilder<bool>(
                        valueListenable: FocusVisible.shown,
                        builder: (_, visible, _) => visible
                            ? indicator(Colors.white)
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _BodyCard extends StatefulWidget {
  final Widget? surfaceDetails;
  _BodyCard({
    this.surfaceDetails,
    this.ring,
    this.reserveLevel,
    this.body,
    this.station,
    this.site,
    this.carrier,
    this.parentName,
    this.bodies = const [],
    this.stations = const [],
    this.warnings = const [],
    this.weights,
    this.showSurveyProgress = false,
    this.manageColony = false,
    this.editClassification = false,
    required this.name,
    this.survey,
    required this.onClose,
    this.onDelete,
    this.bookmarks = const [],
  }) : assert([station, body, site, carrier].whereType<Object>().length == 1);

  final SystemBody? body;
  final String? reserveLevel;
  final SystemStation? station;
  final ConstructionDepot? site;
  final MapCarrier? carrier;
  final String? parentName;
  final List<SystemBody> bodies;
  final List<SystemStation> stations;
  final List<String> warnings;
  final EconomyWeights? weights;
  final bool showSurveyProgress;
  final bool manageColony;
  final bool editClassification;
  final String name;
  final SurveyBody? survey;
  final BodyRing? ring;
  final VoidCallback onClose;
  final VoidCallback? onDelete;

  /// What of it can be bookmarked: the body or ring, its species.
  final List<BookmarkTarget> bookmarks;

  @override
  State<_BodyCard> createState() => _BodyCardState();
}

class _BodyCardState extends State<_BodyCard> {
  final _scroll = ScrollController(keepScrollOffset: false);

  Border get _frame {
    final side = EdnaTheme.frameSide(color: EdnaTheme.orange);
    return Border(top: side, left: side, bottom: side);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => Material(
    key: const ValueKey('orbit-body-details'),
    color: EdnaTheme.panelBg,
    shape: _frame,
    elevation: 12,
    clipBehavior: Clip.antiAlias,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.name,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: EdnaTheme.orange,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (_pauseAction(
                    ColonyPlanner.of(context),
                    widget.station,
                    widget.site,
                  )
                  case final action?)
                IconButton(
                  tooltip: action.label,
                  icon: Icon(action.icon),
                  onPressed: action.run,
                ),
              if (widget.bookmarks.isNotEmpty)
                BookmarkButton(
                  key: const ValueKey('body-bookmark'),
                  targets: widget.bookmarks,
                ),
              IconButton(
                tooltip: tr('Close'),
                onPressed: widget.onClose,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        _facts(context),
      ],
    ),
  );

  Widget _facts(BuildContext context) {
    return Flexible(
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: Scrollbar(
          controller: _scroll,
          thumbVisibility: true,
          child: SingleChildScrollView(
            key: ValueKey(widget.name),
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(14, 4, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final warning in widget.warnings)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Icon(
                          Icons.warning_amber,
                          size: 18,
                          color: EdnaTheme.warn,
                        ),
                        Expanded(
                          child: Text(
                            warning,
                            style: TextStyle(color: EdnaTheme.warn),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (widget.carrier case final carrier?)
                  DetailFacts(
                    facts: [
                      (tr('Type'), tr(carrier.kind.label)),
                      if (carrier.callsign case final id?)
                        (
                          carrier.kind == SystemSignalKind.squadronCarrier
                              ? tr('Squadron')
                              : tr('ID'),
                          id,
                        ),
                    ],
                  )
                else if (widget.site case final site?)
                  SiteDetails(
                    site,
                    additionalDetails: [
                      _landingPads(site.small, site.medium, site.large),
                      if (widget.weights?.planned case final planned?)
                        ..._economyFacts(
                          planned,
                          widget.manageColony,
                          widget.weights,
                          future: true,
                        ),
                      ..._stationServices(context, site.services),
                    ],
                    bodies: widget.bodies,
                    manageColony: widget.manageColony,
                  )
                else if (widget.station case final station?)
                  ..._stationFacts(
                    context,
                    station,
                    widget.parentName,
                    widget.bodies,
                    widget.stations,
                    widget.manageColony,
                    widget.editClassification,
                    widget.weights,
                  )
                else if (widget.ring case final ring?) ...[
                  DetailFacts(
                    facts: _ringFacts(ring, reserveLevel: widget.reserveLevel),
                  ),
                  if (ring.isBelt && ring.clusters.isNotEmpty)
                    _beltClusters(context, ring.clusters),
                ] else
                  ..._bodyFacts(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _beltClusters(BuildContext context, List<BeltCluster> clusters) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 3),
          child: Row(
            children: [
              Expanded(
                child: EdnaHeading(
                  tr('Known clusters ({count})', {'count': clusters.length}),
                  level: HeadingLevel.sub,
                ),
              ),
              if (clusters.any((c) => c.distanceLs != null)) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr('Distance from arrival'),
                    style: style,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ],
          ),
        ),
        DetailFacts(
          facts: [
            for (final BeltCluster(:number, :name, :distanceLs) in clusters)
              (
                number == null
                    ? name
                    : tr('Cluster {number}', {'number': number}),
                distanceLs == null
                    ? ''
                    : tr('{ls} ls', {'ls': _number(distanceLs)}),
              ),
          ],
        ),
      ],
    );
  }

  List<(String, String)> _ringFacts(BodyRing ring, {String? reserveLevel}) => [
    if (ring.type case final type?) (tr('Type'), tr(type)),
    if (reserveLevel != null) (tr('Resource reserves'), tr(reserveLevel)),
    if (ring.mapped case final mapped? when widget.showSurveyProgress)
      (tr('Mapping status'), mapped ? tr('Mapped') : tr('Not mapped')),
    if (ring.massMt case final mass?) (tr('Mass'), '${_number(mass)} Mt'),
    if (ring.innerRadiusKm case final radius?)
      (tr('Inner radius'), '${_number(radius)} km'),
    if (ring.outerRadiusKm case final radius?)
      (tr('Outer radius'), '${_number(radius)} km'),
    if (ring.isBelt && ring.hasDimensions)
      (tr('Width'), '${_number(ring.outerRadiusKm! - ring.innerRadiusKm!)} km'),
  ];

  Widget _payout(SystemBody b, SurveyBody? survey) {
    final scan =
        survey?.scanValue ??
        estimateScanValue(b, firstDiscovered: b.wasDiscovered == false);
    final mapping =
        survey?.mapValue ??
        estimateMappingValue(
          b,
          firstMapped: (survey?.wasMapped ?? b.wasMapped) == false,
        );
    return DetailFacts(
      title: tr('Estimated cartographics payout'),
      facts: [
        if (scan != null) (tr('Scan value'), _credits(scan)),
        if (mapping != null && scan != null)
          (tr('Scan + efficient mapping'), _credits(scan + mapping)),
      ],
    );
  }

  List<Widget> _bodyFacts(BuildContext context) {
    final theme = Theme.of(context);
    final b = widget.body!;
    final survey = widget.survey;
    final hasGeology = survey != null && survey.hasGeology;
    final status = [
      if (b.isMainStar) tr('Arrival star'),
      if (b.wasDiscovered == false) tr('First discovered by you'),
      if (b.kind == BodyKind.planet) ...[
        if (survey?.mapped == true) tr('Mapped'),
        if (survey?.wasMapped == false) tr('First to map'),
      ],
    ];
    return [
      if (b.subType case final type?)
        Text(bodyTypeLabel(type), style: theme.textTheme.bodyMedium),
      if (widget.showSurveyProgress && status.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            status.join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(color: EdnaTheme.ok),
          ),
        ),
      ?widget.surfaceDetails,
      if (widget.showSurveyProgress) _payout(b, survey),
      if (survey != null && survey.bio > 0) ...[
        DetailHeading(tr('Biological signals')),
        BioSignalDetails(body: survey, inlineStatus: true),
      ],
      if (survey != null && survey.surfaceSignals.isNotEmpty)
        DetailFacts(
          title: tr('Noteworthy surface signals'),
          facts: [
            for (final signal in survey.surfaceSignals)
              (signal.label, formatNumber(signal.count)),
          ],
        ),
      if (hasGeology)
        DetailFacts(
          title: tr('Geological signals'),
          facts: [
            if (survey.geo > 0)
              (tr('Detected signals'), formatNumber(survey.geo)),
            if (b.volcanism case final value?)
              (tr('Volcanism'), _volcanismLabel(value)),
            if (survey.geologicalFeatures.isNotEmpty)
              (
                tr('Codex logged'),
                survey.geologicalFeatures.values
                    .map((name) => tr(name))
                    .join('\n'),
              ),
            if (survey.possibleGeology(b) case final features
                when features.isNotEmpty)
              (
                tr('Predicted from body data'),
                features.map((feature) => tr(feature.entry.name)).join('\n'),
              ),
          ],
        ),
      DetailFacts(
        title: tr('Physical properties'),
        facts: _physicalFacts(
          b,
          showVolcanism: !hasGeology,
          reserveLevel: widget.reserveLevel,
        ),
      ),
      DetailFacts(title: tr('Orbit and rotation'), facts: _orbitFacts(b)),
      DetailFacts(
        title: tr('Atmospheric composition'),
        facts: _percentages(b.atmosphereComposition),
      ),
      DetailFacts(
        title: tr('Solid composition'),
        facts: _percentages(b.solidComposition),
      ),
      DetailFacts(title: tr('Materials'), facts: _percentages(b.materials)),
      if (b.rings.isNotEmpty) ...[
        DetailHeading(tr('Rings and belts')),
        for (final ring in b.rings) ...[
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(ring.name, style: theme.textTheme.bodyMedium),
          ),
          DetailFacts(facts: _ringFacts(ring)),
        ],
      ],
      if (widget.onDelete case final delete?)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: delete,
              style: TextButton.styleFrom(foregroundColor: EdnaTheme.danger),
              icon: const Icon(Icons.delete_outline),
              label: Text(tr('Delete')),
            ),
          ),
        ),
    ];
  }
}

Future<void> _deleteBody(
  BuildContext context,
  SystemMap map,
  SystemBody body,
) async {
  final linked =
      body.id != null &&
      map.stations.any((station) => station.parentId == body.id);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(tr('Delete body')),
      content: Text(
        [
          tr('Remove {body} from the local EDSM cache?', {'body': body.name}),
          if (linked) tr('Linked stations will need a new parent body.'),
        ].join('\n\n'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(backgroundColor: EdnaTheme.danger),
          child: Text(tr('Delete')),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  try {
    final deleted = await RemoteData.instance.get(DataKind.deleteEdsmBody, {
      'name': map.name,
      'address': ?map.addressKey,
      'edsmId': body.edsmOnlyId,
    });
    if (deleted == true) return;
  } on Object {
    // The server might no longer be reachable.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(tr('Could not delete the body.'))));
  }
}

class _ExpandableFact extends StatefulWidget {
  const _ExpandableFact(
    this.label,
    this.value,
    this.details, {
    this.reported,
    this.wideLabel = false,
    required super.key,
  });
  final bool wideLabel;
  final String? reported;
  final String label, value;
  final List<Widget> details;

  @override
  State<_ExpandableFact> createState() => _ExpandableFactState();
}

class _ExpandableFactState extends State<_ExpandableFact> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    if (widget.details.isEmpty) {
      return DetailRow(widget.label, widget.value, wideLabel: widget.wideLabel);
    }
    return Column(
      children: [
        InkWell(
          onTap: () => setState(() => _open = !_open),
          child: DetailRow(
            widget.label,
            widget.value,
            expanded: _open,
            comparison: widget.reported,
            wideLabel: widget.wideLabel,
          ),
        ),
        if (_open)
          Padding(
            padding: const EdgeInsets.only(left: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: widget.details,
            ),
          ),
      ],
    );
  }
}

class StationContributions extends StatelessWidget {
  const StationContributions(this.station, {super.key, this.future = false});
  final bool future;
  final SystemStation station;

  @override
  Widget build(BuildContext context) {
    final stats = ColonyStats([station]);
    final rows = stats.rows.entries.where((e) => e.value.isNotEmpty);
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DetailHeading(
          future ? tr('Future colony contribution') : tr('Colony contribution'),
        ),
        for (final entry in rows) _contribution(entry.key, entry.value.single),
      ],
    );
  }

  Widget _contribution(ColonyStat stat, Contribution row) {
    final delta = row.amount - row.normalAmount;
    return _ExpandableFact(tr(stat.label), formatDecimal(row.amount / 100), [
      if (delta != 0) ...[
        DetailRow(
          [
            facilityLabel(row.type),
            if (row.subtype.isNotEmpty) facilityLabel(row.subtype),
          ].join(' · '),
          formatDecimal(row.normalAmount / 100),
          secondary: true,
        ),
        DetailRow(
          delta > 0 ? tr('Primary Port bonus') : tr('Primary Port penalty'),
          '${delta > 0 ? '+' : ''}${formatDecimal(delta / 100)}',
          secondary: true,
        ),
      ],
    ], key: ValueKey(stat));
  }
}

Iterable<Widget> stationLinkRows(
  List<EconomyLink> links, {
  bool future = false,
  bool incoming = false,
}) sync* {
  bool? previous;
  for (final link in links) {
    if (previous != link.strong) {
      yield DetailHeading(
        incoming
            ? (link.strong
                  ? tr('Incoming Strong Links')
                  : tr('Incoming Weak Links'))
            : future
            ? (link.strong
                  ? tr('Future Strong Links')
                  : tr('Future Weak Links'))
            : (link.strong
                  ? tr('Outgoing Strong Links')
                  : tr('Outgoing Weak Links')),
      );
      previous = link.strong;
    }
    final peer = incoming ? link.source : link.target;
    final terms = link.terms;
    final economy = link.economy == 'hightech'
        ? 'High Tech'
        : _capitalize(link.economy);
    yield _ExpandableFact(
      '${peer.name} (${tr(economy)})',
      '+${_number(terms.total)}%',
      [
        if (terms.length > 1)
          for (final (index, term) in terms.indexed)
            DetailRow(
              index == 0 ? tr('Base') : bodyTypeLabel(term.reason),
              '${index > 0 && term.points > 0 ? '+' : ''}${_number(term.points)}%',
              secondary: true,
            ),
      ],
      wideLabel: true,
      key: ValueKey((incoming, peer.marketId, link.economy)),
    );
  }
}

(double, _ExpandableFact) _weightRow(
  Key key,
  String label,
  double percent,
  List<EconomyTerm>? terms,
) {
  final correction = terms?.lastOrNull;
  final differs = correction?.reason == 'Unknown factors';
  final value = differs ? percent - correction!.points : percent;
  return (
    value,
    _ExpandableFact(
      label,
      '${_number(value)}%',
      _weightDetails(terms),
      reported: differs ? '${_number(percent)}%' : null,
      key: key,
    ),
  );
}

List<Widget> _weightDetails(List<EconomyTerm>? terms) {
  if (terms == null || terms.isEmpty) return const [];
  if (terms.length == 1 && terms.single.reason == 'Base weight') {
    return const [];
  }
  return [
    for (final (index, term) in terms.indexed)
      DetailRow(
        term.source == null
            ? bodyTypeLabel(term.reason)
            : '${term.source} (${bodyTypeLabel(term.reason)})',
        '${term.points > 0 && (index > 0 || term.source != null) ? '+' : ''}${_number(term.points)}%',
        secondary: true,
        warning: term.reason == 'Unknown factors'
            ? tr(
                'New facilities may only affect economy weights after the next weekly update.',
              )
            : null,
      ),
  ];
}

// The same service is written as e.g. CrewLounge or crewlounge
// depending on the journal version.
final _stationServiceNames = {
  for (final name in const [
    'Apex Interstellar',
    'Autodock',
    'Bartender',
    'Black Market',
    'Carrier Vendor',
    'Colonisation Contribution',
    'Commodities',
    'Contacts',
    'Crew Lounge',
    'Dock',
    'Engineer',
    'Exploration',
    'Facilitator',
    'Flight Controller',
    'Frontline Solutions',
    'Livery',
    'Material Trader',
    'Missions',
    'Missions Generated',
    'Module Packs',
    'On Dock Mission',
    'Outfitting',
    'Pioneer Supplies',
    'Powerplay',
    'Rearm',
    'Refinery',
    'Refuel',
    'Registering Colonisation',
    'Repair',
    'Shipyard',
    'Shop',
    'Social Space',
    'Station Menu',
    'Station Operations',
    'Tech Broker',
    'Tuning',
    'Underworld Contact',
    'Vista Genomics',
    'Workshop',
  ])
    name.replaceAll(' ', '').toLowerCase(): name,
  'searchrescue': 'Search and Rescue',
};

List<Widget> _economyFacts(
  SystemStation s,
  bool manageColony,
  EconomyWeights? weights, {
  bool future = false,
}) {
  String label(String text) => tr(
    _propertyName(
      text
          .replaceFirst(RegExp(r'^\$economy_'), '')
          .replaceFirst(RegExp(r';$'), ''),
    ),
  );
  final model = manageColony ? weights : null;
  final simulating = model?.simulating == true;
  final primary = simulating
      ? model?.primaryEconomy
      : s.economy ?? model?.primaryEconomy;
  final reported = simulating ? null : s.secondaryEconomy;
  final estimated = model?.secondaryEconomy;
  final secondary = estimated ?? reported;
  final useJournal = manageColony && !simulating && s.economies.isNotEmpty;
  final rows =
      [
        if (useJournal)
          for (final item in s.economies)
            _weightRow(
              ValueKey((s.marketId, economyKey(item.key))),
              label(item.name),
              item.share * 100.0,
              model?.breakdown(item.key, item.share),
            )
        else if (model != null)
          for (final entry in model.estimates)
            _weightRow(
              ValueKey((s.marketId, entry.key)),
              label(entry.key == 'hightech' ? 'High Tech' : entry.key),
              entry.value.total,
              entry.value,
            ),
      ]..sort((a, b) {
        final order = b.$1.compareTo(a.$1);
        return order != 0 ? order : a.$2.label.compareTo(b.$2.label);
      });
  return [
    if (primary != null) ...[
      DetailHeading(
        future || simulating || s.economy != null
            ? tr('Economy')
            : tr('Estimated economy'),
      ),
      DetailRow(tr('Primary economy'), label(primary)),
      if (secondary != null)
        DetailRow(
          tr('Secondary economy'),
          label(secondary),
          comparison: reported != null && reported != secondary
              ? label(reported)
              : null,
        ),
    ],
    if (rows.isNotEmpty) ...[
      DetailHeading(
        useJournal || future || simulating
            ? tr('Economy weights')
            : tr('Estimated economy weights'),
      ),
      for (final (_, row) in rows) row,
    ],
    if (model != null)
      StationContributions(s, future: future, key: ValueKey(s.marketId)),
    if (weights != null) ...stationLinkRows(weights.outgoing, future: future),
  ];
}

Widget _landingPads(int? small, int? medium, int? large) => DetailFacts(
  title: tr('Landing pads'),
  facts: [
    if (small case final n? when n > 0) (tr('Small'), '$n'),
    if (medium case final n? when n > 0) (tr('Medium'), '$n'),
    if (large case final n? when n > 0) (tr('Large'), '$n'),
  ],
);

List<Widget> _stationServices(BuildContext context, Iterable<String> names) {
  final services =
      names
          .map(
            (service) => tr(
              _stationServiceNames[service.toLowerCase()] ??
                  _propertyName(service),
            ),
          )
          .toSet()
          .toList()
        ..sort();
  return [
    if (services.isNotEmpty) ...[
      DetailHeading(tr('Station services')),
      Text(
        services.join(' · '),
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: EdnaTheme.textMediumEmphasis),
      ),
    ],
  ];
}

List<Widget> _stationFacts(
  BuildContext context,
  SystemStation s,
  String? parent,
  List<SystemBody> bodies,
  List<SystemStation> stations,
  bool manageColony,
  bool editClassification,
  EconomyWeights? weights,
) {
  final planner = ColonyPlanner.of(context);
  return [
    if (s.planId != null) DetailHeading(tr('Planned facility')),
    DetailFacts(
      facts: [
        ...facilityFacts(
          s.resolvedType,
          s.subtype,
          s.layout,
          fallback: s.resolvedType != null
              ? tr(_propertyName(s.resolvedType!))
              : s.surface
              ? tr('Surface facility')
              : tr('Station'),
          manageColony: manageColony,
        ),
      ],
    ),
    if (manageColony)
      ...facilityPointRows(
        planner?.projection.points.facilities[s.marketId],
        fallbackTier: facilityTier(s.resolvedType, s.subtype),
        excluded: planner?.projection.excludes(s.marketId) == true,
      ),
    DetailFacts(
      facts: [
        if (manageColony) ...[
          if (s.primaryPort) (tr('Primary port'), tr('Yes')),
          if (!s.primaryPort && s.receivesLinks(stations))
            (tr('Link receiver'), tr('Yes')),
        ],
        ...facilityLocationFacts(parent, s.latitude, s.longitude, s.distanceLs),
      ],
    ),
    _landingPads(s.small, s.medium, s.large),
    if (s.planId != null)
      ...materialRows(
        ConstructionResource.planned(
          s.resolvedType,
          s.subtype,
          primary: s.primaryPort,
        ),
      ),
    ..._economyFacts(s, manageColony, weights, future: s.planId != null),
    ..._stationServices(context, s.services),
    const SizedBox(height: 12),
    Align(
      alignment: Alignment.centerRight,
      child: Wrap(
        spacing: 8,
        children: [
          if (s.planId != null) ...[
            TextButton.icon(
              onPressed: planner == null ? null : () => planner.edit(s),
              icon: const Icon(Icons.edit),
              label: Text(tr('Edit')),
            ),
            TextButton.icon(
              onPressed: planner == null ? null : () => planner.delete(s),
              style: TextButton.styleFrom(foregroundColor: EdnaTheme.danger),
              icon: const Icon(Icons.delete_outline),
              label: Text(tr('Delete')),
            ),
          ] else ...[
            FacilityEditButton(
              bodies: bodies,
              station: s,
              stations: stations,
              manageColony: manageColony,
              editClassification: editClassification,
            ),
            TextButton.icon(
              onPressed: () => _editStation(context, s, delete: false),
              icon: const Icon(Icons.edit),
              label: Text(tr('Rename')),
            ),
            TextButton.icon(
              onPressed: () => _editStation(context, s, delete: true),
              style: TextButton.styleFrom(foregroundColor: EdnaTheme.danger),
              icon: const Icon(Icons.delete_outline),
              label: Text(tr('Delete')),
            ),
          ],
        ],
      ),
    ),
  ];
}

Future<void> _editStation(
  BuildContext context,
  SystemStation station, {
  required bool delete,
}) async {
  var name = station.name;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        final valid = delete || (name.isNotEmpty && name != station.name);
        void submit() {
          if (valid) Navigator.pop(context, true);
        }

        return AlertDialog(
          title: Text(delete ? tr('Delete station') : tr('Rename station')),
          content: delete
              ? Text(
                  tr('Remove {station} from the station catalogue?', {
                    'station': station.name,
                  }),
                )
              : TextFormField(
                  initialValue: station.name,
                  autofocus: true,
                  onChanged: (value) => update(() => name = value.trim()),
                  onFieldSubmitted: (_) => submit(),
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('Cancel')),
            ),
            FilledButton(
              onPressed: valid ? submit : null,
              style: delete
                  ? FilledButton.styleFrom(backgroundColor: EdnaTheme.danger)
                  : null,
              child: Text(delete ? tr('Delete') : tr('Save')),
            ),
          ],
        );
      },
    ),
  );
  if (confirmed != true) return;
  try {
    final changed = await RemoteData.instance.get(DataKind.editStation, {
      'marketId': station.marketId,
      if (delete) 'delete': true else 'name': name,
    });
    if (changed == true) return;
  } on Object {
    // The server might no longer be reachable.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('Could not update the station catalogue.'))),
    );
  }
}

List<(String, String)> _physicalFacts(
  final SystemBody b, {
  required final bool showVolcanism,
  required String? reserveLevel,
}) => [
  if (b.spectralClass case final value?) (tr('Spectral class'), value),
  if (b.luminosity case final value?) (tr('Luminosity'), value),
  if (b.absoluteMagnitude case final value?)
    (tr('Absolute magnitude'), _number(value)),
  if (b.isScoopable case final value?) (tr('Fuel scoop'), _yesNo(value)),
  if (b.ageMillionYears case final value?)
    (tr('Age'), tr('{value} million years', {'value': _number(value)})),
  if (b.solarMasses case final value?)
    (tr('Mass'), tr('{value} solar masses', {'value': _number(value)})),
  if (b.earthMasses case final value?)
    (tr('Mass'), tr('{value} Earth masses', {'value': _number(value)})),
  if (b.solarRadii case final value?)
    (tr('Radius'), tr('{value} solar radii', {'value': _number(value)})),
  if (b.radiusKm case final value?) (tr('Radius'), '${_number(value)} km'),
  if (b.gravityG case final value?) (tr('Gravity'), '${_number(value)} g'),
  if (b.temperatureK case final value?)
    (tr('Temperature'), '${_number(value)} K'),
  if (b.pressureAtm case final value?)
    (tr('Pressure'), '${_number(value, digits: 6)} atm'),
  if (b.atmosphere case final value?)
    if (value != 'No atmosphere' || b.atmosphereComposition.isEmpty)
      (
        tr('Atmosphere'),
        value == 'No atmosphere' ? tr(value) : tr(_propertyName(value)),
      ),
  if (showVolcanism)
    if (b.volcanism case final value?)
      (tr('Volcanism'), _volcanismLabel(value)),
  if (b.terraformState case final value?) (tr('Terraforming'), tr(value)),
  if (b.landable case final value?) (tr('Landable'), _yesNo(value)),
  if (b.rings.isNotEmpty || b.reserveLevel != null)
    if (reserveLevel ?? b.reserveLevel case final value?)
      (tr('Resource reserves'), tr(value)),
];

List<(String, String)> _orbitFacts(final SystemBody b) => [
  if (b.distanceLs case final value?)
    (tr('Distance from arrival'), tr('{ls} ls', {'ls': _number(value)})),
  if (b.semiMajorAxisAu case final value?)
    (tr('Semi-major axis'), '${_number(value, digits: 6)} AU'),
  if (b.eccentricity case final value?)
    (tr('Eccentricity'), _number(value, digits: 6)),
  if (b.orbitalInclination case final value?)
    (tr('Orbital inclination'), '${_number(value)}°'),
  if (b.argumentOfPeriapsis case final value?)
    (tr('Argument of periapsis'), '${_number(value)}°'),
  if (b.ascendingNode case final value?)
    (tr('Longitude of ascending node'), '${_number(value)}°'),
  if (b.meanAnomaly case final value?)
    (tr('Mean anomaly'), '${_number(value)}°'),
  if (b.orbitalPeriodDays case final value?)
    (tr('Orbital period'), _days(value)),
  if (Pulsar.of(b) case final pulsar?) ...[
    (
      tr('Rotation'),
      '${_number(1 / pulsar.frequency.abs(), digits: 6)} s · ${_number(pulsar.frequency.abs(), digits: 3)} Hz',
    ),
    (
      tr('Jet reach (est. from spin)'),
      tr('{ls} ls', {'ls': _number(pulsar.lightSeconds, digits: 3)}),
    ),
  ] else if (b.rotationPeriodDays case final value?)
    (tr('Rotation'), _days(value)),
  if (b.axialTilt case final value?) (tr('Axial tilt'), '${_number(value)}°'),
  if (b.tidallyLocked case final value?) (tr('Tidally locked'), _yesNo(value)),
];

String _credits(final int value) =>
    tr('≈ {credits}', {'credits': formatCredits(value)});
String _yesNo(final bool value) => value ? tr('Yes') : tr('No');
String _days(final double value) =>
    tr('{value} days', {'value': _number(value, digits: 6)});

String _number(final double value, {final int digits = 4}) =>
    value != 0 && value.abs() < math.pow(10, -digits)
    ? value.toStringAsExponential(2)
    : formatDecimal(value, digits: digits);

List<(String, String)> _percentages(final Map<String, double> values) => [
  for (final entry
      in (values.entries.toList()
        ..sort((final a, final b) => b.value.compareTo(a.value))))
    (_constituentLabel(entry.key), '${_number(entry.value)}%'),
];

String _constituentLabel(final String name) => switch (name.toLowerCase()) {
  'ice' => tr('Ice'),
  'metal' => tr('Metal'),
  'rock' => tr('Rock'),
  _ => tr(_propertyName(name)),
};

final _propertyWordBoundary = RegExp(r'\s+|(?<=[a-z])(?=[A-Z])');
final _volcanismSuffix = RegExp(r' volcanism$', caseSensitive: false);

String _propertyName(final String value) =>
    value.trim().split(_propertyWordBoundary).map(_capitalize).join(' ');

String _volcanismLabel(final String value) {
  final type = _propertyName(value).replaceFirst(_volcanismSuffix, '');
  return type == 'No' ? tr('None') : tr(type);
}

String _capitalize(final String value) =>
    value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);
