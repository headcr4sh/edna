import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/galaxy_stars.dart' show GalaxyStars;
import 'package:edna/galaxy_map/view/annotations.dart' show galaxyPlayerColor;
import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/network/protocol.dart' show DataKind, Protocol;
import 'package:edna/player_journal/status.dart' show GuiFocus;
import 'package:edna/status/galaxy_map_page.dart' show GalaxyMapView;
import 'package:edna/version.dart' show ednaVersion;
import 'package:edna/widgets/cobra_wireframe.dart' show CobraWireframe;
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
  int _revision = 0;
  ({Process process, int revision})? _worker;
  Future<void> _transition = Future.value();
  String? _state;

  Process? get _activeProcess =>
      _worker?.revision == _revision ? _worker?.process : null;

  void configure({
    required final bool enabled,
    required final GuiFocus focus,
    final GalaxySystem? current,
  }) {
    if (!supported) return;
    if (enabled != _enabled) {
      _enabled = enabled;
      final revision = ++_revision;
      // Let the old window disappear before a new helper attaches to Elite.
      // A quick off/on/off may already have superseded a queued start.
      unawaited(
        _transition = _transition.then((_) async {
          if (!enabled) {
            await _stop();
          } else if (revision == _revision) {
            await _start(revision);
          }
        }),
      );
    }
    if (!enabled) return;
    final state = jsonEncode([
      focus.name,
      tr('E.D.N.A v{version} - OVERLAY TEST', {'version': ednaVersion}),
      _focusLabel(focus),
      if (focus == GuiFocus.rolePanel) current?.toJson(),
    ]);
    if (state != _state) {
      _state = state;
      _activeProcess?.stdin.writeln(state);
    }
  }

  Future<void> _start(final int revision) async {
    try {
      final process = await Process.start(Platform.resolvedExecutable, [
        gameOverlayArgument,
      ], environment: Platform.isLinux ? {'GDK_BACKEND': 'x11'} : null);
      _worker = (process: process, revision: revision);
      unawaited(
        process.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .forEach((line) => unawaited(_answerCatalogue(process, line))),
      );
      unawaited(
        process.stderr
            .transform(systemEncoding.decoder)
            .forEach((line) => debugPrint(line.trimRight())),
      );
      process.stdin.done.ignore();
      unawaited(
        process.exitCode.then((_) {
          if (identical(_worker?.process, process)) _worker = null;
        }),
      );
      if (revision == _revision) process.stdin.writeln(_state);
    } on ProcessException catch (error) {
      debugPrint('Starting game overlay: $error');
    }
  }

  Future<void> _stop() async {
    final process = _worker?.process;
    if (process == null) return;
    process.stdin.close().ignore();
    await process.exitCode.timeout(
      const Duration(seconds: 1),
      onTimeout: () {
        // A hung helper can otherwise leave a stale click-through window over
        // the new one. The pipe normally shuts the helper down on its own.
        process.kill(ProcessSignal.sigkill);
        return process.exitCode;
      },
    );
  }

  // The helper requests only visible catalogue cells. The main instance uses
  // its existing local database or paired server for the reads.
  Future<void> _answerCatalogue(
    final Process process,
    final String line,
  ) async {
    if (!line.startsWith(_cataloguePrefix) ||
        !identical(process, _activeProcess)) {
      return;
    }
    final request = jsonDecode(line.substring(_cataloguePrefix.length));
    if (request case [final int id, final List<Object?> cells]
        when cells.length <= Protocol.galaxyCellBatchSize &&
            cells.every((cell) => cell is int)) {
      Object? data;
      try {
        data = await RemoteData.instance.get(DataKind.galaxyStars, {
          'cells': cells,
        });
      } on Object catch (error) {
        debugPrint('Reading overlay galaxy cells: $error');
      }
      if (identical(process, _activeProcess)) {
        process.stdin.writeln(jsonEncode({'id': id, 'catalogue': data}));
      }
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

const _cataloguePrefix = 'overlay-galaxy-cells ';
typedef _OverlayState = ({
  String focus,
  String caption,
  String label,
  GalaxySystem? current,
});

/// The helper owns only a window. The parent supplies the current HUD state
/// over its stdin pipe and closing the pipe ends the helper.
void runGameOverlay() {
  final state = ValueNotifier<_OverlayState?>(null);
  var requestId = 0;
  final pending = <int, Completer<Object?>>{};
  final catalogue = GalaxyStars(
    data: RemoteData(persist: false)
      ..remote = (kind, query) async {
        final id = requestId++;
        final answer = pending[id] = Completer<Object?>();
        stdout.writeln('$_cataloguePrefix${jsonEncode([id, query['cells']])}');
        return answer.future;
      },
  );
  stdin.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
    switch (jsonDecode(line)) {
      case {'id': final int id, 'catalogue': final Object data}:
        pending.remove(id)?.complete(data);
      case {'id': final int id, 'catalogue': null}:
        pending
            .remove(id)
            ?.completeError(StateError('Galaxy catalogue unavailable'));
      case [
        final String focus,
        final String caption,
        final String label,
        ...final rest,
      ]:
        state.value = (
          focus: focus,
          caption: caption,
          label: label,
          current: GalaxySystem.tryFromJson(rest.firstOrNull),
        );
    }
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
                : _OverlayHud(state: value, catalogue: catalogue),
          ),
        ),
      ),
    ),
  );
}

class _OverlayHud extends StatelessWidget {
  const _OverlayHud({required this.state, required this.catalogue});

  final _OverlayState state;
  final GalaxyStars catalogue;

  @override
  Widget build(final BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final side = constraints.maxWidth / 5;
      final top = (constraints.maxHeight - side) / 2;
      final role = state.focus == GuiFocus.rolePanel.name;
      return Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _OverlayCorners())),
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: _OverlaySwitch(
                child: _FocusView(
                  key: ValueKey(state.focus),
                  caption: state.caption,
                  label: state.label,
                ),
              ),
            ),
          ),
          Positioned(
            top: top,
            left: 0,
            width: side,
            height: side,
            child: _OverlaySwitch(
              child: role
                  ? const _RolePanel(atLeft: true, child: CobraWireframe())
                  : null,
            ),
          ),
          Positioned(
            top: top,
            right: 0,
            width: side,
            height: side,
            child: _OverlaySwitch(
              child: role
                  ? _RolePanel(
                      atLeft: false,
                      child: GalaxyMapView(
                        hud: true,
                        current: state.current,
                        catalogue: catalogue,
                      ),
                    )
                  : null,
            ),
          ),
        ],
      );
    },
  );
}

class _OverlaySwitch extends StatelessWidget {
  const _OverlaySwitch({required this.child});
  final Widget? child;

  @override
  Widget build(final BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 220),
    switchInCurve: Curves.easeOut,
    switchOutCurve: Curves.easeIn,
    child: child,
  );
}

class _RolePanel extends StatelessWidget {
  const _RolePanel({required this.atLeft, required this.child});
  final bool atLeft;
  final Widget child;
  static const _edge = BorderSide(color: galaxyPlayerColor, width: 2);

  @override
  Widget build(final BuildContext context) {
    // The X11 Flutter host multiplies premultiplied alpha once more. Send the
    // square root here to get 75% in the composited Role Panel background.
    final alpha = Platform.isLinux ? math.sqrt(.75) : .75;
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xff080d12).withValues(alpha: alpha),
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(
            top: _edge,
            bottom: _edge,
            left: atLeft ? BorderSide.none : _edge,
            right: atLeft ? _edge : BorderSide.none,
          ),
        ),
        child: Theme(
          data: theme.copyWith(
            colorScheme: theme.colorScheme.copyWith(
              primary: const Color(0xffff9700),
            ),
          ),
          child: SizedBox.expand(child: child),
        ),
      ),
    );
  }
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
