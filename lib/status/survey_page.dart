import 'dart:async';
import 'dart:math' as math;

import 'package:edna/colonisation/construction_points.dart';
import 'package:edna/colonisation/colonisation_commands.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/colony_planner.dart';
import 'package:edna/colonisation/system_shopping_panel.dart';
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/exploration/bio_signal_details.dart';
import 'package:edna/exploration/honk_model.dart' show HonkPrediction;
import 'package:edna/exploration/survey_options.dart';
import 'package:edna/exploration/survey_route.dart';
import 'package:edna/exploration/survey_system_signal.dart';
import 'package:edna/exploration/survey_tracker.dart';
import 'package:edna/exploration/survey_value.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show pageRequest;
import 'package:edna/pilot_activity.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/status/edsm_body_status.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/survey_options_panel.dart';
import 'package:edna/status/survey_tags.dart';
import 'package:edna/system_map/body_details.dart';
import 'package:edna/system_map/system_bodies_panel.dart';
import 'package:edna/system_map/system_body.dart';
import 'package:edna/system_map/system_editor.dart';
import 'package:edna/system_map/system_info.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/icarus_icons.dart';
import 'package:edna/widgets/animated_order_column.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

/// Temporary entry point for pilots who still open Activities → Exploration.
class SurveyPage extends StatelessWidget {
  const SurveyPage({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 20,
          children: [
            Text(
              tr(
                'This page will be removed soon. The exploration tools have moved to the System Map. Select Exploration in the title bar to show them.',
              ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            FilledButton(
              onPressed: () {
                EdnaAppSettings().pilotActivity = PilotActivity.exploration;
                pageRequest.value = 'system_map';
              },
              child: Text(
                tr('Switch to Exploration activity and open system map'),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Shared system map with optional exploration controls and survey panels.
class SurveyView extends StatefulWidget {
  const SurveyView({
    super.key,
    required this.survey,
    this.status,
    this.systemMap,
    this.bodyPrediction,
    this.search,
    this.bodyRequest,
    this.onNews,
    this.live = true,
    this.exploration = true,
    this.sites = const [],
    this.colonising = false,
    this.colonyOwned = false,
  });

  final SystemSurvey survey;
  final Status? status;
  final SystemMap? systemMap;
  final HonkPrediction? bodyPrediction;
  final Widget? search;
  final BodyRequest? bodyRequest;
  final VoidCallback? onNews;
  final bool live;
  final bool exploration;
  final List<ConstructionDepot> sites;

  final bool colonising;
  final bool colonyOwned;

  @override
  State<SurveyView> createState() => _SurveyViewState();
}

class _SurveyViewState extends State<SurveyView> {
  bool _shopping = false;
  bool _info = false;

  SurveyOptions _options = EdnaAppSettings().surveyOptions;
  // The same button moves between the diagram and Orrery toolbars.
  final _optionsAnchor = GlobalKey();
  final _optionsMenu = OverlayPortalController();
  SurveyRoute? _route;
  List<SystemBody> _stops = const [];
  Timer? _routeClock;

  @override
  void dispose() {
    _routeClock?.cancel();
    super.dispose();
  }

  void _clearRoute() {
    _routeClock?.cancel();
    _routeClock = null;
    _route = null;
    _stops = const [];
  }

  // Replan immediately after scans and filter changes, but never on each
  // status update or animation frame. Flight planning always uses real time.
  void _planRoute(SystemMap map, int? origin, List<SystemBody> pending) {
    if (_route?.matches(map, origin, pending) == true) return;
    _clearRoute();
    if (pending.isEmpty) return;
    final route = _route = SurveyRoute(map, origin, pending);
    _stops = route.at(DateTime.now().toUtc());
    if (!route.canReorder) return;
    _routeClock = Timer.periodic(const Duration(seconds: 5), (_) {
      final approximate = route.approximate;
      final next = route.at(DateTime.now().toUtc());
      if (approximate != route.approximate || !listEquals(next, _stops)) {
        setState(() => _stops = next);
      }
    });
  }

  void _updateOptions(SurveyOptions next) {
    setState(() => _options = next);
    EdnaAppSettings().surveyOptions = next;
  }

  Future<void> _setClaim(String address, bool claimed) async {
    try {
      await ColonisationCommands.instance.run(ColonisationOp.setClaim, {
        'address': address,
        'claimed': claimed,
      });
    } on Object {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(tr('Could not update system ownership.'))),
        );
      }
    }
  }

  @override
  Widget build(final BuildContext context) {
    final survey = widget.survey;
    if (survey.isEmpty) {
      _clearRoute();
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            tr('Jump to a system: its survey starts here.'),
            key: const ValueKey('survey-empty'),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final map = widget.systemMap;
    final current = map != null && survey.matchesMap(map) ? map : null;
    return ColonyPlanner(
      map: widget.colonising && widget.colonyOwned ? current : null,
      fid: SessionStorage().cmdr?.fid,
      sites: widget.sites,
      builder: (planner) => _bodies(context, survey, current, planner),
    );
  }

  Widget _bodies(
    BuildContext context,
    SystemSurvey survey,
    SystemMap? map,
    ColonyPlannerState? planner,
  ) {
    final manageColony = widget.colonising && widget.colonyOwned;
    final info = _info && map != null
        ? (double width) => Builder(
            key: ValueKey(map.addressKey ?? map.name),
            builder: (context) => SystemInfoDialog(
              detailsWidth: width,
              map: planner?.projection.calculated ?? map,
              showColonyStats: manageColony,
              onClose: () => setState(() => _info = false),
              onStation: (station) =>
                  BodyDetailsOverlay.openStation(context, station.marketId),
            ),
          )
        : null;
    final systemTools = [
      if (map != null)
        IconButton(
          key: const ValueKey('system-info'),
          tooltip: tr('System information'),
          icon: const Icon(Icons.info_outline),
          color: _info ? Colors.white : null,
          onPressed: () => setState(() => _info = !_info),
        ),
      if (widget.onNews != null)
        IconButton(
          key: const ValueKey('system-local-news'),
          tooltip: tr('Local News'),
          icon: const Icon(Icons.newspaper),
          onPressed: widget.onNews,
        ),
      if (map != null)
        SystemEditButton(map.journalOnly, key: const ValueKey('system-edit')),
    ];
    final liveSignals = widget.live
        ? survey.systemSignals
        : const <SurveySystemSignal>[];
    final session = SessionStorage();
    final saved = session.carrier;
    final liveCarrier = session.carrierTracker.state;
    // Snapshots written before orbit tracking have only the system name.
    final carrier =
        saved.orbit == null &&
            saved.id != null &&
            saved.id == liveCarrier.id &&
            saved.system == liveCarrier.system
        ? saved.copyWith(orbit: liveCarrier.orbit)
        : saved;
    final carriers = liveSignals.where((signal) => signal.isCarrier).toList();
    Widget? signalPanel(Key systemKey) {
      if (liveSignals.isEmpty) return null;
      final known = {
        if (map != null)
          for (final station in map.stations) station.name.toLowerCase(),
        for (final site in widget.sites)
          if (site.siteName case final name?) name.toLowerCase(),
      };
      final signals = [
        for (final signal in liveSignals)
          if ((!widget.colonising || signal.isFacility) &&
              !signal.listedInPanel(known))
            signal,
      ];
      if (signals.isEmpty) return null;
      return _SystemSignals(
        systemKey: systemKey,
        signals: signals,
        title: widget.colonising
            ? tr('Installations to visit')
            : tr('Interesting signals'),
      );
    }

    if (!widget.exploration && map != null) {
      _clearRoute();
      final address = map.addressKey;
      return SystemBodiesPanel(
        key: const ValueKey('survey-bodies'),
        map: planner?.projection.display ?? map,
        status: widget.status,
        topCenter: widget.search,
        topRight: planner == null
            ? null
            : ConstructionBalance(planner.projection.points),
        info: info,
        bodyRequest: widget.bodyRequest,
        carriers: carriers,
        ownCarrier: carrier,
        sites: widget.sites,
        leftPanel: widget.colonising
            ? AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeOutCubic,
                transitionBuilder: (child, animation) => ClipRect(
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(-1, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: _shopping
                    ? SystemShoppingPanel(
                        key: ValueKey(map.addressKey ?? map.name),
                        system: map.name,
                        address: map.addressKey,
                        colonies: SessionStorage().colonisation,
                        supplies: SessionStorage().constructionSupplies,
                        onClose: () => setState(() => _shopping = false),
                      )
                    : null,
              )
            : null,
        colonising: widget.colonising,
        manageColony: manageColony,
        editClassification: widget.colonyOwned,
        bottomRight: widget.colonising
            ? signalPanel(ValueKey(address ?? map.name))
            : null,
        surveyBodies: [
          for (final body in survey.bodies)
            body.predictedSpecies.isEmpty
                ? body
                : body.copyWith(predictedSpecies: const []),
        ],
        extraTools: systemTools,
        colonyTools: [
          if (widget.colonising)
            IconButton(
              key: const ValueKey('system-claim'),
              tooltip: widget.colonyOwned
                  ? tr('Unclaim system')
                  : tr('Claim system'),
              icon: Icon(widget.colonyOwned ? Icons.flag : Icons.flag_outlined),
              color: widget.colonyOwned ? Colors.white : null,
              onPressed:
                  address == null ||
                      SessionStorage().cmdr?.fid?.isNotEmpty != true
                  ? null
                  : () => _setClaim(address, !widget.colonyOwned),
            ),
          if (planner != null) planner.button(),
          if (planner != null) planner.plansButton(),
          if (widget.colonising)
            IconButton(
              tooltip: tr('Shopping list'),
              icon: const Icon(Icons.shopping_cart_outlined),
              color: _shopping ? Colors.white : null,
              onPressed: () => setState(() => _shopping = !_shopping),
            ),
        ],
      );
    }
    final s = map == null
        ? survey
        : survey.withMapTargets(map, options: _options);
    final orbitalBodies =
        map?.bodies.where(
          (final body) =>
              body.kind == BodyKind.barycentre || body.countsForDiscovery,
        ) ??
        const <SystemBody>[];
    final orbitalById = {
      for (final body in orbitalBodies)
        if (body.countsForDiscovery && body.id != null) body.id: body,
    };
    final orbitalByName = {for (final body in orbitalBodies) body.name: body};
    SystemBody? orbitalFor(SurveyBody b) =>
        orbitalById[b.id] ?? orbitalByName[b.name];
    // Signals can precede the scan. Show their known facts in the lists,
    // but do not count them as a discovered planet until a scan arrives.
    SystemBody detailsFor(SurveyBody b) =>
        orbitalFor(b) ??
        SystemBody(
          id: b.id,
          name: b.name,
          kind: b.star ? BodyKind.star : BodyKind.planet,
          subType: b.subType,
          distanceLs: b.distanceLs,
          landable: b.landable,
          wasMapped: b.wasMapped,
          scannedByPlayer: b.scanned,
        );
    final bodies = [
      ...orbitalBodies,
      for (final body in s.bodies)
        if (body.scanned && orbitalFor(body) == null) detailsFor(body),
    ];
    final surveyById = {for (final body in s.bodies) body.id: body};
    final surveyByName = {for (final body in s.bodies) body.name: body};
    var found = 0, listed = 0, known = 0;
    for (final body in bodies) {
      if (!body.countsForDiscovery) continue;
      known++;
      if (body.knownToEdsm) listed++;
      if (hasBodyScan(body, surveyById[body.id] ?? surveyByName[body.name])) {
        found++;
      }
    }
    // The EDSM count is useful before the honk, but only the game can
    // confirm completion of the commander's FSS scan.
    final mapComplete = map?.allBodiesFound == true;
    final total = s.bodyCount ?? (mapComplete ? map?.bodyCount : null);
    final fssDone =
        s.allFound || mapComplete || (total != null && found >= total);
    final payout = SurveyPayout.estimate(s, map);
    var interesting = s.interestingBodies(
      _options,
      sourceFor: orbitalFor,
      bioSignalValues: (id) => payout.bioByBody[id]?.signalMaxima,
    );
    if (_options.sort == SurveySort.route && map != null) {
      final pending = {
        for (final body in interesting)
          if (!body.targetDone) ?orbitalFor(body): body,
      };
      _planRoute(map, s.lastMappedBodyId, pending.keys.toList());
      final ordered = {for (final stop in _stops) ?pending[stop]};
      // Undated targets keep their natural order ahead of completed ones.
      interesting = [
        ...ordered,
        ...interesting.where((b) => !ordered.contains(b)),
      ];
    } else {
      _clearRoute();
    }
    final reported = s.bodyCount ?? map?.bodyCount;
    final edsmStatus = edsmBodyStatus(
      map?.edsm ?? EdsmStatus.unknown,
      listed,
      known,
      reported,
    );
    final bioTargets = s.bioTargets;
    final systemKey = ValueKey(s.address ?? s.system);
    final awaitingHonk = !s.honked && !fssDone;
    final progress = awaitingHonk
        ? const _HonkPrompt()
        : _ScanProgress(
            scanned: fssDone ? total ?? found : found,
            total: total,
            signalsFound: s.signalsFound,
            signalTotal: widget.live ? s.nonBodyCount : null,
            complete: fssDone,
          );
    return SystemBodiesPanel(
      key: const ValueKey('survey-bodies'),
      map: SystemMap(
        name: s.system!,
        address: s.address ?? map?.address,
        addressKey: map?.addressKey,
        reserveLevel: map?.reserveLevel,
        approachedBody: map?.approachedBody,
        stations: map?.stations ?? const [],
        bodies: bodies,
        bodyCount: reported,
        edsm: map?.edsm ?? EdsmStatus.unknown,
        allBodiesFound: mapComplete,
      ),
      status: widget.status,
      editClassification: widget.colonyOwned,
      flightRoute: _stops,
      carriers: carriers,
      ownCarrier: carrier,
      topCenter: widget.search,
      info: info,
      bodyRequest: widget.bodyRequest,
      surveyBodies: s.bodies,
      showSurveyProgress: widget.exploration,
      extraTools: [
        OverlayPortal.overlayChildLayoutBuilder(
          key: _optionsAnchor,
          controller: _optionsMenu,
          overlayChildBuilder: (context, info) => SurveyOptionsPanel(
            button: MatrixUtils.transformRect(
              info.childPaintTransform,
              Offset.zero & info.childSize,
            ),
            options: _options,
            onChanged: _updateOptions,
            onClose: _optionsMenu.hide,
          ),
          child: IconButton(
            tooltip: tr('Exploration options'),
            icon: const Icon(Icons.tune),
            onPressed: _optionsMenu.toggle,
          ),
        ),
        ...systemTools,
      ],
      topLeft: KeyedSubtree(
        key: const ValueKey('survey-hero'),
        child: progress,
      ),
      topRight: awaitingHonk && payout.potential.high == 0
          ? const SizedBox.shrink()
          : _SurveyValues(key: const ValueKey('survey-values'), payout: payout),
      topRightNotice: edsmStatus == null
          ? null
          : Text(
              edsmStatus,
              key: const ValueKey('survey-edsm'),
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: EdnaTheme.textMediumEmphasis,
              ),
            ),
      notice: switch (widget.bodyPrediction) {
        final prediction? when s.honked && !fssDone => ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: _BodyPredictions(prediction),
        ),
        _ => null,
      },
      bottomLeft: interesting.isEmpty
          ? null
          : _Targets(
              key: const ValueKey('survey-map'),
              title: tr('Interesting bodies'),
              sort: _options.sort,
              onSort: (sort) => _updateOptions(_options.withSort(sort)),
              approximateRoute: _route?.approximate == true,
              count: interesting.where((b) => b.targetDone).length,
              systemKey: systemKey,
              rows: _interestingRows(context, interesting, s, detailsFor),
            ),
      aboveBottomRight: bioTargets.isEmpty
          ? null
          : _Targets(
              key: const ValueKey('survey-bio'),
              title: tr('Exobiology'),
              count: bioTargets.where((b) => b.bioDone).length,
              systemKey: systemKey,
              rows: [
                for (final b in bioTargets)
                  _TargetRow(
                    key: ValueKey('survey-bio-${b.id}'),
                    body: b,
                    details: detailsFor(b),
                    done: b.bioDone,
                    child: _BioTarget(body: b, system: s),
                  ),
              ],
            ),
      bottomRight: signalPanel(systemKey),
    );
  }
}

String _ls(final double? ls) =>
    ls == null ? '' : tr('{ls} ls', {'ls': formatNumber(ls.round())});

// --- Honk ---

const _progressDiameter = 88.0;

/// The values of the survey: a readout, in the lettering of numbers.
final _progressValueStyle = EdnaTheme.numbers(fontSize: EdnaTheme.fontTitle);

/// Whole-system estimates while the FSS survey is still in progress.
class _BodyPredictions extends StatelessWidget {
  const _BodyPredictions(this.prediction);

  final HonkPrediction prediction;

  @override
  Widget build(BuildContext context) {
    // Each outcome has its own display, orange and green thresholds.
    // Rare variants can qualify even when the general estimate is hidden.
    final scores = [
      (tr('Earth-like world'), prediction.elw, .02, .03, .05),
      (tr('Terraformable planet'), prediction.terraformable, .30, .50, .65),
      (tr('Water world'), prediction.water, .15, .25, .35),
      if (prediction.ammonia case final score?)
        (tr('Ammonia world'), score, .03, .05, .08),
      if (prediction.ringedElw case final score?)
        (tr('Ringed Earth-like world'), score, .001, .003, .005),
      if (prediction.elwMoon case final score?)
        (tr('Earth-like moon'), score, .001, .003, .005),
    ].where((p) => p.$2 >= p.$3).toList()..sort((a, b) => b.$2.compareTo(a.$2));
    if (scores.isEmpty) return const SizedBox.shrink();
    const shadows = [Shadow(color: Colors.black, blurRadius: 3)];
    return FittedBox(
      key: const ValueKey('survey-body-prediction'),
      alignment: Alignment.bottomLeft,
      fit: BoxFit.scaleDown,
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            _OverlayHeading(tr('Body prediction')),
            for (final (label, score, minimum, highlighted, strong) in scores)
              MergeSemantics(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  spacing: 16,
                  children: [
                    Text(
                      label,
                      softWrap: false,
                      style: const TextStyle(
                        fontSize: EdnaTheme.fontBody,
                        height: 1.1,
                        shadows: shadows,
                      ),
                    ),
                    Text(
                      '${formatDecimal(score * 100, digits: minimum < .01 ? 2 : 1)}%',
                      softWrap: false,
                      style: EdnaTheme.numbers(
                        fontSize: EdnaTheme.fontLarge,
                        color: score >= strong
                            ? EdnaTheme.ok
                            : score >= highlighted
                            ? EdnaTheme.orange
                            : null,
                        fontWeight: FontWeight.w600,
                      ).copyWith(height: 1, shadows: shadows),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Rings going out from the ship, like the discovery scanner's pulse.
class _HonkPrompt extends StatefulWidget {
  const _HonkPrompt();

  @override
  State<_HonkPrompt> createState() => _HonkPromptState();
}

class _HonkPromptState extends State<_HonkPrompt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse
        ..stop()
        ..value = 0.5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => _ProgressHeader(
    key: const ValueKey('survey-honk'),
    circles: [
      SizedBox.square(
        dimension: _progressDiameter,
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (final context, child) => CustomPaint(
            painter: _PulsePainter(_pulse.value, EdnaTheme.orange),
            child: child,
          ),
          child: Center(
            child: Icon(Icons.campaign, size: 28, color: EdnaTheme.orange),
          ),
        ),
      ),
    ],
    status: tr('Discovery scan pending'),
  );
}

class _PulsePainter extends CustomPainter {
  _PulsePainter(this.t, this.color);

  final double t;
  final Color color;

  @override
  void paint(final Canvas canvas, final Size size) {
    final center = size.center(Offset.zero);
    final maxR = size.shortestSide / 2;
    const minR = 19.0;
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1;
      canvas.drawCircle(
        center,
        minR + p * (maxR - minR),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color.withValues(alpha: (1 - p) * 0.8),
      );
    }
    canvas.drawCircle(
      center,
      minR,
      Paint()..color = color.withValues(alpha: 0.12),
    );
  }

  @override
  bool shouldRepaint(final _PulsePainter old) => old.t != t;
}

// --- FSS progress ---

class _ScanProgress extends StatelessWidget {
  const _ScanProgress({
    required this.scanned,
    required this.total,
    required this.signalsFound,
    required this.signalTotal,
    required this.complete,
  });

  final int scanned;
  final int? total;
  final int signalsFound;
  final int? signalTotal;
  final bool complete;

  @override
  Widget build(final BuildContext context) => _ProgressHeader(
    key: const ValueKey('survey-progress'),
    circles: [
      _ProgressRing(
        id: 'survey-bodies-ring',
        countKey: 'survey-count',
        label: tr('Bodies'),
        count: scanned,
        total: total,
        complete: complete,
        semantics: total == null
            ? '$scanned ${tr('bodies')}'
            : tr('{scanned} of {total} bodies', {
                'scanned': scanned,
                'total': total,
              }),
      ),
      if (signalTotal case final n? when n > 0)
        _ProgressRing(
          id: 'survey-signals-ring',
          countKey: 'survey-signals-count',
          label: tr('Signals'),
          count: signalsFound,
          total: n,
          complete: signalsFound >= n,
          semantics: tr('{scanned} of {total} signals', {
            'scanned': signalsFound,
            'total': n,
          }),
        ),
    ],
    status: complete ? null : tr('FSS scan incomplete'),
  );
}

class _ProgressRing extends StatelessWidget {
  const _ProgressRing({
    required this.id,
    required this.countKey,
    required this.label,
    required this.count,
    required this.total,
    required this.complete,
    required this.semantics,
  });

  final String id;
  final String countKey;
  final String label;
  final int count;
  final int? total;
  final bool complete;
  final String semantics;

  @override
  Widget build(BuildContext context) {
    final total = this.total;
    final fraction = total == null || total == 0
        ? (complete ? 1.0 : 0.0)
        : (count / total).clamp(0.0, 1.0);
    final color = complete ? EdnaTheme.ok : EdnaTheme.orange;
    return SizedBox.square(
      dimension: _progressDiameter,
      child: CustomPaint(
        key: ValueKey(id),
        painter: _RingPainter(
          fraction,
          color,
          EdnaTheme.panelBorder.withValues(alpha: 0.3),
          total ?? 0,
        ),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 2,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  total == null ? '$count' : '$count/$total',
                  key: ValueKey(countKey),
                  semanticsLabel: semantics,
                  style: _progressValueStyle.copyWith(
                    fontSize: EdnaTheme.fontLarge,
                    color: color,
                    height: 1.1,
                  ),
                ),
              ),
              ExcludeSemantics(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: EdnaTheme.fontSmall,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({super.key, required this.circles, this.status});

  final List<Widget> circles;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final rings = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(mainAxisSize: MainAxisSize.min, children: circles),
    );
    final message = status;
    if (message == null) return rings;
    final theme = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth / 2),
            child: rings,
          ),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Text(
                message,
                style:
                    (constraints.maxWidth < 220
                            ? theme.bodySmall
                            : theme.titleMedium)
                        ?.copyWith(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SurveyValues extends StatelessWidget {
  const _SurveyValues({super.key, required this.payout});

  final SurveyPayout payout;

  @override
  Widget build(final BuildContext context) {
    final (low: low, high: high) = payout.potential;
    final potential = switch ((low, high)) {
      (_, 0) => '—',
      _ when low == high => tr('≈ {credits}', {'credits': formatCredits(low)}),
      _ => '${formatNumber(low)} – ${formatCredits(high)}',
    };
    final label = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: EdnaTheme.textMediumEmphasis);
    Widget amount(
      final String title,
      final String key,
      final String value,
      final Color color,
    ) {
      final heading = Text(title, style: label);
      final credits = FittedBox(
        alignment: AlignmentDirectional.centerEnd,
        fit: BoxFit.scaleDown,
        child: Text(
          value,
          key: ValueKey(key),
          style: _progressValueStyle.copyWith(color: color),
        ),
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [heading, credits],
      );
    }

    return Wrap(
      alignment: WrapAlignment.end,
      spacing: 24,
      runSpacing: 6,
      children: [
        amount(
          tr('Scanned value'),
          'survey-scanned-value',
          tr('≈ {credits}', {'credits': formatCredits(payout.scanned)}),
          EdnaTheme.ok,
        ),
        amount(
          payout.partial ? tr('Known potential') : tr('Estimated total'),
          'survey-potential-value',
          potential,
          EdnaTheme.orange,
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.fraction, this.color, this.track, this.ticks);

  final double fraction;
  final Color color;
  final Color track;
  final int ticks;

  @override
  void paint(final Canvas canvas, final Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 8;
    final rect = Rect.fromCircle(center: center, radius: r);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..color = track,
    );
    if (fraction > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * fraction,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round
          ..color = color
          ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 3),
      );
    }
    // One tick per body or signal, up to where they would touch.
    if (ticks > 0 && ticks <= 80) {
      final tick = Paint()
        ..strokeWidth = 1.5
        ..color = EdnaTheme.bgBlack;
      for (var i = 0; i < ticks; i++) {
        final a = -math.pi / 2 + 2 * math.pi * i / ticks;
        final d = Offset(math.cos(a), math.sin(a));
        canvas.drawLine(center + d * (r - 5), center + d * (r + 5), tick);
      }
    }
  }

  @override
  bool shouldRepaint(final _RingPainter old) =>
      old.fraction != fraction || old.color != color || old.ticks != ticks;
}

// --- Bodies ---

class _SystemSignals extends StatelessWidget {
  const _SystemSignals({
    required this.systemKey,
    required this.signals,
    required this.title,
  });

  final String title;

  final Key systemKey;

  final List<SurveySystemSignal> signals;

  @override
  Widget build(final BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final ordered = [...signals]
      ..sort((a, b) {
        final kind = a.kind.index.compareTo(b.kind.index);
        return kind != 0
            ? kind
            : (a.name ?? a.label).toLowerCase().compareTo(
                (b.name ?? b.label).toLowerCase(),
              );
      });
    return _Targets(
      key: const ValueKey('survey-system-signals'),
      title: title,
      systemKey: systemKey,
      rows: [
        for (final signal in ordered)
          Padding(
            key: ValueKey((signal.kind, signal.id)),
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              spacing: 8,
              children: [
                Icon(
                  switch (signal.kind) {
                    SystemSignalKind.station ||
                    SystemSignalKind.installation => Icons.apartment,
                    SystemSignalKind.megaship => IcarusIcons.megaship,
                    SystemSignalKind.stellarPhenomena ||
                    SystemSignalKind.anomaly => Icons.auto_awesome,
                    _ => Icons.radar,
                  },
                  size: 15,
                  color: EdnaTheme.orange,
                ),
                Text.rich(
                  TextSpan(
                    text: signal.name ?? signal.label,
                    children: [
                      if (signal.name != null && signal.name != signal.label)
                        TextSpan(
                          text: ' · ${signal.label}',
                          style: TextStyle(color: EdnaTheme.textMediumEmphasis),
                        ),
                    ],
                  ),
                  style: theme.bodySmall,
                  softWrap: false,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _OverlayHeading extends StatelessWidget {
  const _OverlayHeading(this.title, {this.actions, this.trailing});

  final String title;
  final Widget? actions;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(bottom: 4, right: 4),
    // Separate the fixed heading from rows scrolling over the map.
    decoration: BoxDecoration(
      border: Border(bottom: EdnaTheme.frameSide(color: EdnaTheme.headingRule)),
    ),
    child: Row(
      spacing: 8,
      children: [
        Expanded(
          child: Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FittedBox(fit: BoxFit.scaleDown, child: EdnaHeading(title)),
              if (actions case final buttons?)
                FittedBox(fit: BoxFit.scaleDown, child: buttons),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Keep the title and completion count visible as the targets scroll.
class _Targets extends StatefulWidget {
  const _Targets({
    required super.key,
    required this.title,
    this.count,
    this.sort,
    this.onSort,
    this.approximateRoute = false,
    required this.systemKey,
    required this.rows,
  });

  final String title;
  final int? count;
  final SurveySort? sort;
  final ValueChanged<SurveySort>? onSort;
  final bool approximateRoute;
  final Key systemKey;
  final List<Widget> rows;

  @override
  State<_Targets> createState() => _TargetsState();
}

class _TargetsState extends State<_Targets> {
  final _horizontal = ScrollController();
  final _vertical = ScrollController();

  @override
  void dispose() {
    _horizontal.dispose();
    _vertical.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    return IntrinsicWidth(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 5, 6, 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _OverlayHeading(
              widget.title,
              actions: widget.onSort == null
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: SurveySort.values.map(_sortButton).toList(),
                    ),
              trailing: Text(
                widget.count == null
                    ? formatNumber(rows.length)
                    : '${widget.count} / ${rows.length}',
                style: EdnaTheme.numbers(
                  fontSize: EdnaTheme.fontBody,
                  color: widget.count == rows.length
                      ? EdnaTheme.ok
                      : EdnaTheme.orange,
                ),
              ),
            ),
            Flexible(child: _scrollArea(context, rows)),
          ],
        ),
      ),
    );
  }

  Widget _sortButton(SurveySort sort) {
    final (icon, tooltip) = switch (sort) {
      SurveySort.name => (Icons.sort_by_alpha, tr('Sort by name')),
      SurveySort.route => (
        Icons.route_outlined,
        widget.approximateRoute
            ? tr('Sort by flight route (approximate for large lists)')
            : tr('Sort by flight route'),
      ),
      SurveySort.value => (
        Icons.payments_outlined,
        tr('Sort by estimated value'),
      ),
    };
    return IconButton(
      tooltip: tooltip,
      isSelected: sort == widget.sort,
      icon: Icon(icon, color: EdnaTheme.orange),
      selectedIcon: Icon(icon, color: Colors.white),
      iconSize: 17,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 26, height: 24),
      style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      onPressed: () {
        if (_vertical.hasClients) _vertical.jumpTo(0);
        widget.onSort!(sort);
      },
    );
  }

  // Both thumbs belong to the viewport. Scrolling down must not move the
  // horizontal thumb out of reach, or vice versa.
  Widget _scrollArea(BuildContext context, List<Widget> rows) =>
      ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: Scrollbar(
          controller: _vertical,
          notificationPredicate: (n) => n.metrics.axis == Axis.vertical,
          thickness: 4,
          child: Scrollbar(
            controller: _horizontal,
            notificationPredicate: (n) => n.metrics.axis == Axis.horizontal,
            thumbVisibility: true,
            thickness: 4,
            child: SingleChildScrollView(
              key: widget.systemKey,
              controller: _vertical,
              child: SingleChildScrollView(
                controller: _horizontal,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(right: 8, bottom: 5),
                child: IntrinsicWidth(
                  child: AnimatedOrderColumn(children: rows),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Share the text column widths while keeping each body a single keyed row
/// for the animated sorting. The tags take up the remaining space.
List<Widget> _interestingRows(
  BuildContext context,
  List<SurveyBody> targets,
  SystemSurvey system,
  SystemBody Function(SurveyBody) detailsFor,
) {
  final rows = [
    for (final body in targets)
      (
        body: body,
        name: system.shortBodyName(body),
        type: bodyTypeLabel(body.subType ?? ''),
        details: detailsFor(body),
        tags: surveyTags(body, detailsFor(body)),
        value: switch (body.targetValue) {
          final value? => tr('≈ {credits}', {'credits': formatCredits(value)}),
          null => '',
        },
        distance: _ls(body.distanceLs),
      ),
  ];
  final nameStyle = Theme.of(
    context,
  ).textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.bold);
  final typeStyle = Theme.of(
    context,
  ).textTheme.bodySmall!.copyWith(color: EdnaTheme.textMediumEmphasis);
  final numberStyle = EdnaTheme.numbers(
    fontSize: EdnaTheme.fontBody,
    color: EdnaTheme.orange,
  );
  final painter = TextPainter(
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  );
  double width(Iterable<String> values, TextStyle style) {
    final resolved = DefaultTextStyle.of(context).style.merge(style);
    var widest = 0.0;
    for (final value in values.toSet()) {
      if (value.isEmpty) continue;
      painter.text = TextSpan(text: value, style: resolved);
      painter.layout();
      widest = math.max(widest, painter.width);
    }
    return widest.ceilToDouble();
  }

  final nameWidth = width(rows.map((r) => r.name), nameStyle);
  final typeWidth = width(rows.map((r) => r.type), typeStyle);
  final valueWidth = width(rows.map((r) => r.value), numberStyle);
  final distanceWidth = width(rows.map((r) => r.distance), numberStyle);
  final hasTags = rows.any((r) => r.tags.isNotEmpty);
  painter.dispose();

  return [
    for (final (:body, :name, :details, :type, :distance, :tags, :value)
        in rows)
      _TargetRow(
        key: ValueKey('survey-map-${body.id}'),
        body: body,
        details: details,
        done: body.targetDone,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            spacing: 10,
            children: [
              Semantics(
                label: body.star ? tr('FSS scan') : tr('Mapped'),
                checked: body.targetDone,
                readOnly: true,
                child: Icon(
                  body.targetDone
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  color: body.targetDone ? EdnaTheme.ok : EdnaTheme.orange,
                  size: 18,
                ),
              ),
              SizedBox(
                width: nameWidth,
                child: Text(name, style: nameStyle, softWrap: false),
              ),
              if (typeWidth > 0)
                SizedBox(
                  width: typeWidth,
                  child: Text(type, style: typeStyle, softWrap: false),
                ),
              if (distanceWidth > 0)
                SizedBox(
                  width: distanceWidth,
                  child: Text(
                    distance,
                    style: numberStyle.copyWith(
                      color: EdnaTheme.textMediumEmphasis,
                    ),
                    textAlign: TextAlign.end,
                    softWrap: false,
                  ),
                ),
              if (hasTags)
                Expanded(
                  child: tags.isEmpty
                      ? const SizedBox.shrink()
                      : Row(spacing: 4, children: tags),
                ),
              if (valueWidth > 0)
                SizedBox(
                  width: valueWidth,
                  child: Text(
                    value,
                    style: numberStyle,
                    textAlign: TextAlign.end,
                    softWrap: false,
                  ),
                ),
            ],
          ),
        ),
      ),
  ];
}

/// Keep the same hit area and layout while hovering, selecting and sorting.
/// Paint over the existing padding so even completed rows have a clear edge.
class _TargetRow extends StatelessWidget {
  const _TargetRow({
    required super.key,
    required this.body,
    required this.details,
    required this.done,
    required this.child,
  });

  final SurveyBody body;
  final SystemBody details;
  final bool done;
  final Widget child;

  @override
  Widget build(BuildContext context) => BodyDetails(
    body: details,
    name: details.name,
    survey: body,
    toggle: true,
    focusOnDoubleTap: true,
    highlight: (color) => Positioned.fill(
      top: 1,
      bottom: 1,
      child: IgnorePointer(
        child: DecoratedBox(
          key: const ValueKey('survey-target-highlight'),
          decoration: BoxDecoration(
            color: color.withValues(alpha: color == Colors.white ? .1 : .17),
            border: Border(left: BorderSide(color: color, width: 2)),
          ),
        ),
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.only(left: 7, right: 4),
      child: Opacity(opacity: done ? .55 : 1, child: child),
    ),
  );
}

class _BioTarget extends StatelessWidget {
  const _BioTarget({required this.body, required this.system});

  final SurveyBody body;
  final SystemSurvey system;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          spacing: 6,
          children: [
            Text(
              system.shortBodyName(body),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            bioTag(body),
          ],
        ),
        BioSignalDetails(body: body),
      ],
    ),
  );
}
