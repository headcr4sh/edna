import 'package:edna/emergency/open_link.dart';
import 'package:edna/codex/coriolis.dart';
import 'package:edna/codex/coriolis_catalogue.dart'
    show coriolisAsOf, coriolisModules;
import 'package:edna/codex/codex.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

/// Opens [entry]: its stats in E.D.N.A. where it has them, its article on
/// the wiki otherwise.
Future<void> openCodexEntry(
  final BuildContext context,
  final CodexEntry entry, {
  final Future<bool> Function(Uri url) onOpen = openLink,
  final Map<String, int>? materials,
}) async {
  if (!entry.hasDetails) {
    await onOpen(wikiLink(entry.name));
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          CodexDetailPage(entry: entry, onOpen: onOpen, materials: materials),
    ),
  );
}

/// The materials of the ship by English name, lower case: how many the
/// commander has. Empty while the journal has not told.
Map<String, int> ownedMaterials() => {
  for (final s in SessionStorage().shipMaterials)
    s.title.toLowerCase(): s.count,
};

/// The stats of a ship, a module, a blueprint or an experimental effect, from
/// coriolis-data; the wiki is a tap away for what has changed since.
class CodexDetailPage extends StatelessWidget {
  const CodexDetailPage({
    super.key,
    required this.entry,
    this.onOpen = openLink,
    this.materials,
  });

  final CodexEntry entry;
  final Future<bool> Function(Uri url) onOpen;

  /// How many of each material the commander has, see [ownedMaterials].
  final Map<String, int>? materials;

  @override
  Widget build(final BuildContext context) {
    final owned = materials ?? ownedMaterials();
    final body = switch (entry.kind) {
      CodexKind.ship => _ship(shipSpecOf(entry.name)!),
      CodexKind.module => _module(context, entry.name),
      CodexKind.engineer => _engineer(context, entry.name),
      CodexKind.engineering => switch (blueprintOf(entry.id ?? '')) {
        final b? => _blueprint(context, b, owned),
        null => _experimental(context, experimentalOf(entry.id ?? '')!, owned),
      },
      _ => const <Widget>[],
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(entry.name),
        actions: [
          IconButton(
            key: const ValueKey('codex-detail-wiki'),
            icon: const Icon(Icons.open_in_new),
            tooltip: tr('Latest on the wiki'),
            onPressed: () => onOpen(wikiLink(entry.name)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          ...body,
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
            child: Text(
              tr(
                'Stats from coriolis-data by EDCD ({date}), game data of '
                'Frontier Developments plc. The game may have changed since: '
                'the wiki has the latest.',
                {'date': coriolisAsOf},
              ),
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: EdnaTheme.textDisabled),
            ),
          ),
        ],
      ),
    );
  }

  // --- Ships

  List<Widget> _ship(final ShipSpec s) {
    String sizes(final Iterable<int> list) {
      final counts = <int, int>{};
      for (final n in list) {
        counts[n] = (counts[n] ?? 0) + 1;
      }
      final keys = counts.keys.toList()..sort((a, b) => b.compareTo(a));
      return keys.map((k) => '${counts[k]}× ${hardpointSize(k)}').join(', ');
    }

    return [
      EdnaPanel(
        key: const ValueKey('codex-ship-hull'),
        title: tr('Hull'),
        children: [
          _Row(tr('Manufacturer'), s.manufacturer),
          _Row(tr('Landing pad'), padSize(s.size)),
          _Row(tr('Price'), formatCredits(s.cost)),
          _Row(tr('Hull mass'), '${formatDecimal(s.hullMass)} t'),
          _Row(
            tr('Speed / boost'),
            '${formatDecimal(s.speed)} / ${formatDecimal(s.boost)} m/s',
          ),
          _Row(tr('Armour'), formatDecimal(s.armour)),
          _Row(tr('Shields'), '${formatDecimal(s.shields)} MJ'),
          _Row(tr('Hardness'), formatDecimal(s.hardness)),
          _Row(tr('Mass lock factor'), '${s.masslock}'),
          _Row(tr('Crew seats'), '${s.crew}'),
        ],
      ),
      EdnaPanel(
        key: const ValueKey('codex-ship-slots'),
        title: tr('Slots'),
        children: [
          _Row(tr('Hardpoints'), sizes(s.hardpoints)),
          _Row(tr('Utility mounts'), '${s.utility}'),
          for (final (i, name) in coreSlotNames().indexed)
            if (i < s.core.length) _Row(name, tr('Size {n}', {'n': s.core[i]})),
          _Row(
            tr('Optional internals'),
            [
              for (final (size, only) in s.internals)
                only == null ? '$size' : '$size (${restrictedSlotName(only)})',
            ].join(', '),
          ),
        ],
      ),
    ];
  }

  // --- Modules

  List<Widget> _module(final BuildContext context, final String name) {
    final variants = coriolisModules[name]!;
    final keys = <String>[];
    for (final v in variants) {
      for (final k in v.stats.keys) {
        if (!keys.contains(k)) keys.add(k);
      }
    }
    final mounts = variants.any((v) => v.mount != null);
    String head(final String key) {
      final (label, unit) = moduleStatLabel(key);
      return unit.isEmpty ? label : '$label ($unit)';
    }

    final style = Theme.of(context).textTheme.bodySmall;
    final headStyle = style?.copyWith(
      color: EdnaTheme.orange,
      fontWeight: FontWeight.bold,
    );
    Widget cell(final String text, {final bool header = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Text(text, style: header ? headStyle : style),
    );
    final (blueprints, experimentals) = engineeringFor(name);
    return [
      EdnaPanel(
        key: const ValueKey('codex-module-variants'),
        title: tr('Sizes and ratings'),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              border: TableBorder(
                horizontalInside: BorderSide(
                  color: EdnaTheme.panelBorder.withValues(alpha: 0.5),
                ),
              ),
              children: [
                TableRow(
                  children: [
                    cell(tr('Size'), header: true),
                    cell(tr('Rating'), header: true),
                    if (mounts) cell(tr('Mount'), header: true),
                    for (final k in keys) cell(head(k), header: true),
                  ],
                ),
                for (final v in variants)
                  TableRow(
                    children: [
                      cell('${v.size}'),
                      cell(v.rating),
                      if (mounts)
                        cell(switch (v.mount) {
                          'Fixed' => tr('Fixed'),
                          'Gimballed' => tr('Gimballed'),
                          'Turreted' => tr('Turreted'),
                          _ => v.mount ?? '',
                        }),
                      for (final k in keys)
                        cell(switch (v.stats[k]) {
                          null => '',
                          final x when k == 'cost' => formatNumber(x.round()),
                          final x => formatDecimal(x),
                        }),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
      if (blueprints.isNotEmpty || experimentals.isNotEmpty)
        EdnaPanel(
          key: const ValueKey('codex-module-engineering'),
          title: tr('Engineering'),
          children: [
            for (final b in blueprints)
              _link(
                context,
                CodexEntry(CodexKind.engineering, b.name, '', b.id),
                tr('Blueprint'),
              ),
            for (final x in experimentals)
              _link(
                context,
                CodexEntry(CodexKind.engineering, x.name, '', x.id),
                tr('Experimental effect'),
              ),
          ],
        ),
    ];
  }

  // --- Engineers

  List<Widget> _engineer(final BuildContext context, final String name) => [
    EdnaPanel(
      key: const ValueKey('codex-engineer-blueprints'),
      title: tr('Blueprints'),
      children: [
        for (final (b, grade) in offeredBy(name))
          _link(
            context,
            CodexEntry(CodexKind.engineering, b.name, '', b.id),
            tr('{modules}, up to grade {grade}', {
              'modules': b.modules.join(', '),
              'grade': grade,
            }),
          ),
      ],
    ),
  ];

  // --- Engineering

  List<Widget> _blueprint(
    final BuildContext context,
    final Blueprint b,
    final Map<String, int> owned,
  ) => [
    _modules(context, b.modules),
    for (final g in b.grades)
      EdnaPanel(
        key: ValueKey('codex-grade-${g.grade}'),
        title: tr('Grade {n}', {'n': g.grade}),
        children: [
          if (g.engineers.isNotEmpty)
            _Row(tr('Engineers'), g.engineers.join(', ')),
          ..._materials(g.materials, owned),
          for (final MapEntry(key: k, value: e) in g.effects.entries)
            _Row(moduleStatLabel(k).$1, _effect(k, e), color: _good(e.good)),
        ],
      ),
  ];

  List<Widget> _experimental(
    final BuildContext context,
    final ExperimentalEffect x,
    final Map<String, int> owned,
  ) => [
    if (x.description.isNotEmpty) EdnaPanel(children: [Text(x.description)]),
    _modules(context, x.modules),
    EdnaPanel(title: tr('Materials'), children: _materials(x.materials, owned)),
  ];

  Widget _modules(final BuildContext context, final List<String> modules) =>
      EdnaPanel(
        title: tr('For'),
        children: [
          for (final m in modules)
            _link(context, CodexEntry(CodexKind.module, m), tr('Module')),
        ],
      );

  /// What a roll costs, and - while the journal tells - how many of each
  /// the commander has.
  List<Widget> _materials(
    final Map<String, int> needed,
    final Map<String, int> owned,
  ) => [
    for (final MapEntry(key: name, value: n) in needed.entries)
      _Row(
        name,
        owned.isEmpty
            ? '×$n'
            : tr('×{n} (you have {have})', {
                'n': n,
                'have': owned[name.toLowerCase()] ?? 0,
              }),
        color: owned.isEmpty
            ? null
            : (owned[name.toLowerCase()] ?? 0) >= n
            ? EdnaTheme.ok
            : EdnaTheme.textDisabled,
      ),
  ];

  static String _effect(final String key, final BlueprintEffect e) {
    final (lo, hi, :percent, good: _) = e;
    final unit = percent ? ' %' : ' ${moduleStatLabel(key).$2}'.trimRight();
    String one(final double v) =>
        '${v > 0 ? '+' : ''}${formatDecimal(v, digits: percent ? 1 : 2)}'
        '${unit.isEmpty ? '' : unit}';
    return lo == hi
        ? one(lo)
        : tr('{from} to {to}', {'from': one(lo), 'to': one(hi)});
  }

  static Color? _good(final bool? good) => switch (good) {
    true => EdnaTheme.ok,
    false => EdnaTheme.danger,
    null => null,
  };

  Widget _link(
    final BuildContext context,
    final CodexEntry e,
    final String kind,
  ) => ListTile(
    key: ValueKey('codex-link-${e.id ?? e.name}'),
    dense: true,
    contentPadding: EdgeInsets.zero,
    title: Text(e.name),
    subtitle: Text(kind),
    trailing: Icon(
      e.hasDetails ? Icons.chevron_right : Icons.open_in_new,
      size: 18,
      color: EdnaTheme.label,
    ),
    onTap: () =>
        openCodexEntry(context, e, onOpen: onOpen, materials: materials),
  );
}

/// 1 to 4 as small to huge.
String hardpointSize(final int size) => switch (size) {
  1 => tr('Small'),
  2 => tr('Medium'),
  3 => tr('Large'),
  4 => tr('Huge'),
  _ => '$size',
};

String padSize(final int size) => switch (size) {
  1 => tr('Small'),
  2 => tr('Medium'),
  3 => tr('Large'),
  _ => '$size',
};

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: const TextStyle(color: EdnaTheme.textMediumEmphasis),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Text(value, style: TextStyle(color: color)),
        ),
      ],
    ),
  );
}
