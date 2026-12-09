import 'package:material_ui/material_ui.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/theme/edna_theme.dart';

/// One labelled value row of a telemetry panel.
class TelemetryRow extends StatelessWidget {
  const TelemetryRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Row(
      children: [
        Icon(icon, color: EdnaTheme.orange, size: 22),
        const SizedBox(width: 12),
        Expanded(child: Text(label)),
        Text(
          value,
          style: TextStyle(
            color: EdnaTheme.orange,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
}

/// The power distribution: three bars of eight half pips.
class PipsBar extends StatelessWidget {
  const PipsBar(this.pips, {super.key});

  final Pips pips;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _bar(tr('SYS'), pips.system),
        _bar(tr('ENG'), pips.engines),
        _bar(tr('WEP'), pips.weapons),
      ],
    ),
  );

  Widget _bar(final String label, final int halfPips) => Column(
    children: [
      Text(label, style: const TextStyle(fontSize: 11, letterSpacing: 1.5)),
      const SizedBox(height: 4),
      Row(
        children: [
          for (var i = 0; i < 4; i++)
            Container(
              key: ValueKey('pip-$label-$i'),
              width: 14,
              height: 10,
              margin: const EdgeInsets.symmetric(horizontal: 1),
              color: halfPips >= (i + 1) * 2
                  ? EdnaTheme.orange
                  : halfPips == i * 2 + 1
                  ? EdnaTheme.orange.withValues(alpha: 0.45)
                  : EdnaTheme.textDisabled,
            ),
        ],
      ),
      Text(
        (halfPips / 2).toStringAsFixed(1),
        style: const TextStyle(fontSize: 11),
      ),
    ],
  );
}

/// The fuel tanks of the ship: main tank and reservoir in tons.
class FuelGauge extends StatelessWidget {
  const FuelGauge(this.status, {super.key, this.capacity});

  final Status status;

  /// Tons the main tank holds, if known; the bar is empty without it.
  final double? capacity;

  @override
  Widget build(final BuildContext context) {
    final main = status.fuelMain;
    if (main == null) return const SizedBox.shrink();
    final reservoir = status.fuelReservoir ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.local_gas_station,
                color: status.lowFuel ? EdnaTheme.danger : EdnaTheme.orange,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(tr('Fuel'))),
              Text(
                tr('{main} t + {reservoir} t', {
                  'main': main.toStringAsFixed(2),
                  'reservoir': reservoir.toStringAsFixed(2),
                }),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            key: const ValueKey('fuel-gauge'),
            value: capacity != null && capacity! > 0
                ? (main / capacity!).clamp(0.0, 1.0)
                : 0,
            color: status.lowFuel ? EdnaTheme.danger : EdnaTheme.orange,
          ),
        ],
      ),
    );
  }
}

/// The text of a legal state; for one E.D.N.A. does not know (new states come
/// with new versions of the game), [raw] as the game wrote it, in words.
String legalStateText(final LegalState state, {final String? raw}) =>
    switch (state) {
      LegalState.clean => tr('Clean'),
      LegalState.illegalCargo => tr('Illegal cargo'),
      LegalState.speeding => tr('Speeding'),
      LegalState.wanted => tr('Wanted'),
      LegalState.hostile => tr('Hostile'),
      LegalState.passengerWanted => tr('Wanted passenger'),
      LegalState.warrant => tr('Warrant'),
      LegalState.other when raw != null && raw.trim().isNotEmpty =>
        raw.trim().replaceAllMapped(RegExp(r'(?<=[a-z])(?=[A-Z])'), (_) => ' '),
      LegalState.other => tr('Unknown'),
    };

/// A badge with the legal state of the commander.
class LegalBadge extends StatelessWidget {
  const LegalBadge(this.state, {super.key, this.raw});

  final LegalState state;

  /// What `Status.json` says, shown for states E.D.N.A. does not know.
  final String? raw;

  @override
  Widget build(final BuildContext context) {
    final color = switch (state) {
      LegalState.clean => EdnaTheme.ok,
      // Unknown: neither good nor necessarily bad.
      LegalState.other => EdnaTheme.warn,
      _ => EdnaTheme.danger,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(Icons.gavel, color: color),
          const SizedBox(width: 12),
          Expanded(child: Text(tr('Legal state'))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              border: Border.all(color: color),
              borderRadius: BorderRadius.circular(2),
            ),
            child: Text(
              legalStateText(state, raw: raw).toUpperCase(),
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

String _coordinate(final double value, final String pos, final String neg) =>
    '${value.abs().toStringAsFixed(4)}° ${value >= 0 ? pos : neg}';

/// Latitude, longitude, altitude and heading, as far as the game wrote them.
List<Widget> positionRows(final Status status) => [
  if (status.latitude != null && status.longitude != null)
    TelemetryRow(
      icon: Icons.my_location,
      label: tr('Position'),
      value:
          '${_coordinate(status.latitude!, 'N', 'S')}  '
          '${_coordinate(status.longitude!, 'E', 'W')}',
    ),
  if (status.heading != null)
    TelemetryRow(
      icon: Icons.explore,
      label: tr('Heading'),
      value: '${status.heading}°',
    ),
  if (status.altitude != null)
    TelemetryRow(
      icon: Icons.height,
      label: tr('Altitude'),
      value: '${formatNumber(status.altitude!.round())} m',
    ),
  if (status.gravity != null)
    TelemetryRow(
      icon: Icons.south,
      label: tr('Gravity'),
      value: '${status.gravity!.toStringAsFixed(2)} g',
    ),
];

/// The destination the player has selected, as one line. `null` if none.
String? destinationText(final Status status) {
  return status.destination?.name;
}

/// A line telling the selected destination, e.g. on the system map.
class DestinationLine extends StatelessWidget {
  const DestinationLine(this.status, {super.key});

  final Status status;

  @override
  Widget build(final BuildContext context) {
    final text = destinationText(status);
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Icon(Icons.flag, color: EdnaTheme.orange, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(tr('Destination: {name}', {'name': text}))),
        ],
      ),
    );
  }
}
