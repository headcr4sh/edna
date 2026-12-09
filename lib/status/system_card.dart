import 'package:edna/galaxy_map/galactic_centre.dart';
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/system_lookup.dart' show SystemDetails;
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart' show HudFx;
import 'package:material_ui/material_ui.dart';

/// The card of a system picked on the galaxy map: what it is on the left,
/// and on the right what matters for the next jump at a glance - fuel, a
/// neutron star to boost from, and whether it leads towards the galactic
/// centre, the Bubble and Colonia or away from them.
class SystemCard extends StatelessWidget {
  const SystemCard({
    super.key,
    required this.system,
    required this.from,
    this.jumpRange,
    required this.details,
    required this.onClose,
  });

  final GalaxySystem system;

  /// Where the player is, `null` if not known.
  final GalaxySystem? from;
  final double? jumpRange;

  /// What EDSM knows; `null` in the future if it could not be asked.
  final Future<SystemDetails?> details;
  final VoidCallback onClose;

  /// Side by side from this width on, one above the other below it.
  static const double _sideBySide = 520;

  @override
  Widget build(final BuildContext context) => Container(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.5,
    ),
    decoration: BoxDecoration(
      color: EdnaTheme.panelBg,
      border: Border.all(color: EdnaTheme.panelBorder, width: 1.5),
      borderRadius: BorderRadius.circular(4),
    ),
    child: FutureBuilder<SystemDetails?>(
      future: details,
      builder: (final context, final snapshot) {
        final loading = snapshot.connectionState != ConnectionState.done;
        final d = snapshot.data;
        return LayoutBuilder(
          builder: (final context, final constraints) {
            final wide = constraints.maxWidth >= _sideBySide;
            final facts = _Facts(
              system: system,
              from: from,
              jumpRange: jumpRange,
              details: d,
              loading: loading,
            );
            final glance = _Glance(
              system: system,
              from: from,
              details: d,
              loading: loading,
            );
            return Stack(
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 10, 40, 10),
                  child: wide
                      ? IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: facts),
                              VerticalDivider(
                                width: 24,
                                color: EdnaTheme.panelBorder.withValues(
                                  alpha: 0.4,
                                ),
                              ),
                              SizedBox(width: 230, child: glance),
                            ],
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            facts,
                            Divider(
                              height: 16,
                              color: EdnaTheme.panelBorder.withValues(
                                alpha: 0.4,
                              ),
                            ),
                            glance,
                          ],
                        ),
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: tr('Close'),
                    onPressed: onClose,
                  ),
                ),
              ],
            );
          },
        );
      },
    ),
  );
}

/// The general data of the system: name, where it is, the way there and
/// what EDSM knows.
class _Facts extends StatelessWidget {
  const _Facts({
    required this.system,
    required this.from,
    required this.jumpRange,
    required this.details,
    required this.loading,
  });

  final GalaxySystem system;
  final GalaxySystem? from;
  final double? jumpRange;
  final SystemDetails? details;
  final bool loading;

  @override
  Widget build(final BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    final f = from;
    final here = f != null && f.name == system.name;
    final jump = f == null || here ? null : system.distanceTo(f);
    final range = jumpRange;
    final d = details;
    final rows = <(String, String)>[
      if (d != null) ...[
        if (d.primaryStarType != null) (tr('Star'), d.primaryStarType!),
        if (d.allegiance != null) (tr('Allegiance'), d.allegiance!),
        if (d.government != null) (tr('Government'), d.government!),
        if (d.faction != null)
          (
            tr('Controlling faction'),
            '${d.faction}'
                '${d.factionState == null ? '' : ' (${d.factionState})'}',
          ),
        if (d.economy != null)
          (
            tr('Economy'),
            '${d.economy}'
                '${d.secondEconomy == null || d.secondEconomy == 'None' ? '' : ' / ${d.secondEconomy}'}',
          ),
        if (d.security != null) (tr('Security'), d.security!),
        if (d.population != null)
          (tr('Population'), formatNumber(d.population!)),
        if (d.permit != null) (tr('Permit'), d.permit!),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          system.name,
          style: TextStyle(
            color: EdnaTheme.orange,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 2),
        Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (here) Text(tr('You are here'), style: small),
            if (jump != null)
              Text(
                tr('{distance} from {name}', {
                  'distance': formatLightYears(jump),
                  'name': f!.name,
                }),
                style: small,
              ),
            if (jump != null && range != null && range > 0)
              Text(
                jump <= range
                    ? tr('in jump range')
                    : tr('{n} jumps at least', {'n': (jump / range).ceil()}),
                key: const ValueKey('card-reach'),
                style: small?.copyWith(
                  color: jump <= range ? EdnaTheme.ok : EdnaTheme.label,
                ),
              ),
          ],
        ),
        Text(
          '${system.x.toStringAsFixed(1)} / '
          '${system.y.toStringAsFixed(1)} / '
          '${system.z.toStringAsFixed(1)} ly',
          style: small?.copyWith(color: EdnaTheme.textMediumEmphasis),
        ),
        if (system.visits != null)
          Text(
            system.lastVisit == null
                ? tr('Visited {count}×', {'count': system.visits})
                : tr('Visited {count}×, last on {date}', {
                    'count': system.visits,
                    'date': formatDate(system.lastVisit!),
                  }),
            style: small?.copyWith(color: EdnaTheme.textMediumEmphasis),
          ),
        if (!loading && d == null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              tr('Details are not available right now.'),
              style: small,
            ),
          ),
        if (rows.isNotEmpty) ...[
          const SizedBox(height: 8),
          Table(
            columnWidths: const {
              0: IntrinsicColumnWidth(),
              1: FlexColumnWidth(),
            },
            children: [
              for (final (label, value) in rows)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 12, bottom: 2),
                      child: Text(
                        label,
                        style: small?.copyWith(color: EdnaTheme.label),
                      ),
                    ),
                    Text(value, style: small),
                  ],
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// What matters for the next jump: lamps for fuel and a neutron star, and
/// how far the system is from the places a commander finds their way by.
class _Glance extends StatelessWidget {
  const _Glance({
    required this.system,
    required this.from,
    required this.details,
    required this.loading,
  });

  final GalaxySystem system;
  final GalaxySystem? from;
  final SystemDetails? details;
  final bool loading;

  @override
  Widget build(final BuildContext context) {
    final d = details;
    final scoopable = d?.primaryStarScoopable;
    final starKnown = d?.primaryStarType != null;
    final neutron = d?.primaryStarType?.toLowerCase().contains('neutron');
    final f = from;
    final moving = f != null && f.name != system.name;
    final jump = moving ? system.distanceTo(f) : null;
    final lampState = loading
        ? _Lamp.pending
        : (!starKnown && scoopable == null ? _Lamp.unknown : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _LampRow(
          key: const ValueKey('card-scoop'),
          lamp:
              lampState ??
              switch (scoopable) {
                true => _Lamp.good,
                false => _Lamp.bad,
                null => _Lamp.unknown,
              },
          text: switch (scoopable) {
            true => tr('Scoopable'),
            false => tr('Not scoopable'),
            null => tr('Fuel unknown'),
          },
          tooltip: tr('Whether the main star gives fuel, as EDSM knows it'),
        ),
        _LampRow(
          key: const ValueKey('card-neutron'),
          lamp:
              lampState ??
              (neutron == true
                  ? _Lamp.neutron
                  : (neutron == false ? _Lamp.off : _Lamp.unknown)),
          text: neutron == true ? tr('Neutron star') : tr('No neutron star'),
          tooltip: tr(
            'Whether the main star is a neutron star, whose jet cones '
            'supercharge the frame shift drive',
          ),
        ),
        const SizedBox(height: 8),
        _DistanceRow(
          key: const ValueKey('card-centre'),
          label: tr('Galactic centre'),
          target: galacticCentre,
          system: system,
          from: moving ? f : null,
          jump: jump,
        ),
        _DistanceRow(
          key: const ValueKey('card-sol'),
          label: tr('Bubble (Sol)'),
          place: tr('the Bubble'),
          target: sol,
          system: system,
          from: moving ? f : null,
          jump: jump,
        ),
        _DistanceRow(
          key: const ValueKey('card-colonia'),
          label: colonia.name,
          place: colonia.name,
          target: colonia,
          system: system,
          from: moving ? f : null,
          jump: jump,
        ),
      ],
    );
  }
}

enum _Lamp { good, bad, neutron, off, unknown, pending }

/// A lamp of the console and what it means.
class _LampRow extends StatelessWidget {
  const _LampRow({
    super.key,
    required this.lamp,
    required this.text,
    required this.tooltip,
  });

  final _Lamp lamp;
  final String text;
  final String tooltip;

  @override
  Widget build(final BuildContext context) {
    final color = switch (lamp) {
      _Lamp.good => EdnaTheme.ok,
      _Lamp.bad => EdnaTheme.danger,
      _Lamp.neutron => const Color(0xFF8FD8FF),
      _Lamp.off || _Lamp.unknown || _Lamp.pending => EdnaTheme.label,
    };
    final lit =
        lamp == _Lamp.good || lamp == _Lamp.bad || lamp == _Lamp.neutron;
    final small = Theme.of(context).textTheme.bodySmall;
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: lit ? color : Colors.transparent,
                border: Border.all(
                  color: color.withValues(alpha: lit ? 1 : 0.6),
                ),
                boxShadow: lit ? HudFx.bloom(color, strength: 0.6) : null,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                lamp == _Lamp.pending ? '…' : text,
                style: small?.copyWith(
                  color: lit ? color : EdnaTheme.textMediumEmphasis,
                  fontWeight: lit ? FontWeight.w600 : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How far [system] is from [target], and - from where the player is -
/// whether the jump leads closer, farther or about as far.
class _DistanceRow extends StatelessWidget {
  const _DistanceRow({
    super.key,
    required this.label,
    this.place,
    required this.target,
    required this.system,
    required this.from,
    required this.jump,
  });

  final String label;

  /// The name of [target] in the tooltip, `null` for the galactic centre.
  final String? place;
  final GalaxySystem target;
  final GalaxySystem system;
  final GalaxySystem? from;
  final double? jump;

  @override
  Widget build(final BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    final f = from;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: small?.copyWith(color: EdnaTheme.label)),
          ),
          Text(
            formatLightYears(system.distanceTo(target)),
            style: small?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          SizedBox(
            width: 76,
            child: Align(
              alignment: Alignment.centerRight,
              child: f == null
                  ? null
                  : CentreDeltaChip(
                      delta: system.distanceTo(target) - f.distanceTo(target),
                      jump: jump,
                      place: place,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
