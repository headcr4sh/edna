import 'dart:math' as math;

import 'package:edna/carrier/carrier_tracker.dart';
import 'package:edna/colonisation/economy_weights.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/colony_planner.dart';
import 'package:edna/exploration/survey_system_signal.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/galaxy_map/bookmarks.dart';
import 'package:edna/galaxy_map/view/bookmark_colors.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/system_map/surface_position.dart';
import 'package:edna/system_map/body_details.dart';
import 'package:edna/system_map/body_markers.dart';
import 'package:edna/system_map/body_surface.dart';
import 'package:edna/system_map/installations_panel.dart';
import 'package:edna/system_map/orrery_view.dart';
import 'package:edna/system_map/station_glyph.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_orbits.dart';
import 'package:edna/system_map/system_toolbar.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart'
    show kBackMouseButton, kForwardMouseButton;
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Both maps fill the viewport. Only the top panels and bottom-left list
/// constrain the initial framing. The toolbar floats over the map.
class SystemBodiesPanel extends StatefulWidget {
  const SystemBodiesPanel({
    super.key,
    required this.map,
    this.status,
    this.flightRoute = const [],
    this.carriers = const [],
    this.ownCarrier,
    this.sites = const [],
    this.colonising = false,
    this.manageColony = false,
    this.editClassification = false,
    this.surveyBodies = const [],
    this.showSurveyProgress = false,
    this.bodyRequest,
    this.info,
    this.topCenter,
    this.topLeft,
    this.topRight,
    this.topRightNotice,
    this.notice,
    this.extraTools = const [],
    this.colonyTools = const [],
    this.leftPanel,
    this.bottomLeft,
    this.aboveBottomRight,
    this.bottomRight,
    this.contentPadding = const EdgeInsets.symmetric(
      horizontal: 24,
      vertical: 16,
    ),
  });

  final SystemMap map;
  final Status? status;
  final List<SystemBody> flightRoute;
  final List<SurveySystemSignal> carriers;
  final CarrierState? ownCarrier;
  final List<ConstructionDepot> sites;
  final bool colonising;
  final bool manageColony;
  final bool editClassification;
  final Iterable<SurveyBody> surveyBodies;
  final bool showSurveyProgress;
  final BodyRequest? bodyRequest;
  final Widget Function(double detailsWidth)? info;
  final Widget? topCenter;
  final Widget? topLeft;
  final Widget? topRight;

  /// Secondary text below the right panel, outside the camera fit.
  final Widget? topRightNotice;

  /// Temporary information just above the toolbar, outside the camera fit.
  final Widget? notice;

  /// Toolbar actions available in both views, even before the first scan.
  final List<Widget> extraTools;
  final List<Widget> colonyTools;
  final Widget? leftPanel;
  final Widget? bottomLeft;
  final Widget? aboveBottomRight;
  final Widget? bottomRight;

  /// Additional clearance inside the unobstructed area, in logical pixels.
  final EdgeInsets contentPadding;

  @override
  State<SystemBodiesPanel> createState() => _SystemBodiesPanelState();
}

class _SystemBodiesPanelState extends State<SystemBodiesPanel> {
  int? _hovered;
  void _hover(int id, bool entered) {
    if (!mounted || _dragging || (!entered && _hovered != id)) return;
    setState(() => _hovered = entered ? id : null);
  }

  bool _orrery = false;
  bool _dragging = false;
  OrreryFocus? _focus;

  void _drag(bool active) {
    if (!mounted) return;
    setState(() {
      _dragging = active;
      _hovered = null;
    });
  }

  @override
  void initState() {
    super.initState();
    prepareBodySurfaces(widget.map.addressKey, widget.map.bodies);
  }

  @override
  void didUpdateWidget(SystemBodiesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.map.bodies != oldWidget.map.bodies ||
        widget.map.addressKey != oldWidget.map.addressKey) {
      prepareBodySurfaces(widget.map.addressKey, widget.map.bodies);
    }
    if ((oldWidget.map.addressKey ?? oldWidget.map.name) !=
        (widget.map.addressKey ?? widget.map.name)) {
      _hovered = null;
      _dragging = false;
      _focus = null;
    }
  }

  void _switchMode(bool orrery) {
    if (_orrery == orrery) return;
    setState(() {
      _orrery = orrery;
      _focus = null;
    });
  }

  Map<int, List<FacilityMarker>> _withPins(
    BuildContext context,
    Map<int, List<FacilityMarker>> ground,
  ) {
    final map = widget.map;
    final selected = BodyDetailsOverlay.selectedSpot(context);
    final pins = <SurfaceSpot, Bookmark?>{};
    for (final b in SessionStorage().bookmarks) {
      if (b.kind != BookmarkKind.surface ||
          !b.hasPosition ||
          b.systemAddress != map.addressKey) {
        continue;
      }
      final body = map.bodies
          .where((v) => b.bodyId != null ? v.id == b.bodyId : v.name == b.body)
          .firstOrNull;
      if (body == null || body.landable != true) continue;
      pins[(body: body, latitude: b.latitude!, longitude: b.longitude!)] = b;
    }
    if (selected != null) pins.putIfAbsent(selected, () => null);
    if (pins.isEmpty) return ground;
    final result = {
      for (final e in ground.entries) e.key: [...e.value],
    };
    for (final entry in pins.entries) {
      final spot = entry.key, saved = entry.value;
      final id = spot.body.id;
      if (id == null) continue;
      (result[id] ??= []).add(
        FacilityMarker(
          pin: (
            spot: spot,
            color: saved == null
                ? Colors.white
                : bookmarkCategoryColor(saved.category),
            saved: saved != null,
            name: saved?.customName ?? tr('Surface spot'),
            focus: () => _focusBody(spot.body, null, spot: spot),
          ),
          onTap: () => BodyDetailsOverlay.selectSpot(context, spot),
          onHover: null,
          selected: spot == selected,
          hovered: false,
        ),
      );
    }
    return result;
  }

  void _focusBody(
    SystemBody body,
    BodyRing? belt, {
    int? facilityId,
    SurfaceSpot? spot,
  }) {
    setState(() {
      _focus = OrreryFocus(
        body,
        belt: belt,
        facilityId: facilityId,
        spot: spot,
        closeUp: !_orrery || facilityId != null || spot != null,
      );
      _orrery = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final map = widget.map;
    final projection = ColonyPlanner.of(context)?.projection;
    final demolitions = projection?.demolitions ?? const <int>{};
    final links = widget.colonising
        ? EconomyWeights.connections(
            projection?.calculated ?? map,
            widget.surveyBodies,
          )
        : const <EconomyConnection>[];
    final carrier =
        widget.ownCarrier?.orbit?.address == map.addressKey &&
            map.addressKey != null
        ? widget.ownCarrier
        : null;
    final carriers = <MapCarrier>[];
    MapCarrier? own;
    for (final signal in widget.carriers) {
      final (:name, :callsign) = signal.carrierLabel;
      final mine =
          signal.kind == SystemSignalKind.fleetCarrier &&
          callsign != null &&
          callsign == carrier?.callsign;
      final entry = (
        kind: signal.kind,
        name: mine && name.isEmpty ? carrier?.name ?? name : name,
        callsign: callsign,
        marketId: mine ? carrier?.id : null,
        parentId: mine ? carrier?.orbit?.body : null,
      );
      carriers.add(entry);
      if (mine) own = entry;
    }
    if (own == null && carrier?.id != null) {
      own = (
        kind: SystemSignalKind.fleetCarrier,
        name: carrier!.name ?? '',
        callsign: carrier.callsign,
        marketId: carrier.id,
        parentId: carrier.orbit!.body,
      );
      carriers.add(own);
    }
    final ownMarker = own;
    final markers = BodyMarkers.forMap(
      projection?.actual ?? map,
      widget.status,
      sites: widget.sites,
      carrier: carrier,
    );
    final hasBodies = map.knownBodies > 0;
    final toolbar =
        hasBodies ||
            widget.extraTools.isNotEmpty ||
            widget.colonyTools.isNotEmpty
        ? SystemToolbar.clearance
        : 0.0;
    Widget layout(
      Widget details,
      Map<int, List<FacilityMarker>> facilities,
      Map<int, List<FacilityMarker>> surfaceFacilities,
      Map<int, Color> surfaceHighlights,
      int? selectedStation,
    ) => _Overlays(
      toolbar: toolbar,
      verticalPadding: widget.contentPadding.vertical,
      children: [
        LayoutId(
          id: _Slot.map,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final area = constraints as _Viewport;
              final padding = widget.contentPadding;
              return SystemOrbits(
                key: ValueKey(map.addressKey ?? map.name),
                system: map.name,
                address: map.address,
                bodies: map.bodies,
                facilities: facilities,
                tradeLinks: links,
                linkFocus: {?selectedStation, ?_hovered},
                draggingFacility: _dragging,
                surfaceFacilities: _orrery
                    ? _withPins(context, surfaceFacilities)
                    : surfaceFacilities,
                surfaceHighlights: surfaceHighlights,
                markers: markers,
                flightRoute: widget.flightRoute,
                bodyCount: map.bodyCount,
                surveyBodies: widget.surveyBodies,
                showSurveyProgress: widget.showSurveyProgress,
                orrery: _orrery && hasBodies,
                focusRequest: _focus,
                onModeChanged: _switchMode,
                extraTools: widget.extraTools,
                colonyTools: widget.colonyTools,
                padding: padding.copyWith(
                  top: area.header + padding.top,
                  bottom: area.controls.bottom + padding.bottom,
                ),
                dimmedAreas: area.dimmedAreas,
                controlsPadding: area.controls,
              );
            },
          ),
        ),
        if (widget.topCenter case final center?)
          LayoutId(id: _Slot.topCenter, child: center),
        if (widget.topLeft case final left?)
          LayoutId(
            id: _Slot.topLeft,
            child: SingleChildScrollView(primary: false, child: left),
          ),
        if (widget.topRight case final right?)
          LayoutId(
            id: _Slot.topRight,
            child: SingleChildScrollView(primary: false, child: right),
          ),
        if (widget.topRightNotice case final notice?)
          LayoutId(
            id: _Slot.topRightNotice,
            child: LayoutBuilder(
              builder: (context, constraints) => FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                  child: notice,
                ),
              ),
            ),
          ),
        if (widget.notice case final notice?)
          LayoutId(id: _Slot.notice, child: notice),
        if (widget.bottomLeft case final left?)
          LayoutId(id: _Slot.left, child: left),
        if (widget.aboveBottomRight case final upper?)
          LayoutId(id: _Slot.upperRight, child: upper),
        if (widget.bottomRight case final right?)
          LayoutId(id: _Slot.right, child: right),
        if (widget.leftPanel case final panel?)
          LayoutId(id: _Slot.leftPanel, child: panel),
        LayoutId(
          id: _Slot.details,
          child: Visibility(
            visible: !_dragging,
            maintainState: true,
            child: details,
          ),
        ),
      ],
    );
    return Listener(
      onPointerDown: (event) {
        if (event.buttons == kBackMouseButton) _switchMode(false);
        if (event.buttons == kForwardMouseButton && hasBodies) {
          _switchMode(true);
        }
      },
      child: Material(
        color: SystemOrbits.background,
        clipBehavior: Clip.hardEdge,
        child: BodyDetailsOverlay(
          showSurveyProgress: widget.showSurveyProgress,
          carriers: carriers,
          orrery: _orrery,
          onFocus: _focusBody,
          map: map,
          surveyBodies: widget.surveyBodies,
          request: widget.bodyRequest,
          colonising: widget.colonising,
          sites: widget.sites,
          manageColony: widget.manageColony,
          editClassification: widget.editClassification,
          builder:
              (
                details,
                showing,
                selected,
                selectStation,
                siteId,
                selectSite,
                selectedCarrier,
                selectCarrier,
              ) {
                final facilities = <int, List<FacilityMarker>>{};
                if (ownMarker != null &&
                    ownMarker.marketId != null &&
                    ownMarker.parentId != null) {
                  final id = ownMarker.marketId!;
                  final parent = ownMarker.parentId!;
                  facilities[parent] = [
                    FacilityMarker(
                      key: ValueKey('orbit-carrier-$id'),
                      carrier: ownMarker,
                      selected: selectedCarrier == ownMarker,
                      hovered: _hovered == id,
                      onTap: () => selectCarrier(ownMarker),
                      onHover: (v) => _hover(id, v),
                    ),
                  ];
                }
                // Even an unlocated facility adds the settlement bars to the
                // diagram's landing arc. Only known coordinates get a marker.
                final surfaceFacilities = <int, List<FacilityMarker>>{};
                final surfaceHighlights = <int, Color>{};
                for (final station in map.stations) {
                  final parent = station.parentId;
                  if (parent == null) continue;
                  final surface = station.surface;
                  final layer = surface ? surfaceFacilities : facilities;
                  final slots = layer[parent] ??= [];
                  if (surface) {
                    if (selected?.marketId == station.marketId) {
                      surfaceHighlights[parent] = Colors.white;
                    } else if (_hovered == station.marketId) {
                      surfaceHighlights[parent] ??= StationGlyph.normal;
                    }
                    if (!station.hasCoordinates) continue;
                  }
                  slots.add(
                    FacilityMarker(
                      key: ValueKey(
                        '${surface ? 'surface' : 'orbit'}-station-${station.marketId}',
                      ),
                      station: station,
                      demolition: demolitions.contains(station.marketId),
                      linkReceiver:
                          widget.manageColony &&
                          station.receivesLinks(
                            projection?.actual.stations ?? map.stations,
                          ),
                      selected: selected?.marketId == station.marketId,
                      hovered: _hovered == station.marketId,
                      onHover: (v) => _hover(station.marketId, v),
                      onTap: () => selectStation(station),
                    ),
                  );
                }
                for (final site in widget.sites) {
                  final parent = site.parentId;
                  if (parent == null) continue;
                  final layer = site.surface ? surfaceFacilities : facilities;
                  final slots = layer[parent] ??= [];
                  if (site.surface) {
                    if (siteId == site.marketId) {
                      surfaceHighlights[parent] = Colors.white;
                    } else if (_hovered == site.marketId) {
                      surfaceHighlights[parent] ??= StationGlyph.normal;
                    }
                    if (!site.hasCoordinates) continue;
                  }
                  slots.add(
                    FacilityMarker(
                      key: ValueKey(
                        '${site.surface ? 'surface' : 'orbit'}-site-${site.marketId}',
                      ),
                      site: site,
                      demolition: demolitions.contains(site.marketId),
                      selected: siteId == site.marketId,
                      hovered: _hovered == site.marketId,
                      onHover: (v) => _hover(site.marketId, v),
                      onTap: () => selectSite(site),
                    ),
                  );
                }
                return LayoutBuilder(
                  builder: (context, constraints) => Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: LayoutBuilder(
                          builder: (_, viewport) {
                            // Reserve space for the system panel and its two 10 px margins.
                            final width = widget.info == null
                                ? BodyDetailsOverlay.panelWidth
                                : math.min(
                                    BodyDetailsOverlay.panelWidth,
                                    math.max(0.0, viewport.maxWidth - 20) / 2,
                                  );
                            return Stack(
                              fit: StackFit.expand,
                              children: [
                                layout(
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: width,
                                    ),
                                    child: details,
                                  ),
                                  facilities,
                                  surfaceFacilities,
                                  surfaceHighlights,
                                  selected?.marketId ?? siteId,
                                ),
                                if (widget.info case final info?)
                                  TweenAnimationBuilder<double>(
                                    tween: Tween(end: showing ? 1.0 : 0.0),
                                    duration: BodyDetailsOverlay.slideDuration(
                                      context,
                                    ),
                                    builder: (_, progress, _) => info(
                                      width *
                                          Curves.easeOutCubic.transform(
                                            progress,
                                          ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                      if (map.stations.isNotEmpty ||
                          carriers.isNotEmpty ||
                          widget.sites.isNotEmpty)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: constraints.maxWidth * .38,
                          ),
                          child: IgnorePointer(
                            ignoring: _dragging,
                            child: InstallationsPanel(
                              key: ValueKey(map.addressKey ?? map.name),
                              carriers: carriers,
                              selectedCarrier: selectedCarrier,
                              onCarrier: selectCarrier,
                              destinationId: markers.facilityId,
                              hovered: _hovered,
                              onHover: _hover,
                              onDragging: _orrery || !hasBodies ? null : _drag,
                              sites: widget.sites,
                              manageColony: widget.manageColony,
                              demolitions: demolitions,
                              selectedSite: siteId,
                              onSite: selectSite,
                              stations: map.stations,
                              selected: selected,
                              onSelected: selectStation,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
        ),
      ),
    );
  }
}

enum _Slot {
  map,
  topCenter,
  topLeft,
  topRight,
  topRightNotice,
  notice,
  left,
  upperRight,
  right,
  leftPanel,
  details,
}

/// Send the measured overlay bounds to the map in the same layout pass.
/// A new scan can change the header and all lists in a single frame.
class _Viewport extends BoxConstraints {
  _Viewport(super.size, this.header, this.controls, this.dimmedAreas)
    : super.tight();

  final double header;
  final EdgeInsets controls;
  final List<Rect> dimmedAreas;

  @override
  bool operator ==(Object other) =>
      other is _Viewport &&
      super == other &&
      header == other.header &&
      controls == other.controls &&
      listEquals(dimmedAreas, other.dimmedAreas);

  @override
  int get hashCode => Object.hash(
    super.hashCode,
    header,
    controls,
    Object.hashAll(dimmedAreas),
  );
}

/// The right panels share a height budget. Measure the upper one before
/// laying out either scroll view, so both receive their final extent once.
class _Overlays extends MultiChildRenderObjectWidget {
  const _Overlays({
    required this.toolbar,
    required this.verticalPadding,
    required super.children,
  });

  final double toolbar, verticalPadding;

  @override
  _OverlayLayout createRenderObject(BuildContext context) =>
      _OverlayLayout(toolbar, verticalPadding);

  @override
  void updateRenderObject(BuildContext context, _OverlayLayout renderObject) {
    if (renderObject.toolbar == toolbar &&
        renderObject.verticalPadding == verticalPadding) {
      return;
    }
    renderObject
      ..toolbar = toolbar
      ..verticalPadding = verticalPadding
      ..markNeedsLayout();
  }
}

class _OverlayLayout extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, MultiChildLayoutParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, MultiChildLayoutParentData> {
  _OverlayLayout(this.toolbar, this.verticalPadding);

  double toolbar, verticalPadding;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! MultiChildLayoutParentData) {
      child.parentData = MultiChildLayoutParentData();
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() {
    size = constraints.biggest;
    final children = {
      for (final child in getChildrenAsList())
        (child.parentData! as MultiChildLayoutParentData).id: child,
    };
    bool hasChild(_Slot slot) => children.containsKey(slot);
    Size layoutChild(_Slot slot, BoxConstraints bounds) {
      final child = children[slot]!..layout(bounds, parentUsesSize: true);
      return child.size;
    }

    void positionChild(_Slot slot, Offset offset) {
      (children[slot]!.parentData! as MultiChildLayoutParentData).offset =
          offset;
    }

    const margin = SystemToolbar.margin;
    const gap = 12.0;
    final width = math.max(0.0, size.width - 2 * margin);
    final dimmedAreas = <Rect>[];

    // Measure the occupied corners individually so empty space between
    // panels stays bright, even when one side is much taller or wider.
    Size layoutPanel(
      _Slot slot,
      double maxWidth,
      double maxHeight, {
      double minWidth = 0,
      double y = margin,
      double bottomInset = 0,
    }) {
      if (!hasChild(slot)) return Size.zero;
      final panel = layoutChild(
        slot,
        BoxConstraints(
          minWidth: minWidth,
          maxWidth: maxWidth,
          maxHeight: maxHeight,
        ),
      );
      final right =
          slot == _Slot.topRight ||
          slot == _Slot.topRightNotice ||
          slot == _Slot.upperRight ||
          slot == _Slot.right;
      final bottom =
          slot == _Slot.left || slot == _Slot.right || slot == _Slot.upperRight;
      final offset = Offset(
        right ? size.width - margin - panel.width : margin,
        bottom ? size.height - margin - bottomInset - panel.height : y,
      );
      positionChild(slot, offset);
      if (!panel.isEmpty) dimmedAreas.add(offset & panel);
      return panel;
    }

    // Keep at least a fifth of the viewport for the bodies themselves.
    // On short screens leave space for the list heading and a row as well.
    const minListHeight = 64.0;
    final listWidth = math.max(0.0, (width - 8) / 2);
    final listRoom = size.height * .8 - verticalPadding - margin;
    final hasLeft = hasChild(_Slot.left);
    final topLimit = hasLeft
        ? math.min(size.height * .49, math.max(0.0, listRoom - minListHeight))
        : size.height * .49;
    var top = 0.0, rightTop = margin;
    var sideSpace = 0.0;
    if (hasChild(_Slot.topCenter)) {
      final bar = layoutChild(
        _Slot.topCenter,
        BoxConstraints(maxWidth: width, maxHeight: topLimit),
      );
      positionChild(
        _Slot.topCenter,
        Offset((size.width - bar.width) / 2, margin),
      );
      top = margin + bar.height;
      final side = (width - bar.width) / 2 - gap;
      if (side >= 280) sideSpace = side;
      rightTop = top + gap;
    }
    if (hasChild(_Slot.topLeft) ||
        hasChild(_Slot.topRight) ||
        hasChild(_Slot.topRightNotice)) {
      // Share the top row on wide displays. On narrower maps keep the
      // search above the two survey panels.
      final y = sideSpace > 0 || top == 0 ? margin : top + gap;
      final limit = math.min(size.height * .34, math.max(0.0, topLimit - y));
      final summary = layoutPanel(
        _Slot.topLeft,
        sideSpace > 0
            ? sideSpace
            : hasChild(_Slot.topRight)
            ? math.max(0, (width - gap) * .55)
            : width,
        limit,
        y: y,
      );
      final rightWidth = sideSpace > 0
          ? sideSpace
          : summary.isEmpty
          ? width
          : math.max(0.0, width - gap - summary.width);
      final values = layoutPanel(_Slot.topRight, rightWidth, limit, y: y);
      top = math.max(top, y + math.max(summary.height, values.height));
      final noticeY = y + values.height + (values.isEmpty ? 0 : 4);
      final notice = layoutPanel(
        _Slot.topRightNotice,
        rightWidth,
        size.height,
        y: noticeY,
      );
      rightTop = math.max(rightTop, noticeY + notice.height + gap);
      if (summary.width + listWidth > width) {
        rightTop = math.max(rightTop, top + gap);
      }
    }
    // Both right lists may grow over the map without changing the camera.
    final split = hasChild(_Slot.upperRight) && hasChild(_Slot.right);
    final listGap = split ? gap : 0.0;
    final space = math.max(0.0, size.height - rightTop - margin - listGap);
    // Each list can use half, plus any space the other list doesn't need.
    final upperSize = split
        ? children[_Slot.upperRight]!.getDryLayout(
            BoxConstraints(maxWidth: listWidth, maxHeight: space / 2),
          )
        : Size.zero;
    // Align short signal lists with Exobiology without widening it for long names.
    final right = layoutPanel(
      _Slot.right,
      listWidth,
      space - upperSize.height,
      minWidth: upperSize.width,
    );
    final upper = layoutPanel(
      _Slot.upperRight,
      listWidth,
      space - right.height,
      bottomInset: right.height + listGap,
    );
    // All three lists sit at the bottom: the left one gets what the right
    // ones leave, not only half, so it does not scroll beside empty space.
    final listHeight = math.max(0.0, listRoom - top);
    final left = layoutPanel(
      _Slot.left,
      math.max(listWidth, width - 8 - math.max(right.width, upper.width)),
      listHeight,
    );
    final rightWidth = math.max(
      right.height > left.height ? right.width : 0.0,
      right.height + listGap + upper.height > left.height ? upper.width : 0.0,
    );
    final controls = EdgeInsets.only(
      bottom: left.isEmpty ? 0 : left.height + margin,
      right: rightWidth > 0 ? rightWidth + 8 : 0,
    );
    if (hasChild(_Slot.notice)) {
      final baseline = size.height - controls.bottom - toolbar - margin;
      final notice = layoutChild(
        _Slot.notice,
        BoxConstraints(
          maxWidth: math.max(0, width - controls.right),
          maxHeight: math.max(0, baseline - top - 8),
        ),
      );
      positionChild(_Slot.notice, Offset(margin, baseline - notice.height));
    }
    layoutChild(_Slot.map, _Viewport(size, top, controls, dimmedAreas));
    positionChild(_Slot.map, Offset.zero);

    if (hasChild(_Slot.leftPanel)) {
      final room = math.max(0.0, size.height - toolbar);
      final panel = layoutChild(
        _Slot.leftPanel,
        BoxConstraints(maxWidth: size.width, maxHeight: math.max(0, room - 20)),
      );
      positionChild(_Slot.leftPanel, Offset(0, (room - panel.height) / 2));
    }

    // The details panel floats above all overlays.
    final details = layoutChild(_Slot.details, BoxConstraints.loose(size));
    positionChild(
      _Slot.details,
      Offset(size.width - details.width, (size.height - details.height) / 2),
    );
  }
}
