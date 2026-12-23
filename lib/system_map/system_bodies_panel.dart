import 'dart:math' as math;

import 'package:edna/exploration/survey_system_signal.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/system_map/body_details.dart';
import 'package:edna/system_map/body_markers.dart';
import 'package:edna/system_map/installations_panel.dart';
import 'package:edna/system_map/orrery_view.dart';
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
    this.surveyBodies = const [],
    this.showSurveyProgress = false,
    this.bodyRequest,
    this.topCenter,
    this.topLeft,
    this.topRight,
    this.topRightNotice,
    this.notice,
    this.extraTools = const [],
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
  final Iterable<SurveyBody> surveyBodies;
  final bool showSurveyProgress;
  final BodyRequest? bodyRequest;
  final Widget? topCenter;
  final Widget? topLeft;
  final Widget? topRight;

  /// Secondary text below the right panel, outside the camera fit.
  final Widget? topRightNotice;

  /// Temporary information just above the toolbar, outside the camera fit.
  final Widget? notice;

  /// Toolbar actions available in both views, even before the first scan.
  final List<Widget> extraTools;
  final Widget? bottomLeft;
  final Widget? aboveBottomRight;
  final Widget? bottomRight;

  /// Additional clearance inside the unobstructed area, in logical pixels.
  final EdgeInsets contentPadding;

  @override
  State<SystemBodiesPanel> createState() => _SystemBodiesPanelState();
}

class _SystemBodiesPanelState extends State<SystemBodiesPanel> {
  bool _orrery = false;
  OrreryFocus? _focus;

  @override
  void didUpdateWidget(SystemBodiesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.map.addressKey ?? oldWidget.map.name) !=
        (widget.map.addressKey ?? widget.map.name)) {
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

  void _focusBody(SystemBody body, BodyRing? belt) {
    setState(() {
      _orrery = true;
      _focus = OrreryFocus(body, belt: belt);
    });
  }

  @override
  Widget build(BuildContext context) {
    final map = widget.map;
    final markers = BodyMarkers.forMap(map, widget.status);
    final hasBodies = map.knownBodies > 0;
    final toolbar = hasBodies || widget.extraTools.isNotEmpty
        ? SystemToolbar.clearance
        : 0.0;
    Widget layout(Widget details) => _Overlays(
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
                markers: markers,
                flightRoute: widget.flightRoute,
                bodyCount: map.bodyCount,
                surveyBodies: widget.surveyBodies,
                showSurveyProgress: widget.showSurveyProgress,
                orrery: _orrery && hasBodies,
                focusRequest: _focus,
                onModeChanged: _switchMode,
                extraTools: widget.extraTools,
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
        LayoutId(id: _Slot.details, child: details),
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
        color: const Color(0xFF05090D),
        clipBehavior: Clip.hardEdge,
        child: BodyDetailsOverlay(
          orrery: _orrery,
          onFocus: _focusBody,
          map: map,
          surveyBodies: widget.surveyBodies,
          request: widget.bodyRequest,
          builder: (details, selected, selectStation) => LayoutBuilder(
            builder: (context, constraints) => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: layout(details)),
                if (map.stations.isNotEmpty || widget.carriers.isNotEmpty)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * .38,
                    ),
                    child: InstallationsPanel(
                      key: ValueKey(map.addressKey ?? map.name),
                      carriers: widget.carriers,
                      stations: map.stations,
                      selected: selected,
                      onSelected: selectStation,
                    ),
                  ),
              ],
            ),
          ),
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

    // The details panel floats above all overlays.
    final details = layoutChild(_Slot.details, BoxConstraints.loose(size));
    positionChild(
      _Slot.details,
      Offset(size.width - details.width, (size.height - details.height) / 2),
    );
  }
}
