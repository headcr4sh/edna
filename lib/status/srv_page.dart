import 'package:material_ui/material_ui.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/location_lamp.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/telemetry_widgets.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/l10n/tr.dart';

/// The state of the Surface Reconnaissance Vehicle the player is in. Shown
/// only while the player is in an SRV, see `PlayerLocation`.
class SrvPage extends StatelessWidget {
  const SrvPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    final journal = PlayerJournal();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: Listenable.merge([session, journal]),
        builder: (final context, _) {
          if (session.isLoading) {
            return const EliteSpinner(size: 80);
          }
          final status = journal.lastKnownStatus;
          final body = session.location?.body ?? tr('Unknown');
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              EdnaTheme.buildPanel(
                children: [
                  EdnaTheme.buildHeader(
                    tr('Surface Vehicle'),
                    Icons.directions_car,
                  ),
                  LocationLamp(
                    label: tr('Surface'),
                    isOn: true,
                    icon: Icons.public,
                    onText: '',
                    offText: '',
                  ),
                  LocationLamp(
                    label: body,
                    isOn: true,
                    icon: Icons.terrain,
                    onText: '',
                    offText: '',
                  ),
                ],
              ),
              if (status.latitude != null) ...[
                const SizedBox(height: 16),
                EdnaTheme.buildPanel(
                  children: [
                    EdnaTheme.buildHeader(tr('Position'), Icons.my_location),
                    ...positionRows(status),
                    if (status.destination?.name != null)
                      DestinationLine(status),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              EdnaTheme.buildPanel(
                children: [
                  EdnaTheme.buildHeader(tr('Systems'), Icons.tune),
                  LocationLamp(
                    label: tr('Lights'),
                    isOn: status.lightsOn,
                    icon: Icons.light_mode_outlined,
                  ),
                  LocationLamp(
                    label: tr('High beams'),
                    isOn: status.srvHighBeam,
                    icon: Icons.highlight,
                  ),
                  LocationLamp(
                    label: tr('Handbrake'),
                    isOn: status.srvHandbrake,
                    icon: Icons.local_parking,
                  ),
                  LocationLamp(
                    label: tr('Turret deployed'),
                    isOn: status.srvTurretDeployed,
                    icon: Icons.gps_fixed,
                  ),
                  LocationLamp(
                    label: tr('Under ship'),
                    isOn: status.srvUnderShip,
                    icon: Icons.flight_takeoff,
                  ),
                  LocationLamp(
                    label: tr('Drive assist'),
                    isOn: status.srvDriveAssist,
                    icon: Icons.assistant_outlined,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
