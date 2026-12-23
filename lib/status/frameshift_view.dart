import 'dart:math' as math;

import 'package:edna/carrier/carrier_transit.dart';
import 'package:edna/exploration/hyperspace_leg.dart';
import 'package:edna/exploration/jump_exploration.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/ship/ship_fuel.dart';
import 'package:edna/ship/ship_hull.dart' show hullEstimateHint;
import 'package:edna/ship/ship_model.dart' show ShipLoadout;
import 'package:edna/status/edsm_body_status.dart';
import 'package:edna/status/frameshift_route.dart';
import 'package:edna/system_map/system_body.dart'
    show EdsmStatus, starClassName;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/window/overlay_panel.dart';
import 'package:material_ui/material_ui.dart';

/// Only computed readouts cross the overlay pipe, never the full loadout.
class JumpHudData {
  const JumpHudData(
    this.leg, {
    this.exploration,
    required this.showExploration,
    this.fuel,
    this.capacity,
    this.hull,
    this.estimatedHull = false,
    this.integrity,
    this.lowFuel = false,
    this.scoop = false,
    this.projected,
    this.maximum,
    this.current,
    this.laden,
    this.unladen,
  });

  final HyperspaceLeg leg;
  final JumpExploration? exploration;
  final bool showExploration;
  final double? fuel, capacity, hull, integrity, projected;
  final double? maximum, current, laden, unladen;
  final bool estimatedHull, lowFuel, scoop;

  factory JumpHudData.capture({
    required HyperspaceLeg leg,
    required Status status,
    required bool showExploration,
    ShipLoadout? ship,
    double? fuelCapacity,
    JumpExploration? exploration,
  }) {
    if (leg.carrier != null ||
        leg.taxi ||
        status.inTaxi ||
        status.telepresenceMulticrew) {
      return JumpHudData(
        leg,
        exploration: exploration,
        showExploration: showExploration,
      );
    }
    final fuel = status.online ? status.fuelMain : null;
    final scoop =
        ship?.modules.any(
          (m) =>
              m.item.toLowerCase().contains('int_fuelscoop_') &&
              m.on != false &&
              (m.health ?? 1) > 0,
        ) ??
        false;
    final ranges = estimateJumpRanges(
      ship,
      fuel: fuel,
      cargo: status.cargoTons,
    );
    return JumpHudData(
      leg,
      exploration: exploration,
      showExploration: showExploration,
      fuel: fuel,
      capacity: ship?.fuelMain ?? fuelCapacity,
      lowFuel: status.online && status.lowFuel,
      scoop: scoop,
      hull: ship?.hullHealth,
      estimatedHull: ship?.hullHealthEstimated == true,
      integrity: ship?.frameShiftDrive?.health,
      maximum: ranges.maximum,
      current: ranges.current,
      laden: ranges.laden,
      unladen: ranges.unladen,
      projected: scoop && leg.scoopable == true && leg.nextScoopable == false
          ? estimateFuelAfterTwoJumps(
              ship: ship,
              fuel: fuel,
              cargo: status.cargoTons,
              currentDistance:
                  leg.distanceLy ?? exploration?.catalogueDistanceLy,
              nextDistance: leg.nextDistanceLy,
            )
          : null,
    );
  }

  Map<String, Object?> toJson() => {
    'leg': leg.toJson(),
    'showExploration': showExploration,
    'exploration': ?exploration?.toJson(),
    'fuel': ?fuel,
    'capacity': ?capacity,
    'hull': ?hull,
    'estimatedHull': estimatedHull,
    'integrity': ?integrity,
    'lowFuel': lowFuel,
    'scoop': scoop,
    'projected': ?projected,
    'maximum': ?maximum,
    'current': ?current,
    'laden': ?laden,
    'unladen': ?unladen,
  };

  static JumpHudData? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final leg = HyperspaceLeg.tryFromJson(json['leg']);
    if (leg == null) return null;
    double? value(String name) => (json[name] as num?)?.toDouble();
    return JumpHudData(
      leg,
      showExploration: json['showExploration'] == true,
      exploration: JumpExploration.tryFromJson(json['exploration']),
      fuel: value('fuel'),
      capacity: value('capacity'),
      hull: value('hull'),
      estimatedHull: json['estimatedHull'] == true,
      integrity: value('integrity'),
      lowFuel: json['lowFuel'] == true,
      scoop: json['scoop'] == true,
      projected: value('projected'),
      maximum: value('maximum'),
      current: value('current'),
      laden: value('laden'),
      unladen: value('unladen'),
    );
  }
}

/// Centre both rails independently and leave the middle free for the game.
class JumpHud extends StatelessWidget {
  const JumpHud(this.data, {super.key});
  final JumpHudData data;

  @override
  Widget build(BuildContext context) {
    final leg = data.leg;
    final carrier = leg.carrier;
    final distance = leg.distanceLy ?? data.exploration?.catalogueDistanceLy;
    final forecast = carrier?.forecast(distance);
    final share = fuelTankShare(data.fuel, data.capacity);
    final projected = data.projected;
    final scoopBeforeNext =
        projected != null &&
        needsRefuelling(
          lowFuel: false,
          tankShare: fuelTankShare(projected, data.capacity),
        );
    final exploration = _JumpExplorationPanel(
      data.exploration ?? const JumpExploration(),
    );
    final details = [
      if (leg.itinerary.isEmpty) ...[
        if (leg.origin case final origin?) _JumpFact(tr('Departure'), origin),
        _JumpFact(tr('Arrival'), leg.destination, highlight: true),
      ],
      if (distance != null || forecast != null)
        _JumpFact(
          distance == null ? tr('Assumed jump distance') : tr('Jump distance'),
          tr('{distance} ly', {
            'distance': formatDecimal(distance ?? forecast!.distance),
          }),
        ),
      if (forecast != null) ...[
        _CarrierRangeDetail(tr('Range on depot'), forecast.depotRange),
        if (forecast.withReserves case final range?)
          _CarrierRangeDetail(tr('Range with reserves'), range),
      ],
      if (leg.arrivalStarClass case final code?)
        _JumpFact(tr('Arrival star'), tr(starClassName(code))),
      if (leg.scoopable case final canScoop?)
        _JumpFact(
          tr('Fuel scoop'),
          canScoop ? tr('Scoopable') : tr('Not scoopable'),
          color: canScoop ? EdnaTheme.ok : null,
        ),
    ];
    final Widget? warning;
    if (carrier != null && forecast?.depotRange.jumps == 0) {
      warning = FuelWarning(
        title: tr('Refill the Tritium depot on arrival'),
        detail: tr('The depot may not cover another {distance} ly jump.', {
          'distance': formatDecimal(carrier.jumpLimit),
        }),
      );
    } else if (scoopBeforeNext) {
      warning = FuelWarning(
        title: tr('Scoop fuel before the next jump'),
        detail: tr(
          'About {fuel} t left after the next jump. Its arrival star cannot be scooped.',
          {'fuel': formatDecimal(projected, digits: 1)},
        ),
        source: tr(
          'Fuel estimate from the jump distances, FSD and loaded ship mass.',
        ),
      );
    } else if (needsRefuelling(lowFuel: data.lowFuel, tankShare: share)) {
      warning = FuelWarning.lowTank((
        fuel: data.fuel,
        capacity: data.capacity,
      ), scoop: leg.scoopable == true && data.scoop);
    } else {
      warning = null;
    }
    final left = [
      if (carrier != null)
        _CarrierFuelPanel(carrier, forecast)
      else ...[
        _JumpShipStatus(data, share),
        if (data.showExploration) exploration,
      ],
    ];
    final right = [
      if (details.isNotEmpty)
        _JumpPanel(
          title: carrier == null
              ? tr('Hyperspace jump')
              : tr('Fleet Carrier jump'),
          children: [
            if (carrier != null && carrier.label.isNotEmpty)
              Text(carrier.label, style: OverlayStyle.panelBody),
            ...details,
          ],
        ),
      if (carrier != null && data.showExploration) exploration,
    ];
    return LayoutBuilder(
      builder: (context, bounds) {
        final width = math.min(380.0, bounds.maxWidth * .35);
        final centerWidth = math.max(0.0, bounds.maxWidth - 2 * width - 16);
        // Scale a whole column down if necessary. A click-through HUD cannot scroll.
        Widget rail(
          List<Widget> items,
          Alignment alignment, {
          bool route = false,
        }) => Align(
          alignment: alignment,
          child: SizedBox(
            width: width,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                Flexible(
                  fit: FlexFit.loose,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: math.max(width, 324.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 8,
                        children: items,
                      ),
                    ),
                  ),
                ),
                if (route)
                  Flexible(
                    flex: 3,
                    child: FrameshiftRoute(leg: leg, jumpRange: data.maximum),
                  ),
              ],
            ),
          ),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            if (warning != null)
              Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  width: centerWidth,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: centerWidth.clamp(324.0, 520.0),
                      child: warning,
                    ),
                  ),
                ),
              ),
            rail(left, Alignment.centerLeft),
            rail(right, Alignment.centerRight, route: leg.itinerary.isNotEmpty),
          ],
        );
      },
    );
  }
}

typedef LowTank = ({double? fuel, double? capacity});

LowTank? cockpitFuelWarning(Status status, double? capacity) {
  if (!status.online ||
      !status.inMainShip ||
      status.inTaxi ||
      status.telepresenceMulticrew) {
    return null;
  }
  final fuel = status.fuelMain;
  return needsRefuelling(
        lowFuel: status.lowFuel,
        tankShare: fuelTankShare(fuel, capacity),
      )
      ? (fuel: fuel, capacity: capacity)
      : null;
}

class FuelWarning extends StatefulWidget {
  factory FuelWarning.lowTank(LowTank tank, {bool scoop = false}) =>
      FuelWarning(
        title: scoop
            ? tr('Scoop fuel on arrival')
            : tr('Refuel as soon as possible'),
        detail: fuelTankShare(tank.fuel, tank.capacity) == null
            ? tr('Fuel low')
            : tr('Fuel low: {fuel} t of {capacity} t', {
                'fuel': formatDecimal(tank.fuel!, digits: 1),
                'capacity': formatDecimal(tank.capacity!, digits: 1),
              }),
      );

  const FuelWarning({
    super.key,
    required this.title,
    required this.detail,
    this.source,
  });

  final String title;
  final String detail;
  final String? source;

  @override
  State<FuelWarning> createState() => _FuelWarningState();
}

class _FuelWarningState extends State<FuelWarning>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.value = 1;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const red = Color(0xffdf0000);
    const yellow = Color(0xffffff00);
    return Semantics(
      liveRegion: true,
      child: AnimatedBuilder(
        animation: _pulse,
        child: _content(),
        builder: (context, child) {
          final t = Curves.easeInOut.transform(_pulse.value);
          final background = Color.lerp(red, yellow, t)!;
          return DecoratedBox(
            key: const ValueKey('jump-fuel-warning'),
            decoration: BoxDecoration(
              color: background,
              border: Border.all(
                color: Color.lerp(background, Colors.white, .55)!,
                width: 3,
              ),
              boxShadow: [
                BoxShadow(
                  color: background.withValues(alpha: .85 + .15 * t),
                  blurRadius: 12 + 6 * t,
                  spreadRadius: 1 + 3 * t,
                ),
                BoxShadow(
                  color: background.withValues(alpha: .55 + .2 * t),
                  blurRadius: 24 + 32 * t,
                  spreadRadius: 8 * t,
                ),
              ],
            ),
            child: child,
          );
        },
      ),
    );
  }

  Widget _content() {
    const ink = Colors.black;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 10,
            children: [
              const Icon(Icons.local_gas_station, size: 32, color: ink),
              Flexible(
                child: Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: OverlayStyle.panelBody.copyWith(
                    color: ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          Text(
            widget.detail,
            textAlign: TextAlign.center,
            style: OverlayStyle.panelBody.copyWith(
              color: ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (widget.source case final source?)
            Text(
              source,
              textAlign: TextAlign.center,
              style: OverlayStyle.body.copyWith(color: ink),
            ),
        ],
      ),
    );
  }
}

Widget _estimateNote(String text) =>
    Text(text, style: OverlayStyle.body.copyWith(color: OverlayStyle.muted));

class _JumpPanel extends StatelessWidget {
  const _JumpPanel({super.key, this.title, required this.children});
  final String? title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => OverlayPanel(
    title: title,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: children,
      ),
    ),
  );
}

class _CarrierFuelPanel extends StatelessWidget {
  const _CarrierFuelPanel(this.carrier, this.forecast);

  final CarrierTransit carrier;
  final CarrierForecast? forecast;

  @override
  Widget build(BuildContext context) {
    String tons(int value) => tr('{tons} t', {'tons': formatNumber(value)});
    final arrival = forecast;
    final fuel = carrier.depot;
    final rows = [
      if (fuel != null) _JumpFact(tr('Departure depot'), tons(fuel)),
      if (carrier.hold case final hold?)
        _JumpFact(
          tr('Carrier cargo'),
          carrier.minimumHold ? '≥ ${formatNumber(hold)}' : formatNumber(hold),
        ),
      if (carrier.ship case final ship?)
        _JumpFact(tr('Current ship'), formatNumber(ship)),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return _JumpPanel(
      key: const ValueKey('carrier-tritium'),
      title: tr('Tritium'),
      children: [
        ...rows,
        if (arrival != null && fuel != null) ...[
          const SizedBox(height: 4),
          _JumpFact(
            tr('Estimated burn'),
            '≈ ${tons(arrival.burn)}',
            color: EdnaTheme.orange,
          ),
          _JumpFact(
            tr('Depot on arrival'),
            '≈ ${tons(arrival.remaining)}',
            highlight: true,
          ),
          const SizedBox(height: 2),
          Stack(
            children: [
              LinearProgressIndicator(
                value: fuel / 1000,
                minHeight: 6,
                color: EdnaTheme.orange.withValues(alpha: .42),
                backgroundColor: EdnaTheme.orange.withValues(alpha: .10),
              ),
              LinearProgressIndicator(
                value: arrival.remaining / 1000,
                minHeight: 6,
                color: arrival.depotRange.jumps == 0
                    ? EdnaTheme.warn
                    : EdnaTheme.orange,
                backgroundColor: Colors.transparent,
              ),
            ],
          ),
          _estimateNote(
            tr(
              'NEWP estimate using jump distance, carrier load and depot fuel.',
            ),
          ),
        ],
      ],
    );
  }
}

class _CarrierRangeDetail extends StatelessWidget {
  const _CarrierRangeDetail(this.title, this.range);

  final String title;
  final CarrierRange range;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _JumpFact(
          title,
          '≈ ${tr('{distance} ly', {'distance': formatNumber(range.ly.floor())})}',
        ),
        Text(
          range.jumps == 1
              ? tr('1 full jump')
              : tr('{count} full jumps', {'count': formatNumber(range.jumps)}),
          textAlign: TextAlign.end,
          style: OverlayStyle.body.copyWith(color: OverlayStyle.muted),
        ),
      ],
    );
  }
}

class _JumpShipStatus extends StatelessWidget {
  const _JumpShipStatus(this.data, this.tankShare);
  final JumpHudData data;
  final double? tankShare;

  @override
  Widget build(final BuildContext context) {
    final ranges = data;
    String distance(double value, {bool estimated = true}) {
      final ly = tr('{distance} ly', {'distance': formatDecimal(value)});
      return estimated ? '≈ $ly' : ly;
    }

    Widget? percent(String label, double? share, {bool estimated = false}) {
      if (share == null || !share.isFinite) return null;
      final text = '${formatDecimal(share * 100, digits: 1)}%';
      return estimated
          ? Tooltip(
              message: hullEstimateHint,
              child: _JumpFact(label, '≈ $text'),
            )
          : _JumpFact(label, text);
    }

    final facts = [
      ?percent(tr('Fuel'), tankShare),
      ?percent(tr('Hull'), data.hull, estimated: data.estimatedHull),
      ?percent(tr('FSD Integrity'), data.integrity),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (facts.isNotEmpty)
          _JumpPanel(
            key: const ValueKey('frameshift-ship'),
            title: tr('Ship condition'),
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: facts,
              ),
            ],
          ),
        if (ranges.maximum case final maximum?)
          _JumpPanel(
            key: const ValueKey('frameshift-range'),
            title: tr('Jump range'),
            children: [
              Tooltip(
                message: tr(
                  'The game reports the maximum. Other ranges are estimated from ship mass, main tank fuel and cargo, without temporary boosts. Laden and unladen assume a full tank.',
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    if (ranges.laden case final laden?)
                      _JumpFact(tr('Laden'), distance(laden)),
                    if (ranges.unladen case final unladen?)
                      _JumpFact(tr('Unladen'), distance(unladen)),
                    _JumpFact(
                      tr('Maximum'),
                      distance(maximum, estimated: false),
                    ),
                    if (ranges.current case final current?)
                      _JumpFact(
                        tr('Current'),
                        distance(current),
                        highlight: true,
                      ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _JumpExplorationPanel extends StatelessWidget {
  const _JumpExplorationPanel(this.info);

  final JumpExploration info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final cached = info.edsm == EdsmStatus.stale && info.listed > 0;
    final hasHistory = info.historyAvailable == true;
    final total = info.total;
    final status = edsmBodyStatus(
      cached ? EdsmStatus.ok : info.edsm,
      info.listed,
      info.known,
      total,
      countsOnly: true,
    );
    final facts = [
      if (status != null)
        Text(
          status,
          style: OverlayStyle.panelBody.copyWith(
            color:
                info.edsm == EdsmStatus.notKnown ||
                    (total != null && info.listed > 0 && info.listed != total)
                ? EdnaTheme.orange
                : info.edsm == EdsmStatus.ok && info.listed == total
                ? EdnaTheme.ok
                : null,
          ),
        ),
      if (cached)
        Text(
          tr('Cached EDSM data'),
          style: theme.labelSmall?.copyWith(
            color: EdnaTheme.textMediumEmphasis,
          ),
        ),
      if (info.value case final value?)
        Tooltip(
          message: tr(
            'Estimated scan and efficient mapping payouts for the bodies listed by EDSM, using community formulae. Excludes biological data.',
          ),
          child: _JumpFact(
            tr('Estimated value'),
            tr('≈ {credits}', {'credits': formatCredits(value)}),
            color: EdnaTheme.orange,
          ),
        ),
      if (hasHistory) ...[
        if (info.fssDone)
          _JumpFact(tr('FSS scan'), tr('Fully scanned'), color: EdnaTheme.ok)
        else if (info.scanned > 0 || total != null)
          _JumpFact(
            tr('Bodies scanned'),
            total == null
                ? formatNumber(info.scanned)
                : '${formatNumber(info.scanned)} / ${formatNumber(total)}',
          ),
        if (info.mappingLeft != null || info.bioLeft != null)
          Tooltip(
            message: tr(
              'Known targets only. Each biological signal needs both a Codex entry and a completed analysis.',
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                if (info.mappingLeft case final count?)
                  _JumpFact(
                    tr('Still to map'),
                    formatNumber(count),
                    color: count > 0 ? EdnaTheme.orange : null,
                  ),
                if (info.bioLeft case final count?)
                  _JumpFact(
                    tr('Bio signals left'),
                    formatNumber(count),
                    color: count > 0 ? EdnaTheme.orange : null,
                  ),
              ],
            ),
          ),
      ],
    ];
    if (facts.isEmpty && !hasHistory) return const SizedBox.shrink();
    return _JumpPanel(
      key: const ValueKey('frameshift-exploration'),
      title: tr('Exploration'),
      children: [
        if (facts.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: facts,
          ),
        if (hasHistory) ...[
          if (facts.isNotEmpty) EdnaTheme.blockGap,
          Text(switch (info.lastVisit) {
            null when info.frontierVisit => tr(
              'You have visited this system before.',
            ),
            null => tr('This is your first visit.'),
            final visit => tr('You last visited on {date} at {time}.', {
              'date': formatDate(visit),
              'time': formatClock(visit),
            }),
          }, style: OverlayStyle.body),
        ],
      ],
    );
  }
}

class _JumpFact extends StatelessWidget {
  const _JumpFact(this.label, this.value, {this.color, this.highlight = false});

  final String label;
  final String value;
  final Color? color;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final style = OverlayStyle.panelBody.copyWith(
      fontWeight: highlight ? FontWeight.w800 : null,
      color: highlight ? EdnaTheme.textHighEmphasis : null,
    );
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        children: [
          Text(label, style: style),
          Text(
            value,
            style: style.copyWith(
              fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
