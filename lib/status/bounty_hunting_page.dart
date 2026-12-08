import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/intra/intra_lookup.dart';
import 'package:edna/intra/intra_model.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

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

  Future<List<IntraResult>>? _results;

  /// The place [_results] were searched around.
  String? _searchedFrom;

  static const _ranges = <double?>[25, 50, 100, 200, null];

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void didUpdateWidget(final BountyHuntingView old) {
    super.didUpdateWidget(old);
    // Once the position of the player becomes known, or they jumped, the
    // results are of another place: search again.
    if (widget.from?.name != _searchedFrom) _search();
  }

  void _search() {
    final from = widget.from;
    _searchedFrom = from?.name;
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
  Widget build(final BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      key: const PageStorageKey('bounty-hunting'),
      padding: const EdgeInsets.all(12),
      children: [
        _Panel(
          children: [
            SegmentedButton<IntraMode>(
              key: const ValueKey('intra-mode'),
              segments: [
                ButtonSegment(
                  value: IntraMode.shopAndArena,
                  label: Text(tr('Shop & Arena')),
                ),
                ButtonSegment(value: IntraMode.shop, label: Text(tr('Shops'))),
                ButtonSegment(
                  value: IntraMode.arena,
                  label: Text(tr('Arenas')),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (final s) => _change(() => _mode = s.first),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (widget.from != null)
                  DropdownButton<double?>(
                    key: const ValueKey('intra-range'),
                    value: _range,
                    items: [
                      for (final r in _ranges)
                        DropdownMenuItem(
                          value: r,
                          child: Text(
                            r == null
                                ? tr('Anywhere')
                                : tr('Within {ly} ly', {'ly': r.round()}),
                          ),
                        ),
                    ],
                    onChanged: (final r) => _change(() => _range = r),
                  ),
                if (_mode != IntraMode.shop)
                  FilterChip(
                    key: const ValueKey('intra-cnb'),
                    label: Text(tr('Compromised Nav Beacon')),
                    selected: _requireCnb,
                    onSelected: (final on) => _change(() => _requireCnb = on),
                  ),
              ],
            ),
            Text(
              widget.from == null
                  ? tr('Your position is not known: the best places anywhere.')
                  : tr('Around {system}, best first.', {
                      'system': widget.from!.name,
                    }),
              style: text.bodySmall,
            ),
          ],
        ),
        FutureBuilder<List<IntraResult>>(
          future: _results,
          builder: (final context, final snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              return _Panel(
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
              return _Panel(
                children: [Text(tr('Nothing found. Try a larger range.'))],
              );
            }
            return Column(
              children: [
                for (final (i, r) in results.indexed)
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
              'Recommendations by I.N.T.R.A. ({url}), from data players '
              'report through EDDN.',
              {'url': intraUrl},
            ),
            style: text.bodySmall,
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
  Widget build(final BuildContext context) => _Panel(
    children: [
      if (result.shop case final shop?)
        _SystemBlock(label: tr('Shop'), system: shop, rank: rank, shop: true),
      if (result.shop != null && result.arena != null)
        const Divider(height: 16),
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
    String ls(final int d) => '${_grouped(d)} ls';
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

/// 1234567 as `1,234,567`.
String _grouped(final int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

class _Panel extends StatelessWidget {
  const _Panel({required this.children});

  final List<Widget> children;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: EdnaTheme.panelBg,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: EdnaTheme.panelBorder),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    ),
  );
}
