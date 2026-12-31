import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/intra/hunting_search.dart';
import 'package:edna/intra/intra_model.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/mining/edtools_res.dart' show ResKind;
import 'package:edna/system_map/overlay_list.dart';
import 'package:edna/system_map/system_name_row.dart';
import 'package:edna/system_map/toolbar_filters.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_loader.dart';
import 'package:edna/widgets/hud_filter_panel.dart';
import 'package:material_ui/material_ui.dart';

/// What the system map shows while the activity is hunting, see
/// `ActivityPanels`: where to hunt bounties near the player, as I.N.T.R.A.
/// recommends - Shops handing out bounty-hunting missions and the Arenas to
/// fulfil them in.

/// What [HuntingList] looks for.
class HuntingFilterButton extends StatelessWidget {
  const HuntingFilterButton({super.key, this.search});

  final HuntingSearch? search;

  @override
  Widget build(final BuildContext context) {
    final search = this.search ?? HuntingSearch.instance;
    return ToolbarFilters(
      key: const ValueKey('intra-filters'),
      listenable: search,
      filters: () => _filters(search),
    );
  }

  static List<Widget> _filters(final HuntingSearch search) => [
    HudFilterSection(tr('Places')),
    HudFilterToggle(
      key: const ValueKey('intra-shops'),
      label: tr('Shops'),
      hint: tr('Where factions hand out bounty-hunting missions.'),
      value: search.shops,
      onChanged: search.arenas ? (final on) => search.show(shops: on) : null,
    ),
    HudFilterToggle(
      key: const ValueKey('intra-arenas'),
      label: tr('Arenas'),
      hint: tr('Where the wanted ships of those missions are found.'),
      value: search.arenas,
      onChanged: search.shops ? (final on) => search.show(arenas: on) : null,
    ),
    HudFilterToggle(
      key: const ValueKey('intra-cnb'),
      label: tr('Only Arenas with a Compromised Nav Beacon'),
      hint: tr('Many wanted ships gather at one.'),
      value: search.arenas && search.requireCnb,
      onChanged: search.arenas ? (final on) => search.requireCnb = on : null,
    ),
    if (search.around != null) ...[
      HudFilterSection(tr('Search range')),
      for (final r in HuntingSearch.ranges)
        HudFilterToggle(
          key: ValueKey('intra-range-${r?.round() ?? 'any'}'),
          label: r == null
              ? tr('Anywhere')
              : tr('Within {ly} ly', {'ly': r.round()}),
          value: search.range == r,
          onChanged: (_) => search.range = r,
        ),
    ],
  ];
}

class HuntingList extends StatefulWidget {
  const HuntingList({super.key, required this.from, this.search});

  /// Where the player is, the reference of the search; `null` if unknown.
  final GalaxySystem? from;
  final HuntingSearch? search;

  @override
  State<HuntingList> createState() => _HuntingListState();
}

class _HuntingListState extends State<HuntingList> {
  late final HuntingSearch _search = widget.search ?? HuntingSearch.instance;

  @override
  void initState() {
    super.initState();
    _search.open(widget.from);
  }

  @override
  void didUpdateWidget(final HuntingList old) {
    super.didUpdateWidget(old);
    _search.follow(widget.from);
  }

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: _search,
    builder: (final context, _) => FutureBuilder<List<IntraResult>>(
      future: _search.results,
      builder: (final context, final snapshot) {
        final text = Theme.of(context).textTheme;
        final around = _search.around;
        final done = snapshot.connectionState == ConnectionState.done;
        final results = done && !snapshot.hasError
            ? snapshot.data ?? const <IntraResult>[]
            : null;
        return OverlayList(
          key: const ValueKey('hunting-list'),
          title: tr('Bounty Hunting'),
          trailing: results == null ? '' : formatNumber(results.length),
          systemKey: ValueKey(('hunting-rows', around?.name)),
          rows: [
            Text(
              around == null
                  ? tr('Your position is not known: the best places anywhere.')
                  : tr('Around {system}, best first.', {'system': around.name}),
              key: const ValueKey('intra-around'),
              style: text.bodySmall,
            ),
            if (!done)
              const Padding(
                key: ValueKey('intra-loading'),
                padding: EdgeInsets.all(24),
                child: Center(child: EliteLoader()),
              )
            else if (results == null) ...[
              Text(
                tr('I.N.T.R.A. cannot be reached right now.'),
                key: const ValueKey('intra-error'),
              ),
              TextButton(
                key: const ValueKey('intra-retry'),
                onPressed: _search.retry,
                child: Text(tr('Try again')),
              ),
            ] else if (results.isEmpty)
              Text(
                tr('Nothing found. Try a larger range.'),
                key: const ValueKey('intra-nothing'),
              )
            else
              for (final (i, r) in results.indexed)
                _ResultRow(key: ValueKey('intra-$i'), rank: i + 1, result: r),
            Padding(
              key: const ValueKey('intra-source'),
              padding: const EdgeInsets.only(top: 6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  tr(
                    'Recommendations by I.N.T.R.A. ({url}), from data '
                    'players report through EDDN.',
                    {'url': intraUrl},
                  ),
                  style: text.bodySmall?.copyWith(color: EdnaTheme.label),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({super.key, required this.rank, required this.result});

  final int rank;
  final IntraResult result;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (result.shop case final shop?)
          _SystemBlock(label: tr('Shop'), system: shop, rank: rank, shop: true),
        if (result.arena case final arena?)
          _SystemBlock(
            label: tr('Arena'),
            system: arena,
            rank: result.shop == null ? rank : null,
            shop: false,
          ),
      ],
    ),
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
              ResKind.values.byName(kind.toLowerCase()).label,
              ?res.body,
              if (res.distanceLs != null) ls(res.distanceLs!),
            ].join('  ·  '),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SystemNameRow(
          name: system.name,
          address: system.address?.toString(),
          title: '${rank == null ? '' : '$rank.  '}$label: ${system.name}',
        ),
        for (final line in lines)
          Text(line, softWrap: false, style: text.bodySmall),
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
