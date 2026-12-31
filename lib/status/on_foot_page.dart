import 'package:edna/commander/equipment_view.dart' show SuitsView;
import 'package:material_ui/material_ui.dart';
import 'package:edna/widgets/session_builder.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/location_lamp.dart';
import 'package:edna/status/telemetry_widgets.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/l10n/tr.dart';

/// The state of the commander while on foot: suit, surroundings and where
/// they are. Shown only while the player is on foot, see `PlayerLocation`.
class OnFootPage extends StatelessWidget {
  const OnFootPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final journal = PlayerJournal();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SessionBuilder(
        shows: (s) => [s.isLoading, s.commanderName, s.place, s.equipment],
        also: journal,
        builder: (final context, session) {
          if (session.isLoading) {
            return const EliteSpinner(size: 80);
          }
          final status = journal.lastKnownStatus;
          final place = session.place;
          final where =
              place?.station ?? place?.body ?? place?.system ?? tr('Unknown');
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // The ship is out of reach: its controls are switched off.
              Container(
                key: const ValueKey('on-foot-controls-notice'),
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: EdnaTheme.frame(color: EdnaTheme.textDisabled),
                ),
                child: Row(
                  children: [
                    Icon(Icons.block, color: EdnaTheme.textDisabled),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        tr(
                          'You are on foot: the ship controls are disabled until you are back in a ship.',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              EdnaTheme.buildPanel(
                children: [
                  EdnaTheme.buildHeader(tr('Commander'), Icons.person),
                  LocationLamp(
                    label: session.commanderName ?? tr('CMDR UNKNOWN'),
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
                  EdnaTheme.buildHeader(tr('Location'), Icons.place),
                  LocationLamp(
                    label: where,
                    isOn: true,
                    icon: Icons.public,
                    onText: '',
                    offText: '',
                  ),
                  LocationLamp(
                    label: tr('In station'),
                    isOn: status.onFootInStation,
                    icon: Icons.apartment,
                  ),
                  LocationLamp(
                    label: tr('On planet'),
                    isOn: status.onFootOnPlanet,
                    icon: Icons.landscape,
                  ),
                  LocationLamp(
                    label: tr('Outside'),
                    isOn: status.onFootExterior,
                    icon: Icons.terrain,
                  ),
                  LocationLamp(
                    label: tr('Hangar'),
                    isOn: status.onFootInHangar,
                    icon: Icons.warehouse_outlined,
                  ),
                  LocationLamp(
                    label: tr('Social space'),
                    isOn: status.onFootSocialSpace,
                    icon: Icons.groups_outlined,
                  ),
                ],
              ),
              if (status.latitude != null) ...[
                const SizedBox(height: 16),
                EdnaTheme.buildPanel(
                  children: [
                    EdnaTheme.buildHeader(tr('Position'), Icons.my_location),
                    ...positionRows(status),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              EdnaTheme.buildPanel(
                children: [
                  EdnaTheme.buildHeader(tr('Suit'), Icons.checkroom),
                  if (status.health != null)
                    TelemetryRow(
                      icon: Icons.favorite,
                      label: tr('Health'),
                      value: '${(status.health! * 100).round()} %',
                    ),
                  if (status.oxygen != null)
                    TelemetryRow(
                      icon: Icons.air,
                      label: tr('Oxygen'),
                      value: '${(status.oxygen! * 100).round()} %',
                    ),
                  if (status.temperature != null)
                    TelemetryRow(
                      icon: Icons.thermostat,
                      label: tr('Temperature'),
                      value: '${status.temperature!.toStringAsFixed(0)} K',
                    ),
                  if (status.selectedWeapon != null)
                    TelemetryRow(
                      icon: Icons.gps_fixed,
                      label: tr('Selected weapon'),
                      value: status.selectedWeapon!,
                    ),
                  LocationLamp(
                    label: tr('Low health'),
                    isOn: status.lowHealth,
                    alarm: true,
                    icon: Icons.favorite_border,
                    onText: tr('WARNING'),
                  ),
                  LocationLamp(
                    label: tr('Low oxygen'),
                    isOn: status.lowOxygen,
                    alarm: true,
                    icon: Icons.air,
                    onText: tr('WARNING'),
                  ),
                  LocationLamp(
                    label: tr('Too cold'),
                    isOn: status.cold,
                    alarm: true,
                    icon: Icons.ac_unit,
                    onText: tr('WARNING'),
                  ),
                  LocationLamp(
                    label: tr('Too hot'),
                    isOn: status.hot,
                    alarm: true,
                    icon: Icons.whatshot,
                    onText: tr('WARNING'),
                  ),
                  LocationLamp(
                    label: tr('Breathable atmosphere'),
                    isOn: status.breathableAtmosphere,
                    icon: Icons.eco_outlined,
                  ),
                  LocationLamp(
                    label: tr('Aiming down sight'),
                    isOn: status.aimDownSight,
                    icon: Icons.gps_fixed,
                  ),
                  LocationLamp(
                    label: tr('Gliding'),
                    isOn: status.glideMode,
                    icon: Icons.paragliding,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SuitsView(session.equipment),
            ],
          );
        },
      ),
    );
  }
}
