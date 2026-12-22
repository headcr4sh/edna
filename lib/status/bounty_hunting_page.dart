import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/intra/intra_lookup.dart';
import 'package:edna/intra/intra_model.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/elite_loader.dart';
import 'package:edna/widgets/hud_filter_panel.dart';
import 'package:edna/widgets/hud_search.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

/// Where to hunt bounties near the player, as I.N.T.R.A. recommends: Shops
/// handing out bounty-hunting missions and the Arenas to fulfil them in.
class BountyHuntingPage extends StatelessWidget {
  const BountyHuntingPage({super.key, this.lookup});

  final IntraLookup? lookup;

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) => BountyHuntingView(
          from: session.galaxyMap?.current,
          lookup: lookup ?? IntraLookup(),
        ),
      ),
    );
  }
}

class BountyHuntingView extends StatefulWidget {
  const BountyHuntingView({
    super.key,
    required this.from,
    required this.lookup,
  });

  /// Where the player is, the reference of the search; `null` if unknown.
  final GalaxySystem? from;
  final IntraLookup lookup;

  @override
  State<BountyHuntingView> createState() => _BountyHuntingViewState();
}

class _BountyHuntingViewState extends State<BountyHuntingView> {
  IntraMode _mode = IntraMode.shopAndArena;

  /// The search radius in light years, `null` for the whole galaxy.
  double? _range = 100;
  bool _requireCnb = false;
  bool _filtersOpen = false;
  final _query = TextEditingController();

  Future<List<IntraResult>>? _results;

  /// The place [_results] were searched around; their distances are from
  /// there.
  GalaxySystem? _searchedFrom;

  static const _ranges = <double?>[25, 50, 100, 200, null];

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void didUpdateWidget(final BountyHuntingView old) {
    super.didUpdateWidget(old);
    // Once the position of the player becomes known, or they went far, the
    // results are of another place: search again. A short jump keeps them,
    // I.N.T.R.A. would answer much the same.
    final from = widget.from;
    final searched = _searchedFrom;
    if (from == null
        ? searched != null
        : searched == null ||
              from.distanceTo(searched) > intraSearchAgainLy(_range)) {
      _search();
    }
  }

  void _search() {
    final from = widget.from;
    _searchedFrom = from;
    final query = IntraQuery(
      mode: _mode,
      x: from?.x,
      y: from?.y,
      z: from?.z,
      maxLy: from == null ? null : _range,
      requireCnb: _requireCnb && _mode != IntraMode.shop,
    );
    _results = widget.lookup.search(query);
  }

  void _change(final VoidCallback change) => setState(() {
    change();
    _search();
  });

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  bool get _shops => _mode != IntraMode.arena;
  bool get _arenas => _mode != IntraMode.shop;

  /// Shops, Arenas or both: one of them always stays on.
  void _show({final bool? shops, final bool? arenas}) {
    final s = shops ?? _shops;
    final a = arenas ?? _arenas;
    _change(
      () => _mode = s && a
          ? IntraMode.shopAndArena
          : s
          ? IntraMode.shop
          : IntraMode.arena,
    );
  }

  List<Widget> _filters() => [
    HudFilterSection(tr('Places')),
    HudFilterToggle(
      key: const ValueKey('intra-shops'),
      label: tr('Shops'),
      hint: tr('Where factions hand out bounty-hunting missions.'),
      value: _shops,
      onChanged: _shops && !_arenas ? null : (final on) => _show(shops: on),
    ),
    HudFilterToggle(
      key: const ValueKey('intra-arenas'),
      label: tr('Arenas'),
      hint: tr('Where the wanted ships of those missions are found.'),
      value: _arenas,
      onChanged: _arenas && !_shops ? null : (final on) => _show(arenas: on),
    ),
    HudFilterToggle(
      key: const ValueKey('intra-cnb'),
      label: tr('Only Arenas with a Compromised Nav Beacon'),
      hint: tr('Many wanted ships gather at one.'),
      value: _arenas && _requireCnb,
      onChanged: _arenas ? (final on) => _change(() => _requireCnb = on) : null,
    ),
    if (widget.from != null) ...[
      HudFilterSection(tr('Search range')),
      for (final r in _ranges)
        HudFilterToggle(
          key: ValueKey('intra-range-${r?.round() ?? 'any'}'),
          label: r == null
              ? tr('Anywhere')
              : tr('Within {ly} ly', {'ly': r.round()}),
          value: _range == r,
          onChanged: (_) {
            if (_range != r) _change(() => _range = r);
          },
        ),
    ],
  ];

  @override
  Widget build(final BuildContext context) {
    final text = Theme.of(context).textTheme;
    final query = _query.text.trim().toLowerCase();
    bool matches(final IntraResult r) =>
        query.isEmpty ||
        [
          ?r.shop?.name,
          ?r.arena?.name,
        ].any((final name) => name.toLowerCase().contains(query));
    return Column(
      children: [
        Padding(
          padding: HudSearch.padding,
          child: Row(
            spacing: HudSearch.gap,
            children: [
              Expanded(
                child: HudSearchField(
                  key: const ValueKey('intra-search'),
                  controller: _query,
                  hintText: tr('Search systems'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              HudToolButton(
                key: const ValueKey('intra-filters'),
                icon: Icons.filter_list,
                tooltip: tr('Filters'),
                onPressed: () => setState(() => _filtersOpen = !_filtersOpen),
              ),
            ],
          ),
        ),
        Expanded(
          child: HudFilterOverlay(
            open: _filtersOpen,
            filters: _filters(),
            onClose: () => setState(() => _filtersOpen = false),
            child: ListView(
              key: const PageStorageKey('bounty-hunting'),
              padding: const EdgeInsets.all(12),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _searchedFrom == null
                        ? tr(
                            'Your position is not known: the best places '
                            'anywhere.',
                          )
                        : tr('Around {system}, best first.', {
                            'system': _searchedFrom!.name,
                          }),
                    style: text.bodySmall,
                  ),
                ),
                FutureBuilder<List<IntraResult>>(
                  future: _results,
                  builder: (final context, final snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: EliteLoader()),
                      );
                    }
                    if (snapshot.hasError) {
                      return EdnaPanel(
                        children: [
                          Text(
                            tr('I.N.T.R.A. cannot be reached right now.'),
                            key: const ValueKey('intra-error'),
                          ),
                          TextButton(
                            onPressed: () => setState(_search),
                            child: Text(tr('Try again')),
                          ),
                        ],
                      );
                    }
                    final results = snapshot.data ?? const [];
                    if (results.isEmpty) {
                      return EdnaPanel(
                        children: [
                          Text(tr('Nothing found. Try a larger range.')),
                        ],
                      );
                    }
                    final shown = [
                      for (final (i, r) in results.indexed)
                        if (matches(r)) (i, r),
                    ];
                    if (shown.isEmpty) {
                      return EdnaPanel(children: [Text(tr('No matches'))]);
                    }
                    return Column(
                      children: [
                        for (final (i, r) in shown)
                          _ResultCard(
                            key: ValueKey('intra-$i'),
                            rank: i + 1,
                            result: r,
                          ),
                      ],
                    );
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    tr(
                      'Recommendations by I.N.T.R.A. ({url}), from data '
                      'players report through EDDN.',
                      {'url': intraUrl},
                    ),
                    style: text.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({super.key, required this.rank, required this.result});

  final int rank;
  final IntraResult result;

  @override
  Widget build(final BuildContext context) => EdnaPanel(
    children: [
      if (result.shop case final shop?)
        _SystemBlock(label: tr('Shop'), system: shop, rank: rank, shop: true),
      if (result.shop != null && result.arena != null) EdnaTheme.blockGap,
      if (result.arena case final arena?)
        _SystemBlock(
          label: tr('Arena'),
          system: arena,
          rank: result.shop == null ? rank : null,
          shop: false,
        ),
    ],
  );
}

class _SystemBlock extends StatelessWidget {
  const _SystemBlock({
    required this.label,
    required this.system,
    required this.rank,
    required this.shop,
  });

  final String label;
  final IntraSystem system;
  final int? rank;

  /// Whether the system is shown as a Shop: stations and factions matter
  /// there, Nav Beacons and extraction sites in an Arena.
  final bool shop;

  @override
  Widget build(final BuildContext context) {
    final text = Theme.of(context).textTheme;
    String ls(final int d) => '${formatNumber(d)} ls';
    final lines = <String>[
      if (system.distanceLy != null)
        tr('{ly} ly away', {'ly': system.distanceLy!.toStringAsFixed(1)}),
      if (system.starportLs != null)
        tr('Starport at {d}', {'d': ls(system.starportLs!)})
      else if (system.outpostLs != null)
        tr('Outpost at {d}', {'d': ls(system.outpostLs!)}),
      if (shop && system.factions != null)
        tr('{count} mission factions', {'count': system.factions}) +
            (system.factionsByAllegiance.isEmpty
                ? ''
                : ' (${[for (final e in system.factionsByAllegiance.entries) '${_allegiance(e.key)} ${e.value}'].join(', ')})'),
      if (system.power != null) tr('Power: {power}', {'power': system.power}),
      if (!shop && system.compromisedNavBeacon == true)
        tr('Compromised Nav Beacon'),
      if (!shop)
        for (final MapEntry(key: kind, value: res) in system.res.entries)
          if (res.present == true)
            [
              _resKind(kind),
              ?res.body,
              if (res.distanceLs != null) ls(res.distanceLs!),
            ].join('  ·  '),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${rank == null ? '' : '$rank.  '}$label: ${system.name}',
                style: TextStyle(
                  color: EdnaTheme.orange,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.copy, size: 18),
              tooltip: tr('Copy the system name'),
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: system.name)),
            ),
          ],
        ),
        for (final line in lines) Text(line, style: text.bodySmall),
      ],
    );
  }
}

String _allegiance(final String name) => switch (name) {
  'Empire' => tr('Empire'),
  'Alliance' => tr('Alliance'),
  'Federation' => tr('Federation'),
  _ => tr('Independent'),
};

String _resKind(final String kind) => switch (kind) {
  'Hazardous' => tr('Hazardous RES'),
  'High' => tr('High RES'),
  'Medium' => tr('Medium RES'),
  _ => tr('Low RES'),
};
