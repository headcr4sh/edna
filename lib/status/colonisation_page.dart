import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/cargo/cargo_model.dart' show CargoItem;
import 'package:edna/cargo/nearby_markets_list.dart';
import 'package:edna/cargo/nearby_prices.dart';
import 'package:edna/codex/codex.dart' show commodityNameOf, landingPadOf;
import 'package:edna/codex/codex_detail_page.dart' show padSize;
import 'package:edna/colonisation/colonisation_commands.dart';
import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/raven_colonial.dart';
import 'package:edna/colonisation/raven_registration_dialog.dart';
import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/service_health.dart' show ExternalService;
import 'package:edna/station/station_services.dart' show MarketItem;
import 'package:edna/galaxy_map/bookmarks.dart' show BookmarkKind;
import 'package:edna/status/bookmarks_page.dart' show BookmarkButton;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/stacked_bar.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

typedef _AssignedCargo = ({int aboard, int onCarrier});
typedef _SiteCargo = Map<String, _AssignedCargo>;
typedef _ShoppingLine = ({String name, MarketItem offer, int need});
typedef _SiteDrop = ({int marketId, bool after});

TextStyle _mainText(final BuildContext context) =>
    (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
      color: EdnaTheme.textHighEmphasis,
      fontWeight: FontWeight.bold,
    );

/// Colonisation: the commander's claim and the construction sites they
/// docked at, with what each still needs next to what is in the hold and
/// what the market of the station they are docked at sells. See
/// `ColonisationTracker`.
class ColonisationPage extends StatelessWidget {
  const ColonisationPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) {
          final cargo = session.cargo;
          final ship = session.ship?.ship;
          final fc = session.fleetCarrier;
          final carrier = session.carrier;
          final station = session.station;
          final ownMarket = carrier.id != null && station.marketId != null
              ? carrier.id == station.marketId
              : carrier.callsign != null && carrier.callsign == station.station;
          return ColonisationView(
            state: session.colonisation,
            hold: {
              for (final i in cargo?.items ?? const <CargoItem>[])
                if (i.forSale) i.symbol: i.count,
            },
            carrier: fc == null
                ? null
                : {
                    for (final entry in fc.cargo.entries)
                      if (entry.value > 0) entry.key: entry.value,
                  },
            carrierUncounted:
                carrier.isKnown &&
                (fc == null || (!fc.cargoHasBaseline && fc.cargo.isEmpty)),
            capacity: cargo?.capacity,
            pad: landingPadOf(ship),
            here: cargo?.system,
            market: ownMarket ? const [] : station.market,
            marketStation: station.station,
            onRemove: (id) => ColonisationCommands.instance.run(
              ColonisationOp.remove,
              {'marketId': id},
            ),
            onMove: (id, before) => ColonisationCommands.instance.run(
              ColonisationOp.move,
              {'marketId': id, 'beforeMarketId': ?before},
            ),
            onEnabled: (id, enabled) => ColonisationCommands.instance.run(
              ColonisationOp.setEnabled,
              {'marketId': id, 'enabled': enabled},
            ),
          );
        },
      ),
    );
  }
}

class ColonisationView extends StatefulWidget {
  const ColonisationView({
    super.key,
    required this.state,
    this.hold = const {},
    this.carrier,
    this.carrierUncounted = false,
    this.capacity,
    this.pad,
    this.here,
    this.market = const [],
    this.marketStation,
    this.onRemove,
    this.onMove,
    this.onEnabled,
    this.nearby,
    this.ravenProject,
    this.ravenRegistration = fetchRavenRegistration,
    this.ravenRegister = registerRavenProject,
  });

  /// Asks Raven Colonial for the project at a site; [fetchRavenProject] if
  /// not given.
  final Future<RavenProject?> Function(ConstructionDepot depot)? ravenProject;

  final Future<RavenRegistration> Function(ConstructionDepot) ravenRegistration;
  final RavenRegistrationSubmit ravenRegister;

  final ColonisationState state;

  /// Tons in the hold, by commodity symbol: the player's own, not mission
  /// cargo.
  final Map<String, int> hold;

  /// Tons on the player's fleet carrier, by commodity symbol: what CAPI last
  /// told, and what the journal saw moved since. `null` if not known.
  final Map<String, int>? carrier;

  /// The player has a carrier, but an inventory to count is unavailable.
  final bool carrierUncounted;

  /// The cargo capacity of the ship.
  final int? capacity;

  /// The landing pad the ship needs: 1 small, 2 medium, 3 large.
  final int? pad;

  /// The system the player is in, where a site's system is not known.
  final String? here;

  /// Asks where to buy; Spansh if not given.
  final Future<List<NearbyMarket>> Function(NearbyQuery query)? nearby;

  /// The market of the station the player is docked at.
  final List<MarketItem> market;
  final String? marketStation;

  /// Removes the site of a market by hand; `null` offers no removing.
  final Future<void> Function(int marketId)? onRemove;

  final Future<void> Function(int marketId, int? beforeMarketId)? onMove;
  final Future<void> Function(int marketId, bool enabled)? onEnabled;

  @override
  State<ColonisationView> createState() => _ColonisationViewState();
}

class _ColonisationViewState extends State<ColonisationView> {
  static const _contentPadding = EdgeInsetsDirectional.only(start: 10);
  static const _noCargo = (aboard: 0, onCarrier: 0);
  final _headers = <int, GlobalKey>{};
  final _slots = <int, GlobalKey>{};
  final _settings = EdnaAppSettings();
  late final _collapsedSites = {..._settings.collapsedConstructionSites};
  int? _dragged;
  double _draggedHeight = 0;
  double _feedbackWidth = 0;
  Offset _feedbackAnchor = Offset.zero;
  EdgeDraggingAutoScroller? _scroller;
  Offset? _pointer;
  _SiteDrop? _drop;

  @override
  void initState() {
    super.initState();
    _collapseDisabledSites();
  }

  @override
  void didUpdateWidget(final ColonisationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _collapseDisabledSites();
  }

  void _collapseDisabledSites() {
    final previous = _collapsedSites.length;
    _collapsedSites.addAll([
      for (final depot in widget.state.depots)
        if (!depot.enabled) depot.marketId,
    ]);
    if (_collapsedSites.length != previous) {
      _settings.collapsedConstructionSites = _collapsedSites;
    }
  }

  @override
  Widget build(final BuildContext context) {
    final state = widget.state;
    final claim = state.claim;
    final depots = state.depots;
    final cargo = _allocateCargo();
    final shopping = _shopping(cargo);
    final from = depots.indexWhere((d) => d.marketId == _dragged);
    final to = _dropIndex(depots, from, _drop);
    final storage = PageStorage.maybeOf(context);
    final marketIds = depots.map((depot) => depot.marketId).toSet();
    _headers.removeWhere((id, _) => !marketIds.contains(id));
    _slots.removeWhere((id, _) => !marketIds.contains(id));
    for (final depot in depots) {
      if (!depot.enabled) {
        storage?.writeState(
          context,
          null,
          identifier: _marketStorageId(depot.marketId),
        );
      }
    }
    return DragTarget<int>(
      onWillAcceptWithDetails: (details) =>
          widget.onMove != null && marketIds.contains(details.data),
      onMove: (details) => _dragMoved(details.offset),
      onLeave: (_) => _dragLeft(),
      onAcceptWithDetails: (details) =>
          _acceptDrop(details.data, details.offset.dy),
      builder: (context, _, _) => CustomScrollView(
        key: const PageStorageKey('colonisation'),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            sliver: SliverList.list(
              children: [
                if (state.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      tr(
                        'No colonisation yet. Claim a system at a System Colonisation '
                        'Ship, or dock at a construction site and open its depot: '
                        'what it still needs shows here.',
                      ),
                      key: const ValueKey('colonisation-empty'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                if (widget.carrierUncounted && cargo.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                    child: Text(
                      tr(
                        'Open Carrier › Cargo to check your carrier inventory.',
                      ),
                      key: const ValueKey('colonisation-carrier-uncounted'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                if (claim != null) _claim(context, claim),
                if (shopping.isNotEmpty) _shoppingList(context, shopping),
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            sliver: SliverList.builder(
              itemCount: depots.length,
              findChildIndexCallback: (key) {
                final index = depots.indexWhere((d) => _depotKey(d) == key);
                return index < 0 ? null : index;
              },
              itemBuilder: (context, index) {
                final depot = depots[index];
                return _depot(
                  context,
                  depot,
                  cargo[depot.marketId] ?? const {},
                  shift: from < index && index <= to
                      ? -_draggedHeight
                      : to <= index && index < from
                      ? _draggedHeight
                      : 0,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  static ValueKey<String> _depotKey(final ConstructionDepot depot) =>
      ValueKey('colonisation-depot-${depot.marketId}');

  Offset _anchorFeedback(final int id, final Offset position) {
    if (_dragged != null) return Offset.zero;
    final header =
        _headers[id]!.currentContext!.findRenderObject()! as RenderBox;
    _feedbackWidth = header.size.width;
    _feedbackAnchor = position - header.localToGlobal(Offset.zero);
    _draggedHeight = header.size.height + EdnaPanel.bottomSpacing;
    // Drop targets and autoscrolling use the pointer rather than the preview.
    return Offset.zero;
  }

  void _startDrag(final BuildContext context, final int id) {
    if (_dragged != null) return;
    _scroller = EdgeDraggingAutoScroller(
      Scrollable.of(context),
      velocityScalar: 50,
      onScrollViewScrolled: () {
        if (_pointer case final position? when mounted) {
          _showDropAt(position.dy);
        }
      },
    );
    setState(() => _dragged = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pointer case final position? when mounted && _dragged == id) {
        _showDropAt(position.dy);
      }
    });
  }

  void _dragMoved(final Offset position) {
    final scroller = _scroller;
    if (scroller == null) return;
    _pointer = position;
    _showDropAt(position.dy);
    final height = scroller.scrollable.context.size!.height
        .clamp(0.0, 48.0)
        .toDouble();
    // Scroll using the pointer near the edge. A depot can be taller than
    // the whole viewport and is never part of the scroll target rectangle.
    scroller.startAutoScrollIfNecessary(
      Rect.fromCenter(center: position, width: 0, height: height),
    );
  }

  void _showDropAt(final double y) {
    final target = _dropAt(y);
    if (_drop != target) setState(() => _drop = target);
  }

  _SiteDrop? _dropAt(final double y) {
    _SiteDrop? last;
    for (final d in widget.state.depots) {
      if (d.marketId == _dragged) continue;
      // The unshifted row bounds keep the reorder thresholds steady as
      // the panels slide to make room for the dragged one.
      final box = _slots[d.marketId]?.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final middle = box.localToGlobal(box.size.center(Offset.zero)).dy;
      if (y < middle) return (marketId: d.marketId, after: false);
      last = (marketId: d.marketId, after: true);
    }
    return last;
  }

  void _acceptDrop(final int id, final double y) {
    if (_dragged != id) return;
    final depots = widget.state.depots;
    final from = depots.indexWhere((d) => d.marketId == id);
    final to = _dropIndex(depots, from, _dropAt(y));
    if (from == to) return;
    _moveSite(id, depots.elementAtOrNull(to < from ? to : to + 1)?.marketId);
  }

  static int _dropIndex(
    final List<ConstructionDepot> depots,
    final int from,
    final _SiteDrop? target,
  ) {
    if (from < 0 || target == null) return from;
    final at = depots.indexWhere((d) => d.marketId == target.marketId);
    if (at < 0) return from;
    return at + (target.after ? 1 : 0) - (at > from ? 1 : 0);
  }

  void _moveSite(final int id, final int? before) {
    if (widget.onMove case final move?) {
      _change(context, () => move(id, before));
    }
  }

  Map<CustomSemanticsAction, VoidCallback> _reorderActions(final int id) {
    final depots = widget.state.depots;
    final index = depots.indexWhere((d) => d.marketId == id);
    final labels = WidgetsLocalizations.of(context);
    return {
      if (index > 0) ...{
        CustomSemanticsAction(label: labels.reorderItemToStart): () =>
            _moveSite(id, depots.first.marketId),
        CustomSemanticsAction(label: labels.reorderItemUp): () =>
            _moveSite(id, depots[index - 1].marketId),
      },
      if (index + 1 < depots.length) ...{
        CustomSemanticsAction(label: labels.reorderItemDown): () =>
            _moveSite(id, depots.elementAtOrNull(index + 2)?.marketId),
        CustomSemanticsAction(label: labels.reorderItemToEnd): () =>
            _moveSite(id, null),
      },
    };
  }

  void _dragLeft() {
    _pointer = null;
    _scroller?.stopAutoScroll();
    if (mounted && _drop != null) setState(() => _drop = null);
  }

  void _finishDrag(final int id) {
    if (!mounted || _dragged != id) return;
    _scroller?.stopAutoScroll();
    _scroller = null;
    _pointer = null;
    setState(() {
      _drop = null;
      _dragged = null;
    });
  }

  @override
  void dispose() {
    _scroller?.stopAutoScroll();
    super.dispose();
  }

  Widget _claim(final BuildContext context, final ColonisationClaim claim) =>
      EdnaPanel(
        key: const ValueKey('colonisation-claim'),
        title: tr('Your claim'),
        contentPadding: _contentPadding,
        children: [
          Text(claim.system, style: _mainText(context)),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                claim.beaconDeployed ? Icons.check_circle : Icons.flag_outlined,
                size: 16,
                color: claim.beaconDeployed ? EdnaTheme.ok : EdnaTheme.warn,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  claim.beaconDeployed
                      ? tr('Beacon deployed: the primary port is being built.')
                      : tr(
                          'Fly there and deploy the colonisation beacon to '
                          'start building the primary port.',
                        ),
                ),
              ),
            ],
          ),
        ],
      );

  /// Asks whether to remove [d], and does.
  Future<void> _remove(
    final BuildContext context,
    final ConstructionDepot d,
  ) async {
    final name = d.station ?? tr('Construction site');
    final sure = await showDialog<bool>(
      context: context,
      builder: (final context) => AlertDialog(
        title: Text(tr('Remove {site}?', {'site': name})),
        content: Text(
          d.active
              ? tr(
                  'The site is still being built. It comes back the next '
                  'time you open its depot.',
                )
              : tr('It comes back the next time you open its depot.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            key: const ValueKey('colonisation-remove-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Remove')),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    await _change(context, () => widget.onRemove!(d.marketId));
  }

  Future<void> _change(
    final BuildContext context,
    final Future<void> Function() change,
  ) async {
    try {
      await change();
    } on Object catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  /// Adds the outstanding need per commodity across enabled sites.
  List<_ShoppingLine> _shopping(final Map<int, _SiteCargo> cargo) {
    final market = widget.market;
    if (market.isEmpty) return const [];
    final offers = {
      for (final m in market)
        if (m.forSale) m.symbol: m,
    };
    final needed = <String, _ShoppingLine>{};
    for (final depot in widget.state.depots) {
      final assigned = cargo[depot.marketId];
      if (assigned == null) continue;
      for (final resource in depot.resources) {
        final symbol = resource.symbol;
        final offer = offers[symbol];
        if (offer == null) continue;
        final amount = _toBuy(resource, assigned[symbol] ?? _noCargo);
        if (amount <= 0) continue;
        final previous = needed[symbol];
        needed[symbol] = (
          name: previous?.name ?? resource.name,
          offer: offer,
          need: (previous?.need ?? 0) + amount,
        );
      }
    }
    return needed.values.toList()..sort((a, b) => b.need.compareTo(a.need));
  }

  Widget _shoppingList(
    final BuildContext context,
    final List<_ShoppingLine> list,
  ) {
    final small = Theme.of(context).textTheme.bodySmall;
    final main = _mainText(context);
    final station = widget.marketStation;
    return EdnaPanel(
      key: const ValueKey('colonisation-shopping'),
      contentPadding: _contentPadding,
      title: station == null
          ? tr('Buy here')
          : tr('Buy here: {station}', {'station': station}),
      children: [
        Text(tr('For all enabled construction sites'), style: small),
        const SizedBox(height: 6),
        for (final (:name, offer: m, :need) in list)
          Padding(
            key: ValueKey('colonisation-buy-${m.symbol}'),
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(child: Text(name, style: main)),
                Text(
                  tr('{need} t needed', {'need': formatNumber(need)}),
                  style: main,
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 150,
                  child: Text(
                    '${formatCredits(m.buyPrice)} · '
                    '${formatNumber(m.stock)}',
                    textAlign: TextAlign.end,
                    style: main.copyWith(
                      color: m.stock < need
                          ? EdnaTheme.warn
                          : EdnaTheme.textHighEmphasis,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// Each enabled site draws from the remaining inventory before the next one.
  Map<int, _SiteCargo> _allocateCargo() {
    final ship = {...widget.hold};
    final fleet = {...?widget.carrier};
    final assigned = <int, _SiteCargo>{};
    for (final depot in widget.state.depots) {
      if (!depot.active || !depot.enabled) continue;
      final siteCargo = assigned[depot.marketId] = {};
      for (final r in depot.resources) {
        final aboard = _takeCargo(ship, r.symbol, r.remaining);
        final onCarrier = _takeCargo(fleet, r.symbol, r.remaining - aboard);
        if (aboard > 0 || onCarrier > 0) {
          siteCargo[r.symbol] = (aboard: aboard, onCarrier: onCarrier);
        }
      }
    }
    return assigned;
  }

  static int _takeCargo(
    final Map<String, int> stock,
    final String symbol,
    final int need,
  ) {
    final available = stock[symbol] ?? 0;
    final taken = available.clamp(0, need);
    if (taken > 0) stock[symbol] = available - taken;
    return taken;
  }

  /// What is still missing of [r] beyond what is in the hold and on the
  /// carrier already.
  static int _toBuy(final ConstructionResource r, final _AssignedCargo cargo) =>
      r.remaining - cargo.aboard - cargo.onCarrier;

  Widget _depot(
    final BuildContext context,
    final ConstructionDepot d,
    final _SiteCargo cargo, {
    required final double shift,
  }) {
    final id = d.marketId;
    final canExpand = d.enabled && _dragged == null;
    final expanded = canExpand && !_collapsedSites.contains(id);
    final labels = MaterialLocalizations.of(context);
    void toggle() {
      setState(() {
        if (!_collapsedSites.remove(id)) _collapsedSites.add(id);
      });
      _settings.collapsedConstructionSites = _collapsedSites;
    }

    final text = Theme.of(context).textTheme;
    final main = _mainText(context);
    final missing = d.missing;
    final inHold = cargo.values.fold(0, (a, c) => a + c.aboard);
    final onCarrier = cargo.values.fold(0, (a, c) => a + c.onCarrier);
    final toBuy = d.remaining - inHold - onCarrier;
    final all = d.required;
    final cap = widget.capacity;
    final trips = cap != null && cap > 0 && d.remaining > 0
        ? (d.remaining / cap).ceil()
        : null;
    final status = d.failed
        ? tr('Failed')
        : d.complete
        ? tr('Complete')
        : null;
    final content = <Widget>[
      if (expanded) ...[
        if (d.system != null || (d.active && d.systemAddress != null))
          Row(
            children: [
              Expanded(
                child: d.system == null
                    ? const SizedBox.shrink()
                    : Text(
                        d.system!,
                        style: text.bodyMedium?.copyWith(
                          color: EdnaTheme.textMediumEmphasis,
                        ),
                      ),
              ),
              if (d.systemAddress case final address?)
                BookmarkButton(
                  key: ValueKey('colonisation-bookmark-${d.marketId}'),
                  targets: [
                    (
                      kind: BookmarkKind.constructionSite,
                      label: [?d.station, ?d.system].join(' · '),
                      params: {
                        'systemAddress': '$address',
                        'systemName': ?d.system,
                        'station': ?d.station,
                        'marketId': d.marketId,
                      },
                    ),
                  ],
                ),
              if (d.active && d.systemAddress != null)
                _RavenProjectAction(
                  key: ValueKey('raven-${d.marketId}-${d.systemAddress}'),
                  depot: d,
                  ask: widget.ravenProject ?? fetchRavenProject,
                  load: widget.ravenRegistration,
                  submit: widget.ravenRegister,
                ),
            ],
          ),
        const SizedBox(height: 6),
        StackedBar(
          key: ValueKey('colonisation-bar-${d.marketId}'),
          height: 6,
          parts: [
            (d.progress, d.complete ? EdnaTheme.ok : EdnaTheme.orange),
            if (all > 0 && d.active) ...[
              (inHold / all, EdnaTheme.ok),
              (onCarrier / all, EdnaTheme.info),
            ],
          ],
        ),
        const SizedBox(height: 6),
        if (d.active)
          Text(
            [
              tr('{tons} t still needed', {'tons': formatNumber(d.remaining)}),
              if (inHold > 0)
                tr('{count} of it in the hold', {
                  'count': formatNumber(inHold),
                }),
              if (onCarrier > 0)
                tr('{count} on the carrier', {
                  'count': formatNumber(onCarrier),
                }),
              if (inHold > 0 || onCarrier > 0)
                tr('{tons} t to buy', {'tons': formatNumber(toBuy)}),
              if (trips != null)
                trips == 1
                    ? tr('1 more trip')
                    : tr('{n} more trips', {'n': formatNumber(trips)}),
            ].join('  ·  '),
            key: ValueKey('colonisation-summary-${d.marketId}'),
            style: main,
          ),
        if (d.active && missing.isNotEmpty) ...[
          const SizedBox(height: 8),
          _resources(context, d, missing, cargo),
          if (d.resources.length > missing.length)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                tr('{done} of {all} commodities delivered in full', {
                  'done': d.resources.length - missing.length,
                  'all': d.resources.length,
                }),
                style: text.bodySmall,
              ),
            ),
        ],
      ],
    ];
    final label = d.station ?? tr('Construction site');
    final draggable = widget.onMove != null && widget.state.depots.length > 1;
    final title = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
        child: Row(
          children: [
            if (draggable) ...[
              Tooltip(
                message: tr('Drag to reorder sites'),
                child: Icon(
                  Icons.drag_handle,
                  size: 18,
                  color: EdnaTheme.orange,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(child: EdnaHeading(label)),
            const SizedBox(width: 4),
            Text(
              status ??
                  '${(d.progress * 100).clamp(0, 100).toStringAsFixed(1)} %',
              style: main.copyWith(
                color: d.failed
                    ? EdnaTheme.danger
                    : d.complete
                    ? EdnaTheme.ok
                    : EdnaTheme.textHighEmphasis,
              ),
            ),
          ],
        ),
      ),
    );
    Widget header(final Widget heading, {final bool preview = false}) =>
        ListTile(
          key: preview ? null : _headers.putIfAbsent(id, GlobalKey.new),
          contentPadding: EdgeInsets.zero,
          minTileHeight: 40,
          minVerticalPadding: 0,
          horizontalTitleGap: 0,
          onTap: canExpand && !preview ? toggle : null,
          title: heading,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.onEnabled case final change? when d.active)
                Tooltip(
                  message: tr('Include in cargo planning'),
                  child: Checkbox(
                    key: preview ? null : ValueKey('colonisation-enabled-$id'),
                    visualDensity: VisualDensity.compact,
                    value: d.enabled,
                    onChanged: (enabled) =>
                        _change(context, () => change(d.marketId, enabled!)),
                  ),
                ),
              if (widget.onRemove != null)
                IconButton(
                  key: preview ? null : ValueKey('colonisation-remove-$id'),
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: tr('Remove this site'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _remove(context, d),
                ),
              IconButton(
                key: preview ? null : ValueKey('colonisation-toggle-$id'),
                icon: Icon(
                  expanded && !preview ? Icons.expand_less : Icons.expand_more,
                ),
                tooltip: expanded && !preview
                    ? labels.expandedIconTapHint
                    : labels.collapsedIconTapHint,
                color: EdnaTheme.orange,
                visualDensity: VisualDensity.compact,
                onPressed: canExpand ? toggle : null,
              ),
            ],
          ),
        );
    final heading = draggable
        ? Draggable<int>(
            key: ValueKey('colonisation-drag-$id'),
            data: id,
            axis: Axis.vertical,
            maxSimultaneousDrags: _dragged == null ? 1 : 0,
            dragAnchorStrategy: (_, _, position) =>
                _anchorFeedback(id, position),
            onDragStarted: () => _startDrag(context, id),
            onDragCompleted: () => _finishDrag(id),
            onDraggableCanceled: (_, _) => _finishDrag(id),
            feedback: Builder(
              builder: (_) => Transform.translate(
                offset: -_feedbackAnchor,
                child: SizedBox(
                  width: _feedbackWidth,
                  child: EdnaPanel(
                    header: header(title, preview: true),
                    children: const [],
                  ),
                ),
              ),
            ),
            child: MouseRegion(cursor: SystemMouseCursors.grab, child: title),
          )
        : title;
    return KeyedSubtree(
      key: _depotKey(d),
      child: SizedBox(
        key: _slots.putIfAbsent(id, GlobalKey.new),
        child: TweenAnimationBuilder<double>(
          duration: _dragged == null ? Duration.zero : kThemeAnimationDuration,
          curve: Curves.easeOutCubic,
          tween: Tween(begin: 0, end: shift),
          builder: (_, offset, child) =>
              Transform.translate(offset: Offset(0, offset), child: child),
          child: IgnorePointer(
            ignoring: _dragged == id,
            child: Opacity(
              opacity: _dragged == id ? 0 : 1,
              child: EdnaPanel(
                header: Semantics(
                  customSemanticsActions: draggable && _dragged == null
                      ? _reorderActions(id)
                      : null,
                  child: header(heading),
                ),
                animateBody: canExpand,
                contentPadding: _contentPadding,
                children: content,
              ),
            ),
          ),
        ),
      ),
    );
  }

  static (String, int) _marketStorageId(final int marketId) =>
      ('colonisation-markets', marketId);

  Widget _resources(
    final BuildContext context,
    final ConstructionDepot depot,
    final List<ConstructionResource> missing,
    final _SiteCargo cargo,
  ) {
    final near = depot.system ?? widget.here;
    final rows = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final r in missing)
          _resource(
            context,
            r,
            near,
            depot.marketId,
            cargo[r.symbol] ?? _noCargo,
          ),
      ],
    );
    if (near == null) return rows;
    // Keep an enabled site's expanded rows across visits, independently of
    // the site panel itself. Disabling the site discards its row state.
    final storage = PageStorage.maybeOf(context);
    final id = _marketStorageId(depot.marketId);
    final kept =
        storage?.readState(context, identifier: id) as PageStorageBucket?;
    final bucket = kept ?? PageStorageBucket();
    if (kept == null) storage?.writeState(context, bucket, identifier: id);
    return PageStorage(bucket: bucket, child: rows);
  }

  /// A commodity [r] the site still needs; opened, the nearest stations
  /// around [near] which sell enough of it.
  Widget _resource(
    final BuildContext context,
    final ConstructionResource r,
    final String? near,
    final int marketId,
    final _AssignedCargo cargo,
  ) {
    final (aboard: have, onCarrier: stored) = cargo;
    final toBuy = _toBuy(r, cargo);
    final small = Theme.of(context).textTheme.bodySmall;
    final main = _mainText(context);
    final need = Padding(
      key: ValueKey('colonisation-need-${r.symbol}'),
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(r.name, style: main)),
              if (have > 0) ...[
                Icon(Icons.inventory_2_outlined, size: 14, color: EdnaTheme.ok),
                const SizedBox(width: 4),
                Text(
                  tr('{count} aboard', {'count': formatNumber(have)}),
                  key: ValueKey('colonisation-aboard-${r.symbol}'),
                  style: main.copyWith(color: EdnaTheme.ok),
                ),
                const SizedBox(width: 12),
              ],
              if (stored > 0) ...[
                Icon(
                  Icons.directions_boat_outlined,
                  size: 14,
                  color: EdnaTheme.info,
                ),
                const SizedBox(width: 4),
                Text(
                  tr('{count} on the carrier', {'count': formatNumber(stored)}),
                  key: ValueKey('colonisation-carrier-${r.symbol}'),
                  style: main.copyWith(color: EdnaTheme.info),
                ),
                const SizedBox(width: 12),
              ],
              Text(
                toBuy > 0
                    ? tr('{tons} t to buy', {'tons': formatNumber(toBuy)})
                    : tr('nothing to buy'),
                key: ValueKey('colonisation-tobuy-${r.symbol}'),
                style: toBuy > 0 ? main : main.copyWith(color: EdnaTheme.ok),
              ),
            ],
          ),
          const SizedBox(height: 2),
          StackedBar(
            height: 3,
            parts: [
              (
                r.required == 0 ? 1 : r.provided / r.required,
                EdnaTheme.orange.withValues(alpha: 0.7),
              ),
              if (r.required > 0) ...[
                (have / r.required, EdnaTheme.ok),
                (stored / r.required, EdnaTheme.info),
              ],
            ],
          ),
          Text.rich(
            TextSpan(
              text: tr('{left} t missing of {all} t', {
                'left': formatNumber(r.remaining),
                'all': formatNumber(r.required),
              }),
              children: [
                if (r.payment > 0)
                  TextSpan(
                    text:
                        '  ·  ${tr('Pays {credits} per ton', {'credits': formatCredits(r.payment)})}',
                    style: small,
                  ),
              ],
            ),
            style: main.copyWith(fontWeight: FontWeight.normal),
          ),
        ],
      ),
    );
    if (near == null) return need;
    final cap = widget.capacity;
    final pad = widget.pad;
    final query = NearbyQuery(
      commodityNameOf(r.symbol) ?? r.name,
      near,
      buying: true,
      // Enough for what is missing, or at least a full hold.
      minSupply: cap != null && cap > 0 && cap < toBuy
          ? cap
          : toBuy < 1
          ? 1
          : toBuy,
      pad: pad,
    );
    return ExpansionTile(
      key: PageStorageKey('colonisation-where-$marketId-${r.symbol}'),
      // Both states give the ListTile a Material surface for its ink effects.
      shape: const Border(),
      collapsedShape: const Border(),
      dense: true,
      tilePadding: EdgeInsets.zero,
      title: need,
      childrenPadding: const EdgeInsetsDirectional.only(start: 12, bottom: 6),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          [
            tr('Nearest stations to {system} with at least {tons} t', {
              'system': near,
              'tons': formatNumber(query.minSupply),
            }),
            if (pad != null) tr('{pad} landing pad', {'pad': padSize(pad)}),
          ].join('  ·  '),
          style: small,
        ),
        _WhereToBuy(
          key: ValueKey((
            query.commodity,
            query.reference,
            query.minSupply,
            query.pad,
          )),
          query: query,
          ask: widget.nearby ?? (q) => q.fetch(),
          none: tr('No station nearby is known to sell enough of it.'),
        ),
      ],
    );
  }
}

/// Asks once, when the tile is opened, and lists the answer.
class _WhereToBuy extends StatefulWidget {
  const _WhereToBuy({
    super.key,
    required this.query,
    required this.ask,
    required this.none,
  });

  final NearbyQuery query;
  final Future<List<NearbyMarket>> Function(NearbyQuery query) ask;
  final String none;

  @override
  State<_WhereToBuy> createState() => _WhereToBuyState();
}

class _WhereToBuyState extends State<_WhereToBuy> {
  late final Future<List<NearbyMarket>> _answer = widget.ask(widget.query);

  @override
  Widget build(final BuildContext context) => NearbyMarketsList(
    answer: _answer,
    none: widget.none,
    buying: true,
    showSource: false,
    rowStyle: _mainText(context),
  );
}

/// A link to the project or a button to register the depot.
class _RavenProjectAction extends StatefulWidget {
  const _RavenProjectAction({
    super.key,
    required this.depot,
    required this.ask,
    required this.load,
    required this.submit,
  });

  final ConstructionDepot depot;
  final Future<RavenProject?> Function(ConstructionDepot depot) ask;
  final Future<RavenRegistration> Function(ConstructionDepot) load;
  final RavenRegistrationSubmit submit;

  @override
  State<_RavenProjectAction> createState() => _RavenProjectActionState();
}

class _RavenProjectActionState extends State<_RavenProjectAction> {
  late final Future<RavenProject?> _answer = widget.ask(widget.depot);
  RavenProject? _registered;

  Future<void> _register() async {
    final project = await showDialog<RavenProject>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RavenRegistrationDialog(
        depot: widget.depot,
        load: widget.load,
        submit: widget.submit,
      ),
    );
    if (mounted && project != null) setState(() => _registered = project);
  }

  @override
  Widget build(final BuildContext context) => FutureBuilder<RavenProject?>(
    future: _answer,
    builder: (final context, final snapshot) {
      final project = _registered ?? snapshot.data;
      final canRegister =
          project == null &&
          snapshot.connectionState == ConnectionState.done &&
          !snapshot.hasError;
      final style = TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      );
      // The row and the system label must be measured the same way while
      // Raven Colonial is being queried and when the link is available.
      return Stack(
        alignment: AlignmentDirectional.centerEnd,
        children: [
          Visibility(
            visible: project != null,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: Tooltip(
              message: tr('Open in Raven Colonial'),
              child: TextButton.icon(
                key: const ValueKey('raven-open'),
                style: style,
                onPressed: project == null ? null : () => openLink(project.url),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text(ExternalService.ravenColonial.label),
              ),
            ),
          ),
          Visibility(
            visible: canRegister,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: TextButton.icon(
              key: const ValueKey('raven-register'),
              style: style,
              onPressed: canRegister ? _register : null,
              icon: const Icon(Icons.add, size: 16),
              label: Text(tr('Register with Raven')),
            ),
          ),
        ],
      );
    },
  );
}
