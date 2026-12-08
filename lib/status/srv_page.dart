import 'package:flutter/material.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/location_lamp.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';

/// The state of the Surface Reconnaissance Vehicle the player is in. Shown
/// only while the player is in an SRV, see `PlayerLocation`.
class SrvPage extends StatelessWidget {
  const SrvPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    final journal = PlayerJournal();
    return Scaffold(
      backgroundColor: EdnaTheme.bgBlack,
      body: ListenableBuilder(
        listenable: Listenable.merge([session, journal]),
        builder: (final context, _) {
          if (session.isLoading) {
            return const EliteSpinner(size: 80);
          }
          final status = journal.status;
          final body = session.location?.body ?? 'Unknown';
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              EdnaTheme.buildPanel(
                children: [
                  EdnaTheme.buildHeader(
                    'Surface Vehicle',
                    Icons.directions_car,
                  ),
                  LocationLamp(
                    label: 'Surface',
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
              const SizedBox(height: 16),
              EdnaTheme.buildPanel(
                children: [
                  EdnaTheme.buildHeader('Systems', Icons.tune),
                  LocationLamp(
                    label: 'Lights',
                    isOn: status.lightsOn,
                    icon: Icons.light_mode_outlined,
                  ),
                  LocationLamp(
                    label: 'High beams',
                    isOn: status.srvHighBeam,
                    icon: Icons.highlight,
                  ),
                  LocationLamp(
                    label: 'Handbrake',
                    isOn: status.srvHandbrake,
                    icon: Icons.local_parking,
                  ),
                  LocationLamp(
                    label: 'Turret deployed',
                    isOn: status.srvTurretDeployed,
                    icon: Icons.gps_fixed,
                  ),
                  LocationLamp(
                    label: 'Under ship',
                    isOn: status.srvUnderShip,
                    icon: Icons.flight_takeoff,
                  ),
                  LocationLamp(
                    label: 'Drive assist',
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
