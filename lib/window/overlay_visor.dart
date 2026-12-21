import 'dart:async' show unawaited;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Projects the helmet panels together onto a subtly curved visor.
class OverlayVisor extends StatefulWidget {
  const OverlayVisor({
    super.key,
    required this.horizontalStrength,
    required this.verticalStrength,
    required this.child,
  });

  final int horizontalStrength;
  final int verticalStrength;
  final Widget child;

  @override
  State<OverlayVisor> createState() => _OverlayVisorState();
}

class _OverlayVisorState extends State<OverlayVisor> {
  static final _identity = ui.ImageFilter.matrix(Matrix4.identity().storage);

  bool _requestedProgram = false;
  ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;
  ui.ImageFilter? _filter;

  bool get _hasCurvature =>
      widget.horizontalStrength > 0 || widget.verticalStrength > 0;

  @override
  void initState() {
    super.initState();
    _updateCurvature();
  }

  @override
  void didUpdateWidget(final OverlayVisor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.horizontalStrength != oldWidget.horizontalStrength ||
        widget.verticalStrength != oldWidget.verticalStrength) {
      _updateCurvature();
    }
  }

  void _updateCurvature() {
    if (!_hasCurvature) return;
    final program = _program;
    if (program != null) {
      _shader?.dispose();
      // The first two float slots contain the size supplied by Impeller.
      final shader = _shader = program.fragmentShader()
        ..setFloat(2, widget.horizontalStrength / 1000)
        ..setFloat(3, widget.verticalStrength / 1000);
      _filter = ui.ImageFilter.shader(
        shader,
        filterQuality: ui.FilterQuality.low,
      );
    } else if (!_requestedProgram && ui.ImageFilter.isShaderFilterSupported) {
      _requestedProgram = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'assets/overlay/visor.frag',
      );
      if (!mounted) return;
      setState(() {
        _program = program;
        _updateCurvature();
      });
    } on Object catch (error) {
      debugPrint('Loading overlay visor shader: $error');
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) {
    final filter = _filter;
    final enabled = _hasCurvature && filter != null;
    return ClipRect(
      clipBehavior: enabled ? Clip.hardEdge : Clip.none,
      child: ImageFiltered(
        enabled: enabled,
        imageFilter: filter ?? _identity,
        child: CustomPaint(
          painter: enabled ? const _VisorBounds() : null,
          child: widget.child,
        ),
      ),
    );
  }
}

class _VisorBounds extends CustomPainter {
  const _VisorBounds();

  @override
  void paint(final Canvas canvas, final Size size) {
    // Include empty space so the centre of the filter stays at the centre of
    // the viewport as panels appear and disappear.
    canvas.drawRect(Offset.zero & size, Paint()..blendMode = BlendMode.clear);
  }

  @override
  bool shouldRepaint(final _VisorBounds oldDelegate) => false;
}
