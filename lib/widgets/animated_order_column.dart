import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/rendering.dart'
    show FlexParentData, PipelineOwner, RenderFlex;
import 'package:material_ui/material_ui.dart';

/// A column whose keyed children slide to their new positions when reordered.
class AnimatedOrderColumn extends StatefulWidget {
  const AnimatedOrderColumn({super.key, required this.children});

  /// Each child needs a stable key so its position survives list reordering.
  final List<Widget> children;

  @override
  State<AnimatedOrderColumn> createState() => _AnimatedOrderColumnState();
}

class _AnimatedOrderColumnState extends State<AnimatedOrderColumn>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => _OrderedFlex(
    animation: _animation,
    animate: !MediaQuery.disableAnimationsOf(context),
    children: widget.children,
  );
}

class _OrderedFlex extends MultiChildRenderObjectWidget {
  const _OrderedFlex({
    required this.animation,
    required this.animate,
    required super.children,
  });

  final AnimationController animation;
  final bool animate;

  @override
  _RenderOrderedFlex createRenderObject(final BuildContext context) =>
      _RenderOrderedFlex(animation, animate);

  @override
  void updateRenderObject(
    final BuildContext context,
    final _RenderOrderedFlex renderObject,
  ) => renderObject.animate = animate;
}

class _RenderOrderedFlex extends RenderFlex {
  _RenderOrderedFlex(this.animation, this._animate)
    : super(
        direction: Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
      );

  final AnimationController animation;
  bool _animate;
  Map<RenderBox, Offset> _start = {};
  Map<RenderBox, Offset> _destination = {};

  set animate(final bool value) {
    if (_animate == value) return;
    _animate = value;
    if (!value) {
      _start.clear();
      animation.stop();
      _applyPositions();
    }
  }

  @override
  void attach(final PipelineOwner owner) {
    super.attach(owner);
    animation.addListener(_applyPositions);
  }

  @override
  void detach() {
    animation.removeListener(_applyPositions);
    super.detach();
  }

  static FlexParentData _position(final RenderBox child) =>
      child.parentData! as FlexParentData;

  @override
  void performLayout() {
    final children = getChildrenAsList();
    // Read the painted positions so an update during a slide starts there.
    final previous = {
      for (final child in children)
        if (_destination.containsKey(child)) child: _position(child).offset,
    };
    super.performLayout();
    final destination = {
      for (final child in children) child: _position(child).offset,
    };
    if (!mapEquals(_destination, destination)) {
      _destination = destination;
      _start = {
        if (_animate)
          for (final MapEntry(key: child, value: offset) in previous.entries)
            if (offset != destination[child]) child: offset,
      };
      if (_start.isNotEmpty) {
        animation.forward(from: 0);
        return;
      }
      animation.stop();
    }
    _applyPositions();
  }

  void _applyPositions() {
    final progress = Curves.easeOutCubic.transform(animation.value);
    for (final MapEntry(key: child, value: target) in _destination.entries) {
      if (child.parent != this) continue;
      _position(child).offset = Offset.lerp(
        _start[child] ?? target,
        target,
        progress,
      )!;
    }
    if (animation.isCompleted) _start.clear();
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }
}
