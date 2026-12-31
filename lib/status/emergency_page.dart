import 'package:edna/widgets/session_builder.dart';
import 'package:edna/theme/hud_shapes.dart';
import 'package:edna/emergency/emergency_logo.dart';
import 'package:edna/emergency/emergency_services.dart';
import 'package:edna/emergency/open_link.dart';
import 'package:edna/l10n/dates.dart' show formatDateTime;
import 'package:edna/l10n/tr.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/ship/ship_fuel.dart';
import 'package:edna/ship/ship_hull.dart' show hullEstimateHint;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

/// What the ship tells of the trouble the commander is in: which of the
/// [emergencyServices] to call first.
final class EmergencyVitals {
  const EmergencyVitals({
    this.fuel,
    this.fuelCapacity,
    this.lowFuel = false,
    this.hull,
    this.hullEstimated = false,
    this.outdated = false,
    this.asOf,
  });

  /// From the last known [status], the [hull] health of the ship (0 to 1) and
  /// the tons its main tank holds. [outdated] while the game does not run.
  factory EmergencyVitals.of(
    final Status? status, {
    final double? hull,
    final bool hullEstimated = false,
    final double? fuelCapacity,
    final bool outdated = false,
    final DateTime? asOf,
  }) => EmergencyVitals(
    fuel: status?.fuelMain,
    fuelCapacity: fuelCapacity,
    lowFuel: status?.lowFuel ?? false,
    hull: hull,
    hullEstimated: hullEstimated,
    outdated: outdated,
    asOf: asOf,
  );

  /// Tons in the main tank.
  final double? fuel;
  final double? fuelCapacity;

  /// The game's own warning of low fuel.
  final bool lowFuel;

  /// Health of the hull, 0 to 1.
  final double? hull;
  final bool hullEstimated;

  /// Whether this is only what was known last, until [asOf]: the game does
  /// not run, or no commander is in it yet.
  final bool outdated;
  final DateTime? asOf;

  String get _hullPercent =>
      '${hullEstimated ? '≈ ' : ''}${(hull! * 100).round()}';

  double? get fuelShare => fuelTankShare(fuel, fuelCapacity);

  // E.D.N.A.'s own suggestions, not rules of the game or of the groups: see
  // [suggestionRule].
  bool get needsFuel => needsRefuelling(lowFuel: lowFuel, tankShare: fuelShare);
  bool get needsRepairs => hull != null && hull! < 0.5;

  /// When E.D.N.A. suggests calling [id]: its own rule of thumb, shown with
  /// the suggestion so the commander can judge for themselves.
  static String suggestionRule(final EmergencyServiceId id) => switch (id) {
    EmergencyServiceId.fuelRats => tr(
      'E.D.N.A. suggests this below 25 % fuel or when the game warns of low '
      'fuel. Only you can judge whether you need help.',
    ),
    EmergencyServiceId.hullSeals => tr(
      'E.D.N.A. suggests this below 50 % hull. Only you can judge whether you '
      'need help.',
    ),
  };

  /// Why to call [id] now; `null` if nothing says so.
  String? reasonFor(final EmergencyServiceId id) => switch (id) {
    EmergencyServiceId.fuelRats when needsFuel =>
      fuelCapacity != null && fuel != null
          ? tr('Fuel low: {fuel} t of {capacity} t', {
              'fuel': fuel!.toStringAsFixed(1),
              'capacity': fuelCapacity!.toStringAsFixed(0),
            })
          : tr('Fuel low'),
    EmergencyServiceId.hullSeals when needsRepairs => tr('Hull at {hull} %', {
      'hull': _hullPercent,
    }),
    _ => null,
  };
}

/// Help in distress: the Fuel Rats and the Hull Seals, with what the
/// ship tells of the trouble the commander is in, and what to tell them.
class EmergencyPage extends StatelessWidget {
  const EmergencyPage({super.key, this.logoFor = emergencyLogo});

  /// The logo of a group, see [EmergencyView.logoFor].
  final ImageProvider? Function(EmergencyService service) logoFor;

  @override
  Widget build(final BuildContext context) {
    final journal = PlayerJournal();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SessionBuilder(
        shows: (s) => [
          s.cmdr,
          s.commander,
          s.ship,
          s.fsdJump,
          s.location,
          s.isGameRunning,
          s.asOf,
        ],
        also: journal,
        builder: (final context, session) {
          final cmdr = session.cmdr;
          return EmergencyView(
            vitals: EmergencyVitals.of(
              journal.lastKnownStatus,
              hull: session.ship?.hullHealth,
              hullEstimated: session.ship?.hullHealthEstimated == true,
              fuelCapacity: cmdr?.ship?.fuelCapacity,
              outdated: !session.isGameRunning || session.asOf != null,
              asOf: session.asOf,
            ),
            commander: session.commander?.name ?? cmdr?.name,
            system: session.fsdJump?.starsystem ?? session.location?.starsystem,
            gameMode: cmdr?.gameMode,
            group: cmdr?.group,
            logoFor: logoFor,
          );
        },
      ),
    );
  }
}

class EmergencyView extends StatelessWidget {
  const EmergencyView({
    super.key,
    this.vitals = const EmergencyVitals(),
    this.commander,
    this.system,
    this.gameMode,
    this.group,
    this.services,
    this.logoFor = emergencyLogo,
    this.onOpen = openLink,
  });

  final EmergencyVitals vitals;
  final String? commander;
  final String? system;

  /// `Open`, `Solo` or `Group`, as the journal says.
  final String? gameMode;
  final String? group;

  /// The groups to show; [emergencyServices] if `null`.
  final List<EmergencyService>? services;

  /// The logo of a group; `null` draws its badge.
  final ImageProvider? Function(EmergencyService service) logoFor;

  /// Opens a link; returns whether it did.
  final Future<bool> Function(Uri url) onOpen;

  /// The mode the commander plays in, in words; `null` if unknown.
  String? get _mode => switch (gameMode) {
    'Open' => tr('Open play'),
    'Solo' => tr('Solo'),
    'Group' =>
      group == null || group!.isEmpty
          ? tr('Private group')
          : tr('Private group {group}', {'group': group}),
    _ => null,
  };

  @override
  Widget build(final BuildContext context) {
    final list = services ?? emergencyServices;
    return LayoutBuilder(
      builder: (final context, constraints) {
        final width = constraints.maxWidth - 24;
        final columns = width >= 720 ? 2 : 1;
        return ListView(
          key: const PageStorageKey('emergency'),
          padding: const EdgeInsets.all(12),
          children: [
            _hero(context),
            const SizedBox(height: 12),
            _oxygenWarning(context),
            const SizedBox(height: 12),
            _situation(context),
            const SizedBox(height: 12),
            for (var i = 0; i < list.length; i += columns)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: columns == 1
                    ? _card(list[i], stretch: false)
                    : IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var j = i; j < i + columns; j++) ...[
                              if (j > i) const SizedBox(width: 12),
                              Expanded(
                                child: j < list.length
                                    ? _card(list[j], stretch: true)
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ],
                        ),
                      ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
              child: Text(
                tr(
                  'These groups are run by players, independent of E.D.N.A. '
                  'and of Frontier. Their logos are shown from their own '
                  'websites.',
                ),
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: EdnaTheme.textDisabled),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _card(final EmergencyService s, {required final bool stretch}) =>
      _ServiceCard(
        key: ValueKey('emergency-${s.id.name}'),
        service: s,
        logo: logoFor(s),
        reason: vitals.reasonFor(s.id),
        stretch: stretch,
        onOpen: onOpen,
      );

  Widget _hero(final BuildContext context) {
    final danger = EdnaTheme.danger;
    final text = Theme.of(context).textTheme;
    return Container(
      key: const ValueKey('emergency-hero'),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            danger.withValues(alpha: 0.28),
            danger.withValues(alpha: 0.06),
            Colors.transparent,
          ],
          stops: const [0, 0.55, 1],
        ),
        border: Border(
          left: EdnaTheme.frameSide(color: danger, width: EdnaTheme.stripe),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: danger.withValues(alpha: 0.15),
              border: EdnaTheme.frame(
                color: danger,
                width: EdnaTheme.strongLine,
              ),
              boxShadow: [
                BoxShadow(
                  color: danger.withValues(alpha: 0.5),
                  blurRadius: 18,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Icon(Icons.sos, color: danger, size: 30),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Emergency').toUpperCase(),
                  style: text.headlineSmall?.copyWith(
                    color: danger,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                    shadows: [
                      Shadow(
                        color: danger.withValues(alpha: 0.6),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(
                    'Stranded, falling apart or under attack? Volunteer '
                    'commanders come to your aid, free of charge.',
                  ),
                  style: text.bodyMedium?.copyWith(
                    color: EdnaTheme.textMediumEmphasis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _oxygenWarning(final BuildContext context) {
    final danger = EdnaTheme.danger;
    return Container(
      key: const ValueKey('emergency-oxygen'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: danger.withValues(alpha: 0.08),
        border: EdnaTheme.frame(color: danger),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.timer_outlined, color: danger),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${tr('Oxygen timer counting down?')} ',
                    style: TextStyle(
                      color: danger,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  TextSpan(
                    text: tr(
                      'Quit to the main menu right away, then call for '
                      'help. Your ship waits while you are logged out; log '
                      'back in only when your rescuers tell you to.',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// What to tell the rescuers, and what the ship says.
  Widget _situation(final BuildContext context) {
    final text = Theme.of(context).textTheme;
    final mode = _mode;
    final details = [
      if (commander != null) (tr('Commander'), 'CMDR $commander'),
      if (system != null) (tr('System'), system!),
      // A journal to read is only written on a PC.
      if (commander != null) (tr('Platform'), 'PC'),
      if (mode != null) (tr('Mode'), mode),
    ];
    final chips = [
      _vital(
        key: 'fuel',
        icon: Icons.local_gas_station,
        label: switch ((vitals.fuel, vitals.fuelCapacity)) {
          (null, _) => tr('Fuel unknown'),
          (final fuel?, null) => tr('Fuel {fuel} t', {
            'fuel': fuel.toStringAsFixed(1),
          }),
          (final fuel?, final capacity?) =>
            tr('Fuel {fuel} t of {capacity} t', {
              'fuel': fuel.toStringAsFixed(1),
              'capacity': capacity.toStringAsFixed(0),
            }),
        },
        value: vitals.fuelShare,
        bad: vitals.needsFuel,
        known: vitals.fuel != null,
      ),
      Tooltip(
        message: vitals.hullEstimated ? hullEstimateHint : '',
        child: _vital(
          key: 'hull',
          icon: Icons.health_and_safety_outlined,
          label: vitals.hull == null
              ? tr('Hull unknown')
              : tr('Hull {hull} %', {'hull': vitals._hullPercent}),
          value: vitals.hull?.clamp(0, 1).toDouble(),
          bad: vitals.needsRepairs,
          known: vitals.hull != null,
        ),
      ),
    ];
    final copy = details.map((d) => d.$2).join(' · ');
    return Material(
      key: const ValueKey('emergency-situation'),
      color: EdnaTheme.panelBg,
      shape: HudBorder(side: EdnaTheme.frameSide()),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr('What your rescuers need to know'),
                    style: TextStyle(
                      color: EdnaTheme.orange,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (details.isNotEmpty)
                  Builder(
                    builder: (final context) => IconButton(
                      key: const ValueKey('emergency-copy'),
                      tooltip: tr('Copy'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.copy, size: 18),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: copy));
                        if (!context.mounted) return;
                        ScaffoldMessenger.maybeOf(context)
                          ?..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(
                                tr('Copied: {text}', {'text': copy}),
                              ),
                            ),
                          );
                      },
                    ),
                  ),
              ],
            ),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 24,
                runSpacing: 8,
                children: [
                  for (final (label, value) in details)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label.toUpperCase(),
                          style: text.labelSmall?.copyWith(
                            color: EdnaTheme.label,
                            letterSpacing: 1.2,
                          ),
                        ),
                        SelectableText(
                          value,
                          style: text.titleSmall?.copyWith(
                            color: EdnaTheme.textHighEmphasis,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Wrap(spacing: 8, runSpacing: 8, children: chips),
            ),
            if (vitals.outdated) ...[
              const SizedBox(height: 8),
              Text(
                [
                  tr(
                    'Elite Dangerous is not running or has no commander in '
                    'it yet: fuel and hull are the last known values and may '
                    'be off.',
                  ),
                  if (vitals.asOf case final at?)
                    tr('As of {time}', {'time': formatDateTime(at)}),
                ].join(' '),
                key: const ValueKey('emergency-outdated'),
                style: text.bodySmall?.copyWith(color: EdnaTheme.warn),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _vital({
    required final String key,
    required final IconData icon,
    required final String label,
    required final bool bad,
    required final bool known,
    final double? value,
  }) {
    final color = bad
        ? EdnaTheme.danger
        : known
        ? EdnaTheme.ok
        : EdnaTheme.textMediumEmphasis;
    return Container(
      key: ValueKey('emergency-vital-$key'),
      width: 200,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: EdnaTheme.frame(color: color),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: color, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          if (value != null) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: value,
              minHeight: 4,
              color: color,
              backgroundColor: EdnaTheme.panelBorder.withValues(alpha: 0.3),
            ),
          ],
        ],
      ),
    );
  }
}

/// One group: its logo, what it does, when to call it and the way to.
class _ServiceCard extends StatefulWidget {
  const _ServiceCard({
    super.key,
    required this.service,
    required this.logo,
    required this.reason,
    required this.stretch,
    required this.onOpen,
  });

  final EmergencyService service;
  final ImageProvider? logo;

  /// Why to call them now, see [EmergencyVitals.reasonFor].
  final String? reason;

  /// Whether the card fills the height of its row.
  final bool stretch;
  final Future<bool> Function(Uri url) onOpen;

  @override
  State<_ServiceCard> createState() => _ServiceCardState();
}

class _ServiceCardState extends State<_ServiceCard> {
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(
    (_, _) => _set(loaded: true),
    onError: (_, _) => _set(loaded: false),
  );

  /// Whether the logo came: `null` while loading (or without a logo).
  bool? _loaded;

  void _set({required final bool loaded}) {
    if (mounted && _loaded != loaded) setState(() => _loaded = loaded);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(final _ServiceCard old) {
    super.didUpdateWidget(old);
    if (old.logo != widget.logo) _resolve();
  }

  void _resolve() {
    final logo = widget.logo;
    final stream = logo?.resolve(createLocalImageConfiguration(context));
    if (stream?.key == _stream?.key && stream != null) return;
    _stream?.removeListener(_listener);
    // Reset first: a logo already decoded is reported at once, while the
    // listener is added.
    _loaded = null;
    _stream = stream?..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  Future<void> _open(final Uri url) async {
    final opened = await widget.onOpen(url);
    if (opened || !mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(tr('Could not open {url}', {'url': url.toString()})),
          action: SnackBarAction(
            label: tr('Copy'),
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: url.toString())),
          ),
        ),
      );
  }

  @override
  Widget build(final BuildContext context) {
    final s = widget.service;
    final accent = s.accent;
    final reason = widget.reason;
    final text = Theme.of(context).textTheme;
    final urgent = reason != null;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: EdnaTheme.panelBg,
        border: EdnaTheme.frame(
          color: urgent ? accent : null,
          width: urgent ? EdnaTheme.strongLine : EdnaTheme.line,
        ),
        boxShadow: [
          if (urgent)
            BoxShadow(
              color: accent.withValues(alpha: 0.35),
              blurRadius: 20,
              spreadRadius: 1,
            ),
        ],
      ),
      child: ClipRect(
        child: Stack(
          children: [
            // The glow of the group's colour behind its logo.
            Positioned(
              top: -90,
              left: -60,
              width: 300,
              height: 260,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [
                      accent.withValues(alpha: 0.22),
                      accent.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 3,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [accent, accent.withValues(alpha: 0.1)],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      _logo(),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.name.toUpperCase(),
                              style: text.titleLarge?.copyWith(
                                color: EdnaTheme.textHighEmphasis,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              s.tagline,
                              style: TextStyle(
                                color: accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            _status(),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (reason != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      key: ValueKey('emergency-reason-${s.id.name}'),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.18),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.priority_high, size: 16, color: accent),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('Suggestion · {reason}', {
                                    'reason': reason,
                                  }),
                                  style: TextStyle(
                                    color: accent,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  EmergencyVitals.suggestionRule(s.id),
                                  style: text.bodySmall?.copyWith(
                                    color: EdnaTheme.textMediumEmphasis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  EdnaHeading(tr('Call them when'), level: HeadingLevel.sub),
                  const SizedBox(height: 6),
                  for (final line in s.callWhen)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 6, right: 10),
                            child: Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          Expanded(child: Text(line)),
                        ],
                      ),
                    ),
                  if (widget.stretch) const Spacer() else const SizedBox(),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: ValueKey('emergency-request-${s.id.name}'),
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        textStyle: text.labelLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1,
                        ),
                        shape: const HudBorder(),
                      ),
                      onPressed: () => _open(s.request),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: Text(s.requestLabel.toUpperCase()),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Center(
                    child: TextButton(
                      key: ValueKey('emergency-website-${s.id.name}'),
                      style: TextButton.styleFrom(
                        foregroundColor: EdnaTheme.textMediumEmphasis,
                      ),
                      onPressed: () => _open(s.website),
                      child: Text(s.website.host),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Whether the logo could be had: neither kept nor from the website means
  /// the website does not answer.
  Widget _status() {
    final (icon, label, color) = switch (_loaded) {
      false => (
        Icons.cloud_off,
        tr('Website not reachable right now'),
        EdnaTheme.warn,
      ),
      true || null => (
        Icons.volunteer_activism_outlined,
        tr('Volunteers · free of charge'),
        EdnaTheme.textMediumEmphasis,
      ),
    };
    return Row(
      key: ValueKey('emergency-status-${widget.service.id.name}'),
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: TextStyle(color: color, fontSize: EdnaTheme.fontSmall),
          ),
        ),
      ],
    );
  }

  Widget _logo() {
    final s = widget.service;
    final logo = widget.logo;
    const size = 88.0;
    final badge = Container(
      key: ValueKey('emergency-badge-${s.id.name}'),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            s.accent.withValues(alpha: 0.35),
            s.accent.withValues(alpha: 0.08),
          ],
        ),
        border: EdnaTheme.frame(color: s.accent, width: EdnaTheme.strongLine),
      ),
      child: Icon(s.icon, color: s.accent, size: 40),
    );
    if (logo == null || _loaded != true) return badge;
    return SizedBox(
      key: ValueKey('emergency-logo-${s.id.name}'),
      width: size,
      height: size,
      child: Image(
        image: logo,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => badge,
      ),
    );
  }
}
