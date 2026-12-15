import 'package:material_ui/material_ui.dart';
import 'package:edna/input/action_emitter.dart' show ActionException;
import 'package:edna/input/edna_actions.dart' show EdnaActions;
import 'package:edna/input/game_action.dart' show GameAction;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/status/ship_control_availability.dart';
import 'package:edna/status/telemetry_widgets.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/widgets/hud_row.dart';
import 'package:edna/widgets/hud_toggle.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';

/// Interactive Ship Controls View matching Elite Dangerous cockpit HUD.
///
/// Toggles are only offered to instances in client mode, which send the key
/// presses to a server. Server instances read this screen: they show
/// the state of every system as a lamp, see [EdnaActions.canTriggerFromUserInterface].
class ShipControlsPage extends StatefulWidget {
  const ShipControlsPage({super.key});

  @override
  State<ShipControlsPage> createState() => _ShipControlsPageState();
}

class _ShipControlsPageState extends State<ShipControlsPage> {
  late final PlayerJournal _playerJournal;
  late final SessionStorage _sessionStorage;
  late final EdnaActions _actions;

  @override
  void initState() {
    super.initState();
    _playerJournal = PlayerJournal();
    _sessionStorage = SessionStorage();
    _actions = EdnaActions();
    _playerJournal.addListener(_onStateChange);
    _sessionStorage.addListener(_onStateChange);
    _actions.addListener(_onStateChange);
  }

  @override
  void dispose() {
    _playerJournal.removeListener(_onStateChange);
    _sessionStorage.removeListener(_onStateChange);
    _actions.removeListener(_onStateChange);
    super.dispose();
  }

  void _onStateChange() {
    if (mounted) {
      setState(() {});
    }
  }

  /// Triggers [action] and tells the user if that did not work: the key is not
  /// bound, this instance is not connected to its server, ... see [EdnaActions].
  Future<void> _trigger(final GameAction action) async {
    try {
      await _actions.trigger(action);
    } on ActionException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            duration: Duration(seconds: 4),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sessionStorage.isLoading) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const EliteSpinner(size: 80),
              const SizedBox(height: 24),
              Text(
                tr('READING THE JOURNAL...'),
                style: TextStyle(
                  color: EdnaTheme.orange,
                  letterSpacing: 1,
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
    // The status file is only readable where the game runs, so instances in
    // client mode judge the game session by the events of the server alone.
    final isGameRunning =
        _sessionStorage.isGameRunning &&
        (!_playerJournal.hasLocalStatus || status.online);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        // Remembered by the route: wherever the page is rebuilt from scratch,
        // it comes back where the player was.
        key: const PageStorageKey('ship-controls-scroll'),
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
            if (isGameRunning) _buildTelemetryPanel(status),
            _buildFlightControlsPanel(isGameRunning, status),
            _buildDefensiveTacticalPanel(isGameRunning, status),
            _buildFsdPanel(isGameRunning, status),
          ],
        ),
      ),
    );
  }

  Widget _buildSystemStatusBanner(bool isGameRunning, Status status) {
    final bannerColor = isGameRunning ? EdnaTheme.orange : EdnaTheme.danger;
    final String details;
    if (!isGameRunning) {
      details = tr(
        'No active game session (Game shut down or offline). Controls disabled.',
      );
    } else {
      final unavailable = _actions.unavailableReason;
      // Only clients send key presses, a server instance only shows the ship.
      if (unavailable != null) {
        details = tr('Controls unavailable: {reason}', {'reason': unavailable});
      } else if (!_actions.canTriggerFromUserInterface) {
        details = tr(
          'Live journal stream active. This instance shows the state '
          'of the ship, key presses are sent by its clients.',
        );
      } else {
        details = tr('Live journal stream active. Controls connected.');
      }
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: bannerColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: bannerColor.withValues(alpha: 0.5),
          width: 1.5,
        ),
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
                  isGameRunning
                      ? tr('SHIP SYSTEMS ONLINE')
                      : tr('SHIP SYSTEMS OFFLINE'),
                  style: TextStyle(
                    color: bannerColor,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                    fontSize: 14,
                  ),
                ),
                Text(
                  details,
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
        color: modeColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: modeColor, width: 2.0),
        boxShadow: [
          BoxShadow(
            color: modeColor.withValues(alpha: 0.2),
            blurRadius: 8,
            spreadRadius: 1,
          ),
        ],
      ),
      // A Wrap: on a phone the badge does not fit next to the mode.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 8,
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
                    tr('HUD COCKPIT MODE'),
                    style: TextStyle(
                      color: modeColor.withValues(alpha: 0.7),
                      fontSize: 10,
                      letterSpacing: 1,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    !isGameRunning
                        ? tr('OFFLINE')
                        : (isAnalysis
                              ? tr('ANALYSIS MODE')
                              : tr('COMBAT MODE')),
                    style: TextStyle(
                      color: modeColor,
                      fontSize: 18,
                      letterSpacing: 1,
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
              color: modeColor.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(2),
              border: Border.all(color: modeColor.withValues(alpha: 0.6)),
            ),
            child: Text(
              !isGameRunning
                  ? tr('STANDBY')
                  : (isAnalysis ? tr('ANALYSIS MODE') : tr('COMBAT MODE')),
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

  /// Power distribution, fuel, legal state and the like, as far as the game
  /// wrote them to its status file.
  Widget _buildTelemetryPanel(Status status) {
    final pips = status.pips;
    final legal = status.legalState;
    if (pips == null &&
        status.fuelMain == null &&
        legal == null &&
        status.balance == null &&
        status.destination?.name == null) {
      return const SizedBox.shrink();
    }
    return EdnaTheme.buildPanel(
      children: [
        EdnaTheme.buildHeader(tr('Telemetry'), Icons.monitor_heart),
        if (pips != null) PipsBar(pips),
        if (status.fireGroup != null)
          TelemetryRow(
            icon: Icons.local_fire_department,
            label: tr('Fire group'),
            value: String.fromCharCode(65 + status.fireGroup! % 26),
          ),
        FuelGauge(status, capacity: _sessionStorage.cmdr?.ship?.fuelCapacity),
        if (legal != null)
          LegalBadge(
            legal,
            raw: status.extra['LegalState'] is String
                ? status.extra['LegalState']! as String
                : null,
          ),
        if (status.balance != null)
          TelemetryRow(
            icon: Icons.account_balance_wallet,
            label: tr('Credits'),
            value: formatCredits(status.balance!),
          ),
        if (status.cargoTons != null)
          TelemetryRow(
            icon: Icons.inventory_2_outlined,
            label: tr('Cargo'),
            value: '${formatNumber(status.cargoTons!.round())} t',
          ),
        if (status.destination?.name != null) DestinationLine(status),
        ...positionRows(status),
      ],
    );
  }

  Widget _buildFlightControlsPanel(bool isGameRunning, Status status) {
    return EdnaTheme.buildPanel(
      children: [
        EdnaTheme.buildHeader(tr('Flight & Landing Systems'), Icons.flight),
        Padding(
          padding: const EdgeInsets.all(12.0),
          child: _tileGrid([
            _buildControlTile(
              title: tr('LANDING GEAR'),
              isActive: isGameRunning && status.landingGearDown,
              activeColor: EdnaTheme.orange,
              icon: Icons.flight_land,
              isGameRunning: isGameRunning,
              action: GameAction.landingGear,
            ),
            _buildControlTile(
              title: tr('FLIGHT ASSIST'),
              isActive: isGameRunning && !status.flightAssistOff,
              activeColor: Colors.lightGreenAccent,
              icon: Icons.assistant_navigation,
              offText: tr('OFF'),
              onText: tr('ON'),
              isGameRunning: isGameRunning,
              action: GameAction.flightAssist,
            ),
            _buildControlTile(
              title: tr('CARGO SCOOP'),
              isActive: isGameRunning && status.cargoScoopDeployed,
              activeColor: EdnaTheme.orange,
              icon: Icons.inventory_2_outlined,
              isGameRunning: isGameRunning,
              action: GameAction.cargoScoop,
            ),
            _buildControlTile(
              title: tr('HARDPOINTS'),
              isActive: isGameRunning && status.hardpointsDeployed,
              activeColor: Colors.deepOrangeAccent,
              icon: Icons.shield,
              isGameRunning: isGameRunning,
              action: GameAction.hardpoints,
            ),
          ]),
        ),
      ],
    );
  }

  Widget _buildDefensiveTacticalPanel(bool isGameRunning, Status status) {
    return EdnaTheme.buildPanel(
      children: [
        EdnaTheme.buildHeader(
          tr('Defensive & Tactical Systems'),
          Icons.security,
        ),
        Padding(
          padding: const EdgeInsets.all(12.0),
          child: _tileGrid([
            _buildControlTile(
              title: tr('SHIELDS'),
              isActive: isGameRunning && status.shieldsUp,
              activeColor: Colors.cyanAccent,
              icon: Icons.security,
              onText: tr('ONLINE'),
              offText: tr('OFFLINE'),
              isGameRunning: isGameRunning,
            ),
            _buildControlTile(
              title: tr('SILENT RUNNING'),
              isActive: isGameRunning && status.silentRunning,
              activeColor: Colors.purpleAccent,
              icon: Icons.visibility_off,
              isGameRunning: isGameRunning,
            ),
            _buildControlTile(
              title: tr('NIGHT VISION'),
              isActive: isGameRunning && status.nightVision,
              activeColor: EdnaTheme.ok,
              icon: Icons.remove_red_eye,
              isGameRunning: isGameRunning,
              action: GameAction.nightVision,
            ),
            _buildControlTile(
              title: tr('SHIP LIGHTS'),
              isActive: isGameRunning && status.lightsOn,
              activeColor: Colors.amberAccent,
              icon: Icons.lightbulb,
              isGameRunning: isGameRunning,
              action: GameAction.shipLights,
            ),
          ]),
        ),
      ],
    );
  }

  Widget _buildFsdPanel(bool isGameRunning, Status status) {
    return EdnaTheme.buildPanel(
      children: [
        EdnaTheme.buildHeader(tr('Frameshift Drive (FSD) Status'), Icons.speed),
        Padding(
          padding: const EdgeInsets.all(12.0),
          child: _tileGrid([
            _buildControlTile(
              title: tr('SUPERCRUISE'),
              isActive: isGameRunning && status.supercruise,
              activeColor: Colors.blueAccent,
              icon: Icons.rocket_launch,
              isGameRunning: isGameRunning,
              action: GameAction.supercruise,
            ),
            _buildControlTile(
              title: tr('FSD CHARGING'),
              isActive: isGameRunning && status.fsdCharging,
              activeColor: Colors.amberAccent,
              icon: Icons.bolt,
              isGameRunning: isGameRunning,
            ),
            _buildControlTile(
              title: tr('FSD COOLDOWN'),
              isActive: isGameRunning && status.fsdCooldown,
              activeColor: EdnaTheme.orange,
              icon: Icons.ac_unit,
              isGameRunning: isGameRunning,
            ),
            _buildControlTile(
              title: tr('MASS LOCK'),
              isActive: isGameRunning && status.fsdMassLocked,
              activeColor: EdnaTheme.danger,
              icon: Icons.lock,
              onText: tr('LOCKED'),
              offText: tr('CLEAR'),
              isGameRunning: isGameRunning,
            ),
          ]),
        ),
      ],
    );
  }

  /// Spacing and size of the control tiles: a tile needs [_minTileWidth] to
  /// show the name of a system next to its control.
  static const double _tileSpacing = 10;
  static const double _minTileWidth = 200;
  static const double _tileHeight = 64;

  /// Lays out control tiles in as many columns as fit into the available
  /// width, but never in columns narrower than [_minTileWidth].
  Widget _tileGrid(final List<Widget> tiles) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            ((constraints.maxWidth + _tileSpacing) /
                    (_minTileWidth + _tileSpacing))
                .floor()
                .clamp(1, 4);
        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: columns,
          crossAxisSpacing: _tileSpacing,
          mainAxisSpacing: _tileSpacing,
          mainAxisExtent: _tileHeight,
          children: tiles,
        );
      },
    );
  }

  /// One system of the ship: its state and, if [action] is given and this
  /// instance sends key presses, a control to toggle it, see [EdnaActions].
  ///
  /// Instances which do not send key presses - servers and dummies - show a lamp
  /// for every system instead, whatever [action] is.
  Widget _buildControlTile({
    required String title,
    required bool isActive,
    required Color activeColor,
    required IconData icon,
    required bool isGameRunning,
    GameAction? action,
    String? onText,
    String? offText,
  }) {
    final state = isActive
        ? onText ?? tr('DEPLOYED')
        : offText ?? tr('RETRACTED');
    final blocked = action == null
        ? null
        : shipControlBlockedReason(action, _playerJournal.status);
    final canTrigger =
        action != null &&
        isGameRunning &&
        blocked == null &&
        _actions.canTriggerFromUserInterface &&
        _actions.isActionAvailable(action);
    final effectiveColor = !isGameRunning
        ? EdnaTheme.textDisabled
        : (isActive ? activeColor : EdnaTheme.textMediumEmphasis);

    final tileBg = !isGameRunning
        ? Colors.black26
        : (isActive ? activeColor.withValues(alpha: 0.15) : EdnaTheme.panelBg);

    final borderColor = !isGameRunning
        ? EdnaTheme.panelBorder
        : (isActive
              ? activeColor.withValues(alpha: 0.6)
              : EdnaTheme.panelBorder);

    // One node for screen readers: the name and state with the switch.
    return MergeSemantics(
      child: Container(
        key: ValueKey('control-$title'),
        decoration: BoxDecoration(
          color: tileBg,
          border: Border.all(
            color: borderColor,
            width: isActive && isGameRunning ? 1.5 : 1.0,
          ),
        ),
        // As in the game, selecting the row flips the toggle on it.
        child: HudRow(
          onTap: canTrigger && !_actions.isBusy(action)
              ? () => _trigger(action)
              : null,
          child: Builder(
            builder: (context) {
              final lit = HudRow.isLit(context);
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(
                      icon,
                      color: lit ? HudRow.onLit : effectiveColor,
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
                              color: lit ? HudRow.onLit : effectiveColor,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            !isGameRunning ? tr('OFFLINE') : state,
                            style: TextStyle(
                              color: lit
                                  ? HudRow.onLit
                                  : isActive && isGameRunning
                                  ? activeColor
                                  : EdnaTheme.textDisabled,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (action == null || !_actions.canTriggerFromUserInterface)
                      // A system whose state E.D.N.A. can show but not change here.
                      _buildStateIndicator(effectiveColor)
                    else if (_actions.isBusy(action))
                      // Sent to the server, which has not reported the change yet: no
                      // second press until it did, see `EdnaActions.trigger`.
                      SizedBox(
                        width: 60,
                        height: 32,
                        child: Center(
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: activeColor,
                            ),
                          ),
                        ),
                      )
                    else
                      Tooltip(
                        message: blocked == null
                            ? _triggerDescription(action)
                            : tr('{action}: {reason}', {
                                'action': action.label,
                                'reason': blocked,
                              }),
                        child: HudToggle(
                          value: isGameRunning && isActive,
                          onChanged: canTrigger
                              ? (_) => _trigger(action)
                              : null,
                          color: activeColor,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// A lamp showing the state of a system which cannot be toggled from here.
  Widget _buildStateIndicator(final Color color) {
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 6),
        ],
      ),
    );
  }

  /// What tapping the control of [action] does, including the key which gets
  /// pressed - which only instances that read the key bindings of the player
  /// know.
  String _triggerDescription(final GameAction action) {
    final binding = _actions.bindingOf(action);
    if (binding != null) {
      return tr('Triggers {action} in Elite Dangerous, bound to {key}.', {
        'action': action.label,
        'key': _keyLabel(binding.key),
      });
    }
    return _actions.unavailableReason ??
        tr('Triggers {action} in Elite Dangerous.', {'action': action.label});
  }

  /// Turns a key name of a key bindings file into something readable:
  /// `Key_LeftBracket` becomes `Left Bracket`.
  static String _keyLabel(final String key) {
    final name = key.startsWith('Key_') ? key.substring('Key_'.length) : key;
    final words = name.split(RegExp('(?<=[a-z0-9])(?=[A-Z])|_'));
    return words
        .map(
          (word) => word.isEmpty
              ? word
              : word[0].toUpperCase() + word.substring(1).toLowerCase(),
        )
        .join(' ');
  }
}
