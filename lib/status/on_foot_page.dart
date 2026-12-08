import 'package:flutter/material.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/location_lamp.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';

/// The state of the commander while on foot: suit, surroundings and where
/// they are. Shown only while the player is on foot, see `PlayerLocation`.
class OnFootPage extends StatelessWidget {
  const OnFootPage({super.key});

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
          final location = session.location;
          final where = location?.stationname?.isNotEmpty == true
              ? location!.stationname!
              : (location?.body ?? location?.starsystem ?? 'Unknown');
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              EdnaTheme.buildPanel(
                children: [
                  EdnaTheme.buildHeader('Commander', Icons.person),
                  LocationLamp(
                    label: session.commander?.name ?? 'CMDR UNKNOWN',
                    isOn: true,
                    icon: Icons.badge_outlined,
                    onText: '',
                    offText: '',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              EdnaTheme.buildPanel(
                children: [
                  EdnaTheme.buildHeader('Location', Icons.place),
                  LocationLamp(
                    label: where,
                    isOn: true,
                    icon: Icons.public,
                    onText: '',
                    offText: '',
                  ),
                  LocationLamp(
                    label: 'In station',
                    isOn: status.onFootInStation,
                    icon: Icons.apartment,
                  ),
                  LocationLamp(
                    label: 'On planet',
                    isOn: status.onFootOnPlanet,
                    icon: Icons.landscape,
                  ),
                  LocationLamp(
                    label: 'Outside',
                    isOn: status.onFootExterior,
                    icon: Icons.terrain,
                  ),
                  LocationLamp(
                    label: 'Hangar',
                    isOn: status.onFootInHangar,
                    icon: Icons.warehouse_outlined,
                  ),
                  LocationLamp(
                    label: 'Social space',
                    isOn: status.onFootSocialSpace,
                    icon: Icons.groups_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              EdnaTheme.buildPanel(
                children: [
                  EdnaTheme.buildHeader('Suit', Icons.checkroom),
                  LocationLamp(
                    label: 'Low health',
                    isOn: status.lowHealth,
                    alarm: true,
                    icon: Icons.favorite_border,
                    onText: 'WARNING',
                  ),
                  LocationLamp(
                    label: 'Low oxygen',
                    isOn: status.lowOxygen,
                    alarm: true,
                    icon: Icons.air,
                    onText: 'WARNING',
                  ),
                  LocationLamp(
                    label: 'Too cold',
                    isOn: status.cold,
                    alarm: true,
                    icon: Icons.ac_unit,
                    onText: 'WARNING',
                  ),
                  LocationLamp(
                    label: 'Too hot',
                    isOn: status.hot,
                    alarm: true,
                    icon: Icons.whatshot,
                    onText: 'WARNING',
                  ),
                  LocationLamp(
                    label: 'Breathable atmosphere',
                    isOn: status.breathableAtmosphere,
                    icon: Icons.eco_outlined,
                  ),
                  LocationLamp(
                    label: 'Aiming down sight',
                    isOn: status.aimDownSight,
                    icon: Icons.gps_fixed,
                  ),
                  LocationLamp(
                    label: 'Gliding',
                    isOn: status.glideMode,
                    icon: Icons.paragliding,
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
