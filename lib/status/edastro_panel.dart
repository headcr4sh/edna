import 'package:edna/edastro/edastro.dart';
import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/l10n/dates.dart' show formatDate;
import 'package:edna/l10n/numbers.dart' show formatNumber;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:material_ui/material_ui.dart';

/// What EDAstro knows about the system the player is in: its entry in the
/// Galactic Exploration Catalog, or the nearest one, and what commanders
/// reported there. Nothing while EDAstro knows nothing.
class EdastroPanel extends StatefulWidget {
  const EdastroPanel({
    super.key,
    required this.system,
    required this.ask,
    this.position,
  });

  /// The name of the system, to shorten the names of its bodies.
  final String system;
  final Future<EdastroSystem> Function() ask;

  /// Where the system is, for the distance to the nearest destination.
  final ({double x, double y, double z})? position;

  @override
  State<EdastroPanel> createState() => _EdastroPanelState();
}

class _EdastroPanelState extends State<EdastroPanel> {
  late final Future<EdastroSystem> _answer = widget.ask();

  String _body(final String name) => name.startsWith('${widget.system} ')
      ? name.substring(widget.system.length + 1)
      : name;

  @override
  Widget build(final BuildContext context) => FutureBuilder<EdastroSystem>(
    future: _answer,
    builder: (final context, final snapshot) {
      final small = Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: EdnaTheme.textMediumEmphasis);
      if (snapshot.hasError) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Text(
            tr('EDAstro could not be asked about this system.'),
            key: const ValueKey('edastro-error'),
            style: small,
          ),
        );
      }
      final s = snapshot.data;
      if (s == null || s.isEmpty) return const SizedBox.shrink();
      return EdnaPanel(
        key: const ValueKey('edastro'),
        title: tr('Reported to EDAstro'),
        collapsible: true,
        children: [
          if (s.poi case final poi?)
            _poi(poi, tr('Galactic Exploration Catalog'), small),
          if (s.nearest case final poi?)
            _poi(poi, tr('Nearest catalogued destination'), small),
          if (s.codex.isNotEmpty) ...[
            _heading(tr('Codex entries')),
            for (final c in s.codex)
              _line(
                c.name,
                c.reported == null
                    ? null
                    : tr('first {date}', {'date': formatDate(c.reported!)}),
              ),
          ],
          if (s.organics.isNotEmpty) ...[
            _heading(tr('Organisms')),
            for (final e in s.organics.entries)
              _line(
                _body(e.key),
                e.value.map((o) => o.species).toSet().join(', '),
              ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              tr(
                'What commanders reported to EDAstro by CMDR Orvidius, '
                'CC BY-NC-SA 3.0.',
              ),
              key: const ValueKey('edastro-credit'),
              style: small,
            ),
          ),
        ],
      );
    },
  );

  Widget _poi(
    final EdastroPoi poi,
    final String label,
    final TextStyle? small,
  ) {
    final distance = widget.system == poi.system ? null : _distance(poi);
    return ListTile(
      key: ValueKey('edastro-poi-${poi.url}'),
      dense: true,
      title: Text(label, style: small),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              poi.name,
              ?poi.type,
              if (distance != null)
                tr('{ly} ly', {'ly': formatNumber(distance.round())}),
            ].join(' · '),
            style: TextStyle(
              color: EdnaTheme.orange,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (poi.summary case final summary? when summary.isNotEmpty)
            Text(summary),
        ],
      ),
      trailing: IconButton(
        tooltip: tr('Open in EDAstro'),
        icon: const Icon(Icons.open_in_new, size: 18),
        onPressed: () => openLink(poi.url),
      ),
    );
  }

  double? _distance(final EdastroPoi poi) => switch (widget.position) {
    final p? => poi.distanceFrom(p.x, p.y, p.z),
    null => null,
  };

  Widget _heading(final String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
  );

  Widget _line(final String label, final String? value) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label)),
        if (value != null)
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(color: EdnaTheme.orange),
            ),
          ),
      ],
    ),
  );
}
