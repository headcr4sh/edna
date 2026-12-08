import 'package:edna/carrier/carrier_tracker.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show showSystemOnGalaxyMap;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_panel.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:material_ui/material_ui.dart';

/// The fleet carrier of the player: where it is, when it jumps, tritium,
/// money, crew services and who may dock.
class CarrierPage extends StatelessWidget {
  const CarrierPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) => session.isLoading
            ? const EliteSpinner(size: 80)
            : CarrierView(
                carrier: session.carrier,
                onShowSystem: showSystemOnGalaxyMap,
              ),
      ),
    );
  }
}

/// Text for a crew [role] of the journal: `CarrierFuel` is "Carrier Fuel".
String serviceTitle(final String role) =>
    tr(role.replaceAllMapped(RegExp(r'(?<=[a-z])(?=[A-Z])'), (_) => ' '));

class CarrierView extends StatelessWidget {
  const CarrierView({
    super.key,
    required this.carrier,
    this.onShowSystem,
    this.now,
  });

  final CarrierState carrier;
  final void Function(String system)? onShowSystem;

  /// The time to count down from; the clock if not given.
  final DateTime? now;

  Widget _row(final String label, final String? value, {final Key? key}) =>
      value == null
      ? const SizedBox.shrink()
      : Padding(
          key: key,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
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

  @override
  Widget build(final BuildContext context) {
    if (!carrier.isKnown) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            tr(
              'No fleet carrier known yet. Open the carrier management in the game.',
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    // The countdown goes on while nothing else happens.
    return StreamBuilder<int>(
      stream: Stream.periodic(const Duration(seconds: 1), (i) => i),
      builder: (final context, _) => _content(context, now ?? DateTime.now()),
    );
  }

  Widget _content(final BuildContext context, final DateTime at) {
    final c = carrier;
    final countdown = c.countdown(at);
    final plan = c.pendingJump(at);
    final system = c.systemAt(at);
    return ListView(
      key: const PageStorageKey('carrier'),
      padding: const EdgeInsets.all(12),
      children: [
        EdnaPanel(
          title: [?c.name, if (c.callsign != null) '(${c.callsign})'].join(' '),
          children: [
            InkWell(
              onTap: system == null ? null : () => onShowSystem?.call(system),
              child: _row(
                tr('In system'),
                system,
                key: const ValueKey('carrier-system'),
              ),
            ),
            _row(
              tr('Tritium'),
              c.tritium == null ? null : '${formatNumber(c.tritium!)} t',
            ),
            _row(
              tr('Jump range'),
              c.jumpRange == null
                  ? null
                  : '${c.jumpRange!.toStringAsFixed(1)} ${tr('ly')}',
            ),
            _row(
              tr('Free space'),
              c.spaceFree == null
                  ? null
                  : '${formatNumber(c.spaceFree!)} / ${formatNumber(c.spaceTotal ?? c.spaceFree!)}',
            ),
          ],
        ),
        EdnaPanel(
          title: tr('Jump'),
          children: [
            if (plan == null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  tr('No jump requested.'),
                  key: const ValueKey('carrier-no-jump'),
                ),
              )
            else
              ListTile(
                key: const ValueKey('carrier-jump'),
                leading: Icon(Icons.rocket_launch, color: EdnaTheme.orange),
                title: Text(tr('Jump to {system}', {'system': plan.system})),
                subtitle: Text(
                  tr('departs in {time}', {
                    'time': _clock(countdown ?? Duration.zero),
                  }),
                ),
                onTap: () => onShowSystem?.call(plan.system),
              ),
            if (c.pendingDecommission)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  c.decommission == null
                      ? tr('Decommissioning is pending.')
                      : tr('Decommissioning: scrapped {time}', {
                          'time': c.decommission!
                              .toLocal()
                              .toString()
                              .split('.')
                              .first,
                        }),
                  key: const ValueKey('carrier-decommission'),
                  style: TextStyle(color: EdnaTheme.danger),
                ),
              ),
          ],
        ),
        EdnaPanel(
          title: tr('Finance'),
          children: [
            _row(
              tr('Balance'),
              c.balance == null ? null : formatCredits(c.balance!),
            ),
            _row(
              tr('Reserve'),
              c.reserve == null ? null : formatCredits(c.reserve!),
            ),
            _row(
              tr('Available'),
              c.available == null ? null : formatCredits(c.available!),
            ),
            _row(tr('Tax rate'), c.taxRate == null ? null : '${c.taxRate} %'),
          ],
        ),
        EdnaPanel(
          title: tr('Services'),
          children: [
            _row(tr('Docking access'), c.dockingAccess),
            _row(
              tr('Notorious players allowed'),
              c.allowNotorious == null
                  ? null
                  : (c.allowNotorious! ? tr('Yes') : tr('No')),
            ),
            for (final s in c.services)
              _row(
                serviceTitle(s.role),
                !s.activated
                    ? tr('off')
                    : (s.enabled == false ? tr('paused') : tr('active')),
                key: ValueKey('service-${s.role}'),
              ),
          ],
        ),
      ],
    );
  }

  static String _clock(final Duration d) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return total >= 3600 ? '${total ~/ 3600}:$m:$s' : '$m:$s';
  }
}
