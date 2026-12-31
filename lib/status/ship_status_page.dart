import 'package:edna/widgets/session_builder.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart' show pageRequest;
import 'package:edna/ship/loadout_panel.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:material_ui/material_ui.dart';

class ShipStatusPage extends StatefulWidget {
  const ShipStatusPage({super.key});

  @override
  State<ShipStatusPage> createState() => _ShipStatusPageState();
}

class _ShipStatusPageState extends State<ShipStatusPage> {
  final _sessionStorage = SessionStorage();

  Widget _buildMaterialRow(String title, int count, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: EdnaTheme.orange.withValues(alpha: 0.1),
              border: EdnaTheme.frame(color: EdnaTheme.darkOrange),
            ),
            child: Icon(icon, color: EdnaTheme.orange, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(title.toUpperCase(), style: EdnaTheme.panelHeading),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black38,
              border: EdnaTheme.frame(),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                color: EdnaTheme.orange,
                fontSize: EdnaTheme.fontBody,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetryItem(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: EdnaTheme.darkOrange, size: 18),
          const SizedBox(width: 12),
          // The label is short and always the same, the value is as long as
          // the name of a star system: only the value gives way.
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: EdnaTheme.textMediumEmphasis,
              fontSize: EdnaTheme.fontSmall,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: EdnaTheme.orange,
                fontSize: EdnaTheme.fontBody,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(final BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('SHIP TELEMETRY & INVENTORY')),
        centerTitle: true,
      ),
      body: SessionBuilder(
        shows: (s) => [
          s.isLoading,
          s.materials,
          s.location,
          s.fsdJump,
          s.docked,
          s.ship,
          s.wing,
        ],
        builder: (final context, _) {
          if (_sessionStorage.isLoading) {
            return EliteSpinner(message: tr('READING THE JOURNAL...'));
          }

          final materials = _sessionStorage.materials;
          final location = _sessionStorage.location;
          final fsdJump = _sessionStorage.fsdJump;
          final docked = _sessionStorage.docked;

          final currentSystem =
              fsdJump?.starsystem ?? location?.starsystem ?? tr('UNKNOWN');
          final currentStation =
              docked?.localised('StationName') ??
              location?.localised('StationName') ??
              tr('IN SPACE');
          final isDocked = docked != null || (location?.docked ?? false);

          return ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              LoadoutPanel(_sessionStorage.ship),

              // Navigation Status HUD Panel
              EdnaTheme.buildPanel(
                children: [
                  EdnaTheme.buildHeader(
                    tr('Navigation & Location Status'),
                    Icons.navigation,
                  ),
                  _buildTelemetryItem(
                    tr('Star System'),
                    currentSystem,
                    Icons.public,
                  ),
                  EdnaTheme.rowGap,
                  _buildTelemetryItem(
                    tr('Docking Status'),
                    isDocked ? tr('DOCKED') : tr('UNDOCKED'),
                    isDocked ? Icons.anchor : Icons.flight_takeoff,
                  ),
                  EdnaTheme.rowGap,
                  _buildTelemetryItem(
                    tr('Station / Body'),
                    currentStation,
                    Icons.business,
                  ),
                  EdnaTheme.rowGap,
                  InkWell(
                    key: const ValueKey('status-wing'),
                    // The wing page exists while in a wing only.
                    onTap: _sessionStorage.wing == null
                        ? null
                        : () => pageRequest.value = 'wing',
                    child: _buildTelemetryItem(
                      tr('Wing'),
                      switch (_sessionStorage.wing) {
                        null => tr('NOT IN A WING'),
                        final w when !w.membersKnown && w.members.isEmpty => tr(
                          'IN A WING',
                        ),
                        final w => tr('{count} wing mates', {
                          'count': w.members.length,
                        }),
                      },
                      Icons.groups,
                    ),
                  ),
                ],
              ),

              // On-Foot & Cargo Materials Panel
              EdnaTheme.buildPanel(
                children: [
                  EdnaTheme.buildHeader(
                    tr('Ship & Backpack Inventory'),
                    Icons.inventory_2,
                  ),
                  if (materials == null)
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Text(
                        tr('NO BACKPACK OR MATERIAL DATA RECEIVED YET.'),
                        style: TextStyle(
                          color: EdnaTheme.textDisabled,
                          fontSize: EdnaTheme.fontSmall,
                        ),
                      ),
                    )
                  else ...[
                    _buildMaterialRow(
                      tr('Items & Assets'),
                      materials.items?.length ?? 0,
                      Icons.category,
                    ),
                    EdnaTheme.rowGap,
                    _buildMaterialRow(
                      tr('Engineering Components'),
                      materials.components?.length ?? 0,
                      Icons.build,
                    ),
                    EdnaTheme.rowGap,
                    _buildMaterialRow(
                      tr('Consumables & Cell Packs'),
                      materials.consumables?.length ?? 0,
                      Icons.battery_charging_full,
                    ),
                    EdnaTheme.rowGap,
                    _buildMaterialRow(
                      tr('Encoded Data Logs'),
                      materials.data?.length ?? 0,
                      Icons.memory,
                    ),
                  ],
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
