import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:edna/colonisation/construction_supplies.dart'
    show ConstructionShoppingLine;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/exploration/hyperspace_leg.dart' show HyperspaceLeg;
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/galaxy_stars.dart' show GalaxyStars;
import 'package:edna/galaxy_map/nav_route_service.dart' show NavRouteService;
import 'package:edna/l10n/tr.dart' show tr, TrLocale;
import 'package:edna/network/protocol.dart' show DataKind, Protocol;
import 'package:edna/player_journal/event_record/player_journal_music_event_record.dart';
import 'package:edna/player_journal/status.dart' show GuiFocus, PlayerLocation;
import 'package:edna/station/landing_pad.dart'
    show DockingGuideAssignment, DockingGuideLayout;
import 'package:edna/status/frameshift_view.dart';
import 'package:edna/status/galaxy_map_page.dart'
    show GalaxyMapHud, GalaxyMapView;
import 'package:edna/widgets/cobra_wireframe.dart' show CobraWireframe;
import 'package:edna/window/buy_here_overlay_panel.dart';
import 'package:edna/window/docking_overlay_panel.dart';
import 'package:edna/window/overlay_panel.dart';
import 'package:edna/window/overlay_visor.dart';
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
  DateTime? _observedJumpStart;

  Process? get _activeProcess =>
      _worker?.revision == _revision ? _worker?.process : null;

  void configure({
    required final bool enabled,
    required final GuiFocus focus,
    required final bool commanderActive,
    final PlayerLocation location = PlayerLocation.unknown,
    final String? musicTrack,
    final bool debug = false,
    final OverlayAppearance appearance = defaultOverlayAppearance,
    final GalaxySystem? current,
    final JumpHudData? jump,
    final LowTank? fuelWarning,
    final bool inHyperspace = false,
    final DockingGuideAssignment? docking,
    final List<ConstructionShoppingLine> Function()? shoppingList,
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
    if (!enabled || jump == null) {
      _observedJumpStart = null;
    } else if (inHyperspace) {
      _observedJumpStart = jump.leg.startedAt;
    }
    if (!enabled) return;
    final overlayFocus = resolveFocus(
      focus,
      location,
      commanderActive: commanderActive,
      musicTrack: musicTrack,
      jump: jump?.leg,
    );
    final aboard = overlayFocus == GuiFocus.carrierJump;
    final cockpit = overlayFocus == GuiFocus.noFocus;
    final purchases = overlayFocus == GuiFocus.stationServices
        ? shoppingList?.call()
        : null;
    // The FSD flag can disappear before the journal reports the arrival.
    final flying = jump != null && jump.leg.startedAt == _observedJumpStart;
    final state = jsonEncode([
      overlayFocus.name,
      debug,
      appearance.horizontalCurvature,
      appearance.verticalCurvature,
      appearance.backgroundOpacity,
      TrLocale.language,
      if (cockpit || aboard || (debug && overlayFocus == GuiFocus.rolePanel))
        current?.toJson(),
      if (cockpit || aboard) ...[
        if (aboard || flying) jump?.toJson() else null,
        if (cockpit && !flying && fuelWarning != null)
          [fuelWarning.fuel, fuelWarning.capacity]
        else
          null,
        if (cockpit && docking != null)
          [
            docking.layout.name,
            docking.pad,
            docking.deadline?.millisecondsSinceEpoch,
          ],
      ],
      if (purchases != null && purchases.isNotEmpty)
        {
          'buyHere': [
            for (final item in purchases) [item.name, item.need],
          ],
        },
    ]);
    if (state != _state) {
      _state = state;
      _activeProcess?.stdin.writeln(state);
    }
  }

  @visibleForTesting
  static GuiFocus resolveFocus(
    final GuiFocus focus,
    final PlayerLocation location, {
    final String? musicTrack,
    final bool commanderActive = true,
    final HyperspaceLeg? jump,
  }) => switch ((musicTrack, focus, location)) {
    _ when !commanderActive => GuiFocus.mainMenu,
    ('MainMenu', _, _) => GuiFocus.mainMenu,
    _ when jump?.carrier != null => GuiFocus.carrierJump,
    (PlayerJournalMusicEventRecord.fleetCarrierManagementTrack, _, _) =>
      GuiFocus.carrierManagement,
    (_, GuiFocus.noFocus, PlayerLocation.onFoot) => GuiFocus.onFoot,
    _ => focus,
  };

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
      final routes = NavRouteService.instance.route;
      void sendRoute() {
        if (identical(process, _activeProcess)) {
          process.stdin.writeln(
            jsonEncode({'navRoute': routes.value.toJson()}),
          );
        }
      }

      unawaited(
        process.exitCode.then((_) {
          routes.removeListener(sendRoute);
          if (identical(_worker?.process, process)) _worker = null;
        }),
      );
      if (revision == _revision) {
        routes.addListener(sendRoute);
        sendRoute();
        process.stdin.writeln(_state);
      }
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

  // The helper can read visible cells or resolve the destination of a jump.
  // The main instance uses its existing local database or paired server.
  Future<void> _answerCatalogue(
    final Process process,
    final String line,
  ) async {
    if (!line.startsWith(_cataloguePrefix) ||
        !identical(process, _activeProcess)) {
      return;
    }
    final request = jsonDecode(line.substring(_cataloguePrefix.length));
    if (request case [final int id, final Map<String, Object?> query]) {
      final valid = switch (query) {
        {'cells': final List<Object?> cells} when query.length == 1 =>
          cells.length <= Protocol.galaxyCellBatchSize &&
              cells.every((cell) => cell is int),
        {'addresses': [String _]} when query.length == 1 => true,
        {'name': String _, 'unique': true} when query.length == 2 => true,
        _ => false,
      };
      Object? data;
      if (valid) {
        try {
          data = await RemoteData.instance.get(DataKind.galaxyStars, query);
        } on Object catch (error) {
          debugPrint('Reading overlay galaxy catalogue: $error');
        }
      }
      if (identical(process, _activeProcess)) {
        process.stdin.writeln(jsonEncode({'id': id, 'catalogue': data}));
      }
    }
  }

  void dispose() => configure(
    enabled: false,
    focus: GuiFocus.noFocus,
    commanderActive: false,
  );
}

String _focusLabel(final GuiFocus focus) => switch (focus) {
  GuiFocus.mainMenu => tr('Main Menu'),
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
  GuiFocus.carrierJump => tr('Fleet Carrier jump'),
  GuiFocus.carrierManagement => tr('Carrier Management'),
  GuiFocus.onFoot => tr('On foot'),
};

const _cataloguePrefix = 'overlay-galaxy ';
typedef _OverlayState = ({
  GuiFocus focus,
  bool debug,
  OverlayAppearance appearance,
  String language,
  GalaxySystem? current,
  JumpHudData? jump,
  LowTank? fuelWarning,
  DockingGuideAssignment? docking,
  List<BuyHereItem> buyHere,
});

/// The helper owns only a window. The parent supplies the current HUD state
/// over its stdin pipe and closing the pipe ends the helper.
void runGameOverlay() {
  final state = ValueNotifier<_OverlayState?>(null);
  var requestId = 0;
  final pending = <int, Completer<Object?>>{};
  final catalogue = GalaxyStars(
    data: RemoteData(persist: false)
      ..remote = (_, query) async {
        final id = requestId++;
        final answer = pending[id] = Completer<Object?>();
        stdout.writeln('$_cataloguePrefix${jsonEncode([id, query])}');
        return answer.future;
      },
  );
  stdin.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
    switch (jsonDecode(line)) {
      case {'navRoute': final Object? snapshot}:
        NavRouteService.instance.applySnapshot(snapshot);
      case {'id': final int id, 'catalogue': final Object data}:
        pending.remove(id)?.complete(data);
      case {'id': final int id, 'catalogue': null}:
        pending
            .remove(id)
            ?.completeError(StateError('Galaxy catalogue unavailable'));
      case [
        final String focus,
        final bool debug,
        final int horizontalCurvature,
        final int verticalCurvature,
        final int backgroundOpacity,
        final String language,
        ...final rest,
      ]:
        state.value = (
          focus: GuiFocus.values.byName(focus),
          debug: debug,
          appearance: (
            horizontalCurvature: horizontalCurvature,
            verticalCurvature: verticalCurvature,
            backgroundOpacity: backgroundOpacity,
          ),
          language: language,
          current: GalaxySystem.tryFromJson(rest.firstOrNull),
          jump: JumpHudData.tryFromJson(rest.length > 1 ? rest[1] : null),
          fuelWarning: switch (rest) {
            [_, _, [final num? fuel, final num? capacity], ...] => (
              fuel: fuel?.toDouble(),
              capacity: capacity?.toDouble(),
            ),
            _ => null,
          },
          docking: switch (rest) {
            [_, _, _, [final String layout, final int pad, final int? deadline]]
                when DockingGuideLayout.values.byName(layout).hasPad(pad) =>
              (
                layout: DockingGuideLayout.values.byName(layout),
                pad: pad,
                deadline: deadline == null
                    ? null
                    : DateTime.fromMillisecondsSinceEpoch(
                        deadline,
                        isUtc: true,
                      ),
              ),
            _ => null,
          },
          buyHere: switch (rest) {
            [{'buyHere': final List<Object?> items}] => [
              for (final item in items)
                if (item case [final String name, final int need])
                  (name: name, need: need),
            ],
            _ => const [],
          },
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
            builder: (context, value, _) {
              if (value == null) return const SizedBox.expand();
              TrLocale.language = value.language;
              return _OverlayHud(state: value, catalogue: catalogue);
            },
          ),
        ),
      ),
    ),
  );
}

class _OverlayHud extends StatelessWidget {
  const _OverlayHud({required this.state, required this.catalogue});

  static const _roleGap = 20.0;
  final _OverlayState state;
  final GalaxyStars catalogue;

  Widget _map(final GalaxyMapHud hud, {final HyperspaceLeg? jump}) =>
      DefaultTextStyle(
        style: OverlayStyle.body,
        child: GalaxyMapView(
          hud: hud,
          current: state.current,
          jump: jump,
          catalogue: catalogue,
        ),
      );

  Widget _roleColumn({
    required final double middleHeight,
    required final bool visible,
    required final Widget middle,
  }) {
    Widget cell(final Widget child) =>
        _OverlaySwitch(child: visible ? SizedBox.expand(child: child) : null);
    final sample = _roleSample();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: cell(sample)),
        const SizedBox(height: _roleGap),
        SizedBox(height: middleHeight, child: cell(middle)),
        const SizedBox(height: _roleGap),
        Expanded(child: cell(sample)),
      ],
    );
  }

  @override
  Widget build(final BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 2.0;
      final panelHeight = math.max(0.0, constraints.maxHeight - 2 * gap);
      final sideWidth = constraints.maxWidth / 5;
      final middleHeightLimit = panelHeight - 2 * (_roleGap + 70);
      final sideHeight = math.min(sideWidth, middleHeightLimit);
      final centreHeight = math.min(
        constraints.maxHeight * .75,
        middleHeightLimit,
      );
      final roleFits =
          sideHeight >= 56 &&
          constraints.maxWidth - 2 * (gap + _roleGap + sideWidth) >= 56;
      final showRole =
          state.debug && state.focus == GuiFocus.rolePanel && roleFits;
      final jumpWidth = math.min(constraints.maxWidth / 4, panelHeight * 8 / 5);
      final cockpit = state.focus == GuiFocus.noFocus;
      final flightPanel = switch ((state.jump, state.docking)) {
        (final jump?, _) when cockpit => Padding(
          key: const ValueKey('hyperspace-overlay-map'),
          padding: const EdgeInsets.only(top: gap),
          child: SizedBox(
            width: jumpWidth,
            height: jumpWidth * 5 / 8,
            child: OverlayPanel(
              child: _map(GalaxyMapHud.hyperspace, jump: jump.leg),
            ),
          ),
        ),
        (_, (:final layout, :final pad, :final deadline)) when cockpit =>
          Padding(
            key: const ValueKey('docking-overlay'),
            padding: const EdgeInsets.only(top: 10),
            child: DockingOverlayPanel(
              layout: layout,
              pad: pad,
              deadline: deadline,
            ),
          ),
        _ => null,
      };
      final panels = Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: OverlayOpacitySample(
              percent: state.appearance.backgroundOpacity,
              panel: flightPanel,
            ),
          ),
          Positioned.fill(
            left: gap,
            right: gap,
            top: gap,
            bottom: gap,
            child: _OverlaySwitch(
              child: switch ((state.jump, state.fuelWarning)) {
                (final jump?, _) => JumpHud(jump, key: ValueKey(state.focus)),
                (null, final tank?) when cockpit => Align(
                  alignment: Alignment.bottomCenter,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: 520,
                      child: FuelWarning.lowTank(tank),
                    ),
                  ),
                ),
                _ => null,
              },
            ),
          ),
          if (state.debug && roleFits)
            Positioned.fill(
              left: gap,
              top: gap,
              right: gap,
              bottom: gap,
              child: Row(
                children: [
                  SizedBox(
                    width: sideWidth,
                    child: _roleColumn(
                      middleHeight: sideHeight,
                      visible: showRole,
                      middle: OverlayPanel(
                        title: tr('Cobra Test'),
                        child: const SizedBox.expand(child: CobraWireframe()),
                      ),
                    ),
                  ),
                  const SizedBox(width: _roleGap),
                  Expanded(
                    child: _roleColumn(
                      middleHeight: centreHeight,
                      visible: showRole,
                      middle: _roleSample(),
                    ),
                  ),
                  const SizedBox(width: _roleGap),
                  SizedBox(
                    width: sideWidth,
                    child: _roleColumn(
                      middleHeight: sideHeight,
                      visible: showRole,
                      middle: OverlayPanel(
                        title: tr('Navigation'),
                        child: _map(GalaxyMapHud.orbit),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Positioned.fill(
            top: gap,
            right: gap,
            bottom: gap,
            left: gap,
            child: Align(
              alignment: Alignment.centerRight,
              child: _OverlaySwitch(
                child:
                    state.focus == GuiFocus.stationServices &&
                        state.buyHere.isNotEmpty
                    ? BuyHereOverlayPanel(
                        key: const ValueKey('buy-here-overlay'),
                        items: state.buyHere,
                        width: math.min(360.0, constraints.maxWidth / 3),
                      )
                    : null,
              ),
            ),
          ),
        ],
      );
      final stack = Stack(
        children: [
          Positioned.fill(
            child: OverlayVisor(
              horizontalStrength: state.appearance.horizontalCurvature,
              verticalStrength: state.appearance.verticalCurvature,
              child: panels,
            ),
          ),
          if (state.debug) ...[
            const Positioned.fill(
              child: CustomPaint(painter: _OverlayCorners()),
            ),
            Positioned(
              left: 32,
              right: 32,
              bottom: showRole
                  ? gap + (panelHeight - sideHeight - 2 * _roleGap) / 2 + 2
                  : 12,
              child: Text(
                tr('GUI Focus: {focus}', {'focus': _focusLabel(state.focus)}),
                style: OverlayStyle.body.copyWith(
                  color: OverlayStyle.cyan,
                  shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
                ),
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ],
      );
      return OverlayBackgroundOpacity(
        percent: state.appearance.backgroundOpacity,
        child: stack,
      );
    },
  );

  Widget _roleSample() => OverlayPanel(
    title: tr('Test panel'),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(13, 8, 13, 4),
      child: Text(
        tr('Lorem ipsum dolor sit amet, consectetur adipiscing elit.'),
      ),
    ),
  );
}

/// Shows [panel]; while there is none, a sample for [time] whenever the
/// opacity of the background changes to another [percent]: most of the time
/// no panel is open, and the change could not be seen.
@visibleForTesting
class OverlayOpacitySample extends StatefulWidget {
  const OverlayOpacitySample({
    super.key,
    required this.percent,
    required this.panel,
  });

  static const time = Duration(seconds: 2);

  final int percent;
  final Widget? panel;

  @override
  State<OverlayOpacitySample> createState() => _OverlayOpacitySampleState();
}

class _OverlayOpacitySampleState extends State<OverlayOpacitySample> {
  Timer? _timer;

  @override
  void didUpdateWidget(final OverlayOpacitySample oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.percent == oldWidget.percent) return;
    _timer?.cancel();
    _timer = Timer(
      OverlayOpacitySample.time,
      () => setState(() => _timer = null),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => _OverlaySwitch(
    child:
        widget.panel ??
        (_timer == null
            ? null
            : Padding(
                key: const ValueKey('opacity-sample'),
                padding: const EdgeInsets.only(top: 10),
                child: SizedBox(
                  width: 320,
                  child: OverlayPanel(
                    title: tr('Background opacity'),
                    child: Padding(
                      padding: const EdgeInsets.all(13),
                      child: Text('${widget.percent}%'),
                    ),
                  ),
                ),
              )),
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

class _OverlayCorners extends CustomPainter {
  const _OverlayCorners();

  @override
  void paint(final Canvas canvas, final Size size) {
    const lineWidth = 2.0;
    const inset = lineWidth + 1;
    final length = math.min(21.0, size.shortestSide / 2);
    final fill = Paint()..color = const Color(0xffff7700);
    for (final (x, y, dx, dy) in [
      (0.0, 0.0, 1, 1),
      (size.width, 0.0, -1, 1),
      (0.0, size.height, 1, -1),
      (size.width, size.height, -1, -1),
    ]) {
      for (final (offset, arm) in [(0.0, length), (inset, length * .75)]) {
        final origin = Offset(x + dx * offset, y + dy * offset);
        canvas.drawRect(
          Rect.fromPoints(origin, origin + Offset(dx * arm, dy * lineWidth)),
          fill,
        );
        canvas.drawRect(
          Rect.fromPoints(origin, origin + Offset(dx * lineWidth, dy * arm)),
          fill,
        );
      }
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
      : CustomPaint(painter: const _OverlayClear(), child: widget.child);
}

class _OverlayClear extends CustomPainter {
  const _OverlayClear();

  @override
  void paint(final Canvas canvas, final Size size) {
    // GTK needs a sized backing store even when the HUD has nothing to show.
    // The embedder skips transparent paint. Clear the surface explicitly;
    // the blend mode ignores the source color.
    canvas.drawColor(Colors.black, BlendMode.clear);
  }

  @override
  bool shouldRepaint(final _OverlayClear oldDelegate) => false;
}
