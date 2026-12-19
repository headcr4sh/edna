import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/player_journal/status.dart' show GuiFocus;
import 'package:edna/version.dart' show ednaVersion;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const gameOverlayArgument = '--game-overlay';

/// Drives the local HUD from E.D.N.A.'s current game state.
class GameOverlay {
  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows);

  bool _enabled = false;
  bool _starting = false;
  Process? _process;
  String? _state;

  void configure({required final bool enabled, required final GuiFocus focus}) {
    if (!supported) return;
    if (!enabled) {
      _enabled = false;
      final process = _process;
      _process = null;
      process?.stdin.close().ignore();
      return;
    }
    final wasEnabled = _enabled;
    _enabled = true;
    final state = jsonEncode([
      focus.name,
      tr('E.D.N.A v{version} - OVERLAY TEST', {'version': ednaVersion}),
      _focusLabel(focus),
    ]);
    if (state != _state) {
      _state = state;
      _process?.stdin.writeln(state);
    }
    if (!wasEnabled && !_starting) unawaited(_start());
  }

  Future<void> _start() async {
    _starting = true;
    try {
      final process = await Process.start(Platform.resolvedExecutable, [
        gameOverlayArgument,
      ], environment: Platform.isLinux ? {'GDK_BACKEND': 'x11'} : null);
      unawaited(process.stdout.drain<void>());
      unawaited(
        process.stderr
            .transform(systemEncoding.decoder)
            .forEach((line) => debugPrint(line.trimRight())),
      );
      unawaited(process.stdin.done.then<void>((_) {}, onError: (Object _) {}));
      if (!_enabled) {
        process.stdin.close().ignore();
        return;
      }
      _process = process;
      process.stdin.writeln(_state);
      unawaited(
        process.exitCode.then((_) {
          if (identical(_process, process)) _process = null;
        }),
      );
    } on ProcessException catch (error) {
      debugPrint('Starting game overlay: $error');
    } finally {
      _starting = false;
    }
  }

  void dispose() => configure(enabled: false, focus: GuiFocus.noFocus);
}

String _focusLabel(final GuiFocus focus) => switch (focus) {
  GuiFocus.noFocus => tr('Cockpit'),
  GuiFocus.internalPanel => tr('Internal panel'),
  GuiFocus.externalPanel => tr('Navigation panel'),
  GuiFocus.commsPanel => tr('Comms panel'),
  GuiFocus.rolePanel => tr('Role panel'),
  GuiFocus.stationServices => tr('Station services'),
  GuiFocus.galaxyMap => tr('Galaxy Map'),
  GuiFocus.systemMap => tr('System Map'),
  GuiFocus.orrery => tr('Orrery'),
  GuiFocus.fssMode => tr('Full Spectrum System Scanner'),
  GuiFocus.ssaMode => tr('Detailed Surface Scanner'),
  GuiFocus.codex => tr('Codex'),
};

/// The helper owns only a window. The parent supplies the current HUD state
/// over its stdin pipe and closing the pipe ends the helper.
void runGameOverlay() {
  final state = ValueNotifier<(String, String, String)?>(null);
  stdin.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
    final [String focus, String caption, String label] =
        jsonDecode(line) as List<dynamic>;
    state.value = (focus, caption, label);
  }, onDone: () => exit(0));
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: Material(
        color: Colors.transparent,
        child: _OverlayPresentation(
          child: ValueListenableBuilder(
            valueListenable: state,
            builder: (context, value, _) => value == null
                ? const SizedBox.expand()
                : _OverlayHud(
                    focus: value.$1,
                    caption: value.$2,
                    label: value.$3,
                  ),
          ),
        ),
      ),
    ),
  );
}

class _OverlayHud extends StatelessWidget {
  const _OverlayHud({
    required this.focus,
    required this.caption,
    required this.label,
  });

  final String focus;
  final String caption;
  final String label;

  @override
  Widget build(final BuildContext context) => Stack(
    children: [
      const Positioned.fill(child: CustomPaint(painter: _OverlayCorners())),
      Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            child: _FocusView(
              key: ValueKey(focus),
              caption: caption,
              label: label,
            ),
          ),
        ),
      ),
    ],
  );
}

class _FocusView extends StatelessWidget {
  const _FocusView({
    required super.key,
    required this.caption,
    required this.label,
  });

  final String caption;
  final String label;

  @override
  Widget build(final BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Color(0xff291505),
      border: Border(
        left: BorderSide(color: Color(0xffd96900)),
        bottom: BorderSide(color: Color(0xffd96900)),
        right: BorderSide(color: Color(0xffd96900)),
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            caption,
            style: const TextStyle(
              color: Color(0xffff9700),
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.1,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        ],
      ),
    ),
  );
}

class _OverlayCorners extends CustomPainter {
  const _OverlayCorners();

  @override
  void paint(final Canvas canvas, final Size size) {
    final length = math.min(21.0, size.shortestSide / 2);
    final fill = Paint()..color = const Color(0xffff7700);
    for (final (x, y, dx, dy) in [
      (0.0, 0.0, 1, 1),
      (size.width, 0.0, -1, 1),
      (0.0, size.height, 1, -1),
      (size.width, size.height, -1, -1),
    ]) {
      final origin = Offset(x, y);
      canvas.drawRect(
        Rect.fromPoints(origin, Offset(x + dx * length, y + dy * 2)),
        fill,
      );
      canvas.drawRect(
        Rect.fromPoints(origin, Offset(x + dx * 2, y + dy * length)),
        fill,
      );
    }
  }

  @override
  bool shouldRepaint(final _OverlayCorners oldDelegate) => false;
}

/// Windows' layered window accepts premultiplied Flutter pixels. Linux hosts
/// the Flutter view directly. Both use the same widget tree and animation.
class _OverlayPresentation extends StatefulWidget {
  const _OverlayPresentation({required this.child});
  final Widget child;

  @override
  State<_OverlayPresentation> createState() => _OverlayPresentationState();
}

class _OverlayPresentationState extends State<_OverlayPresentation> {
  static const _channel = MethodChannel('edna/game-overlay');
  final _boundary = GlobalKey();
  bool _presenting = false;
  bool _pending = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows) {
      WidgetsBinding.instance.addPostFrameCallback(_afterFrame);
    }
  }

  void _afterFrame(final Duration timestamp) {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback(_afterFrame);
    _pending = true;
    if (!_presenting) unawaited(_present());
  }

  Future<void> _present() async {
    _presenting = true;
    try {
      while (mounted && _pending) {
        _pending = false;
        final context = _boundary.currentContext!;
        final boundary = context.findRenderObject()! as RenderRepaintBoundary;
        if (!boundary.hasSize || boundary.size.isEmpty) continue;
        final image = await boundary.toImage(
          pixelRatio: View.of(context).devicePixelRatio,
        );
        try {
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          if (mounted && data != null) {
            await _channel.invokeMethod<void>('present', [
              image.width,
              image.height,
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            ]);
          }
        } finally {
          image.dispose();
        }
      }
    } on PlatformException catch (error) {
      debugPrint('Presenting game overlay: $error');
    } finally {
      _presenting = false;
    }
  }

  @override
  Widget build(final BuildContext context) => Platform.isWindows
      ? RepaintBoundary(key: _boundary, child: widget.child)
      : widget.child;
}
