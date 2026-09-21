import 'package:flutter/material.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';

/// Interactive Ship Controls View matching Elite Dangerous cockpit HUD.
class ShipControlsPage extends StatefulWidget {
  const ShipControlsPage({super.key});

  @override
  State<ShipControlsPage> createState() => _ShipControlsPageState();
}

class _ShipControlsPageState extends State<ShipControlsPage> {
  late final PlayerJournal _playerJournal;
  late final SessionStorage _sessionStorage;

  @override
  void initState() {
    super.initState();
    _playerJournal = PlayerJournal();
    _sessionStorage = SessionStorage();
    _playerJournal.addListener(_onStateChange);
    _sessionStorage.addListener(_onStateChange);
  }

  @override
  void dispose() {
    _playerJournal.removeListener(_onStateChange);
    _sessionStorage.removeListener(_onStateChange);
    super.dispose();
  }

  void _onStateChange() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sessionStorage.isLoading) {
      return Scaffold(
        backgroundColor: EdnaTheme.bgBlack,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: const [
              EliteSpinner(size: 80),
              SizedBox(height: 24),
              Text(
                'INITIALIZING SHIP SYSTEMS...',
                style: TextStyle(
                  color: EdnaTheme.orange,
                  letterSpacing: 2.0,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final status = _playerJournal.status;
    final isGameRunning = _sessionStorage.isGameRunning && status.online;

    final hudMode = status.hudMode;
    final isCombatMode = hudMode == HudMode.combat;

    return Scaffold(
      backgroundColor: EdnaTheme.bgBlack,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status Header / System Offline Banner
            _buildSystemStatusBanner(isGameRunning, status),
            const SizedBox(height: 16),

            // Mode Banner (Combat Mode vs Analysis Mode)
            _buildHudModeBanner(isGameRunning, status),
            const SizedBox(height: 16),

            // Grid of Controls
            _buildFlightControlsPanel(isGameRunning, status),
            _buildDefensiveTacticalPanel(isGameRunning, status),
            _buildFsdPanel(isGameRunning, status),
          ],
        ),
      ),
    );
  }

  Widget _buildSystemStatusBanner(bool isGameRunning, Status status) {
    final bannerColor = isGameRunning ? EdnaTheme.orange : Colors.redAccent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: bannerColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: bannerColor.withOpacity(0.5), width: 1.5),
      ),
      child: Row(
        children: [
          Icon(
            isGameRunning ? Icons.sensors : Icons.power_settings_new,
            color: bannerColor,
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isGameRunning ? 'SHIP SYSTEMS ONLINE' : 'SHIP SYSTEMS OFFLINE',
                  style: TextStyle(
                    color: bannerColor,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                    fontSize: 14,
                  ),
                ),
                Text(
                  isGameRunning
                      ? 'Live journal stream active. Controls connected.'
                      : 'No active game session (Game shut down or offline). Controls disabled.',
                  style: TextStyle(
                    color: EdnaTheme.textMediumEmphasis,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHudModeBanner(bool isGameRunning, Status status) {
    final isAnalysis = isGameRunning && status.hudInAnalysisMode;
    final modeColor = !isGameRunning
        ? EdnaTheme.textDisabled
        : (isAnalysis ? Colors.cyanAccent : EdnaTheme.orange);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      decoration: BoxDecoration(
        color: modeColor.withOpacity(0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: modeColor, width: 2.0),
        boxShadow: [
          BoxShadow(
            color: modeColor.withOpacity(0.2),
            blurRadius: 8,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(
                isAnalysis ? Icons.radar : Icons.radar_sharp,
                color: modeColor,
                size: 28,
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'HUD COCKPIT MODE',
                    style: TextStyle(
                      color: modeColor.withOpacity(0.7),
                      fontSize: 10,
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    !isGameRunning
                        ? 'OFFLINE'
                        : (isAnalysis ? 'ANALYSIS MODE' : 'COMBAT MODE'),
                    style: TextStyle(
                      color: modeColor,
                      fontSize: 18,
                      letterSpacing: 2.0,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: modeColor.withOpacity(0.2),
              borderRadius: BorderRadius.circular(2),
              border: Border.all(color: modeColor.withOpacity(0.6)),
            ),
            child: Text(
              !isGameRunning
                  ? 'STANDBY'
                  : (isAnalysis ? 'EXPLORATION / DISCOVERY' : 'WEAPONS ACTIVE'),
              style: TextStyle(
                color: modeColor,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlightControlsPanel(bool isGameRunning, Status status) {
    return EdnaTheme.buildPanel(
      children: [
        EdnaTheme.buildHeader('Flight & Landing Systems', Icons.flight),
        Padding(
          padding: const EdgeInsets.all(12.0),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final crossAxisCount = constraints.maxWidth > 600 ? 4 : 2;
              return GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: crossAxisCount,
                childAspectRatio: 2.2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                children: [
                  _buildControlTile(
                    title: 'LANDING GEAR',
                    isActive: isGameRunning && status.landingGearDown,
                    activeColor: EdnaTheme.orange,
                    icon: Icons.flight_land,
                    isGameRunning: isGameRunning,
                  ),
                  _buildControlTile(
                    title: 'FLIGHT ASSIST',
                    isActive: isGameRunning && !status.flightAssistOff,
                    activeColor: Colors.lightGreenAccent,
                    icon: Icons.assistant_navigation,
                    offText: 'OFF',
                    onText: 'ON',
                    isGameRunning: isGameRunning,
                  ),
                  _buildControlTile(
                    title: 'CARGO SCOOP',
                    isActive: isGameRunning && status.cargoScoopDeployed,
                    activeColor: EdnaTheme.orange,
                    icon: Icons.inventory_2_outlined,
                    isGameRunning: isGameRunning,
                  ),
                  _buildControlTile(
                    title: 'HARDPOINTS',
                    isActive: isGameRunning && status.hardpointsDeployed,
                    activeColor: Colors.deepOrangeAccent,
                    icon: Icons.shield,
                    isGameRunning: isGameRunning,
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDefensiveTacticalPanel(bool isGameRunning, Status status) {
    return EdnaTheme.buildPanel(
      children: [
        EdnaTheme.buildHeader('Defensive & Tactical Systems', Icons.security),
        Padding(
          padding: const EdgeInsets.all(12.0),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final crossAxisCount = constraints.maxWidth > 600 ? 4 : 2;
              return GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: crossAxisCount,
                childAspectRatio: 2.2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                children: [
                  _buildControlTile(
                    title: 'SHIELDS',
                    isActive: isGameRunning && status.shieldsUp,
                    activeColor: Colors.cyanAccent,
                    icon: Icons.security,
                    onText: 'ONLINE',
                    offText: 'OFFLINE',
                    isGameRunning: isGameRunning,
                  ),
                  _buildControlTile(
                    title: 'SILENT RUNNING',
                    isActive: isGameRunning && status.silentRunning,
                    activeColor: Colors.purpleAccent,
                    icon: Icons.visibility_off,
                    isGameRunning: isGameRunning,
                  ),
                  _buildControlTile(
                    title: 'NIGHT VISION',
                    isActive: isGameRunning && status.nightVision,
                    activeColor: Colors.greenAccent,
                    icon: Icons.remove_red_eye,
                    isGameRunning: isGameRunning,
                  ),
                  _buildControlTile(
                    title: 'SHIP LIGHTS',
                    isActive: isGameRunning && status.lightsOn,
                    activeColor: Colors.amberAccent,
                    icon: Icons.lightbulb,
                    isGameRunning: isGameRunning,
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFsdPanel(bool isGameRunning, Status status) {
    return EdnaTheme.buildPanel(
      children: [
        EdnaTheme.buildHeader('Frameshift Drive (FSD) Status', Icons.speed),
        Padding(
          padding: const EdgeInsets.all(12.0),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final crossAxisCount = constraints.maxWidth > 600 ? 4 : 2;
              return GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: crossAxisCount,
                childAspectRatio: 2.2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                children: [
                  _buildControlTile(
                    title: 'SUPERCRUISE',
                    isActive: isGameRunning && status.supercruise,
                    activeColor: Colors.blueAccent,
                    icon: Icons.rocket_launch,
                    isGameRunning: isGameRunning,
                  ),
                  _buildControlTile(
                    title: 'FSD CHARGING',
                    isActive: isGameRunning && status.fsdCharging,
                    activeColor: Colors.amberAccent,
                    icon: Icons.bolt,
                    isGameRunning: isGameRunning,
                  ),
                  _buildControlTile(
                    title: 'FSD COOLDOWN',
                    isActive: isGameRunning && status.fsdCooldown,
                    activeColor: Colors.deepOrange,
                    icon: Icons.ac_unit,
                    isGameRunning: isGameRunning,
                  ),
                  _buildControlTile(
                    title: 'MASS LOCK',
                    isActive: isGameRunning && status.fsdMassLocked,
                    activeColor: Colors.redAccent,
                    icon: Icons.lock,
                    onText: 'LOCKED',
                    offText: 'CLEAR',
                    isGameRunning: isGameRunning,
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildControlTile({
    required String title,
    required bool isActive,
    required Color activeColor,
    required IconData icon,
    required bool isGameRunning,
    String onText = 'DEPLOYED',
    String offText = 'RETRACTED',
  }) {
    final effectiveColor = !isGameRunning
        ? EdnaTheme.textDisabled
        : (isActive ? activeColor : EdnaTheme.textMediumEmphasis);

    final tileBg = !isGameRunning
        ? Colors.black26
        : (isActive
            ? activeColor.withValues(alpha: 0.15)
            : EdnaTheme.panelBg);

    final borderColor = !isGameRunning
        ? EdnaTheme.panelBorder
        : (isActive ? activeColor.withOpacity(0.6) : EdnaTheme.panelBorder);

    return Container(
      decoration: BoxDecoration(
        color: tileBg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: borderColor, width: isActive && isGameRunning ? 1.5 : 1.0),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          Icon(
            icon,
            color: effectiveColor,
            size: 22,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: effectiveColor,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  !isGameRunning
                      ? 'OFFLINE'
                      : (isActive ? onText : offText),
                  style: TextStyle(
                    color: isActive && isGameRunning ? activeColor : EdnaTheme.textDisabled,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: isGameRunning && isActive,
            onChanged: isGameRunning ? (val) {} : null,
            activeColor: activeColor,
            activeTrackColor: activeColor.withOpacity(0.3),
            inactiveThumbColor: Colors.grey.shade600,
            inactiveTrackColor: Colors.black45,
          ),
        ],
      ),
    );
  }
}
