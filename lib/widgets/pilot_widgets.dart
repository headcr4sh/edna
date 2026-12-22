import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:edna/chat/commander_info.dart' show CommanderDirectory;
import 'package:edna/commander/ranks.dart' show RankKind;
import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/inara_avatar.dart';
import 'package:material_ui/material_ui.dart';

// What the page of the player's own commander and those of others share.

/// The picture and the name of the commander with the [links] below it, and
/// to the right - below, on narrow screens - the [facts].
class PilotHeader extends StatelessWidget {
  const PilotHeader({
    super.key,
    required this.name,
    this.directory,
    this.facts = const [],
    this.links = const [],
  });

  /// `null` if it is not known yet.
  final String? name;

  /// Where the profile picture is looked up; `null` shows none.
  final CommanderDirectory? directory;

  /// What is told besides.
  final List<PilotFact> facts;

  /// Where else to read about them.
  final List<PilotLink> links;

  /// The width of the picture of the commander.
  static const double _pictureSize = 60;

  /// From this width on everything is in one row.
  static const double _wideFrom = 560;

  @override
  Widget build(final BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: EdnaTheme.panelBg,
        border: EdnaTheme.frame(color: EdnaTheme.orange),
        boxShadow: [
          BoxShadow(
            color: EdnaTheme.orange.withValues(alpha: 0.2),
            blurRadius: 10,
            spreadRadius: 1,
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (final context, final constraints) {
          final wide = constraints.maxWidth >= _wideFrom;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _picture(),
                  const SizedBox(width: 16),
                  Expanded(child: _nameText()),
                  if (wide && facts.isNotEmpty) ...[
                    const SizedBox(width: 16),
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 32,
                        runSpacing: 12,
                        children: facts,
                      ),
                    ),
                  ],
                ],
              ),
              if (!wide && facts.isNotEmpty) ...[
                const SizedBox(height: 16),
                Wrap(spacing: 32, runSpacing: 12, children: facts),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _picture() {
    final icon = Icon(Icons.person, color: EdnaTheme.orange, size: 36);
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: EdnaTheme.frame(
          color: EdnaTheme.orange,
          width: EdnaTheme.strongLine,
        ),
        color: Colors.black,
      ),
      child: SizedBox.square(
        dimension: _pictureSize,
        child: switch ((name, directory)) {
          (final name?, final directory?) => InaraAvatar(
            key: const ValueKey('cmdr-avatar'),
            name: name,
            directory: directory,
            size: _pictureSize,
            borderRadius: BorderRadius.circular(_pictureSize / 2),
            fallback: icon,
          ),
          _ => icon,
        },
      ),
    );
  }

  Widget _nameText() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(tr('COMMANDER'), style: EdnaTheme.subHeading),
      const SizedBox(height: 4),
      Text(
        (name ?? tr('CMDR UNKNOWN')).toUpperCase(),
        key: const ValueKey('cmdr-name'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: EdnaTheme.orange,
          fontSize: EdnaTheme.fontTitle,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
      if (links.isNotEmpty) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: links),
      ],
    ],
  );
}

/// The page of a commander at a [site], opened in the browser.
class PilotLink extends StatelessWidget {
  const PilotLink({super.key, required this.site, required this.url});

  /// The name of the site, e.g. `Inara`.
  final String site;
  final Uri url;

  @override
  Widget build(final BuildContext context) => Tooltip(
    message: tr('Open at {site}', {'site': site}),
    child: OutlinedButton.icon(
      onPressed: () => unawaited(openLink(url)),
      style: const ButtonStyle(
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
        minimumSize: WidgetStatePropertyAll(Size(0, 30)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        textStyle: WidgetStatePropertyAll(
          TextStyle(
            fontFamily: EdnaTheme.fontFamily,
            fontSize: EdnaTheme.fontSmall,
          ),
        ),
      ),
      iconAlignment: IconAlignment.end,
      icon: const Icon(Icons.open_in_new, size: 14),
      label: Text(site),
    ),
  );
}

/// A value of the [PilotHeader] below its label.
class PilotFact extends StatelessWidget {
  const PilotFact({
    super.key,
    required this.label,
    this.value,
    this.action,
    this.details = const [],
  });

  final String label;

  /// `null` if there is none: the [details] tell why.
  final String? value;

  /// Beside the [value], e.g. a button.
  final Widget? action;

  /// More about the [value], one line each.
  final List<String> details;

  @override
  Widget build(final BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label.toUpperCase(), style: EdnaTheme.subHeading),
      const SizedBox(height: 4),
      if (value case final value?)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                value,
                style: TextStyle(
                  color: EdnaTheme.orange,
                  fontSize: EdnaTheme.fontLarge,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (action case final action?) ...[
              const SizedBox(width: 6),
              action,
            ],
          ],
        ),
      for (final detail in details)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            detail,
            style: const TextStyle(
              color: EdnaTheme.textMediumEmphasis,
              fontSize: EdnaTheme.fontSmall,
            ),
          ),
        ),
    ],
  );
}

/// [gauges] side by side, in as many rows as they need.
class Gauges extends StatelessWidget {
  const Gauges(this.gauges, {super.key});

  final List<Widget> gauges;

  /// The least and the most room of a gauge.
  static const double _minWidth = 100;
  static const double _maxWidth = 140;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
    child: LayoutBuilder(
      builder: (final context, final constraints) {
        final width = constraints.maxWidth;
        final columns = math.max(1, width ~/ _minWidth);
        return Wrap(
          runSpacing: 12,
          children: [
            for (final gauge in gauges)
              SizedBox(
                width: math.min(width / columns, _maxWidth),
                child: gauge,
              ),
          ],
        );
      },
    ),
  );
}

/// The rank [name] of [kind] as a [Gauge].
class RankGauge extends StatelessWidget {
  const RankGauge({
    super.key,
    required this.kind,
    required this.name,
    this.progress,
  });

  final RankKind kind;

  /// The English name of the rank, see [RankKind.names].
  final String name;

  /// The progress towards the next rank in percent, `null` if not known.
  final int? progress;

  /// The ranks as they are shown, those of the navies last.
  static const order = [
    RankKind.combat,
    RankKind.trade,
    RankKind.exploration,
    RankKind.mercenary,
    RankKind.exobiologist,
    RankKind.cqc,
    RankKind.federation,
    RankKind.empire,
  ];

  static String _title(final RankKind kind) => switch (kind) {
    RankKind.combat => tr('Combat'),
    RankKind.trade => tr('Trade'),
    RankKind.exploration => tr('Exploration'),
    RankKind.mercenary => tr('Mercenary'),
    RankKind.exobiologist => tr('Exobiologist'),
    RankKind.cqc => tr('CQC / Arena'),
    RankKind.federation => tr('Federation Navy'),
    RankKind.empire => tr('Empire Navy'),
  };

  static IconData _icon(final RankKind kind) => switch (kind) {
    RankKind.combat => Icons.shield,
    RankKind.trade => Icons.swap_horiz,
    RankKind.exploration => Icons.explore,
    RankKind.mercenary => Icons.directions_run,
    RankKind.exobiologist => Icons.biotech,
    RankKind.cqc => Icons.sports_esports,
    RankKind.federation => Icons.account_balance,
    RankKind.empire => Icons.castle,
  };

  @override
  Widget build(final BuildContext context) {
    final maxed = name == kind.names.last;
    final percent = maxed ? 100 : progress?.clamp(0, 100);
    return Gauge(
      icon: _icon(kind),
      title: _title(kind),
      value: tr(name),
      trailing: maxed
          ? tr('MAX')
          : percent == null
          ? '–'
          : '$percent%',
      fraction: (percent ?? 0) / 100,
    );
  }
}

/// A circle around an icon which closes with the progress, and below it how
/// far it is, what it is about and the level reached.
class Gauge extends StatelessWidget {
  const Gauge({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.trailing,
    required this.fraction,
    this.color,
  });

  final IconData icon;
  final String title;
  final String value;

  /// The progress in words, directly below the circle.
  final String trailing;

  /// How far the circle is closed, from 0 to 1; below 0 it closes the other
  /// way round.
  final double fraction;
  final Color? color;

  @override
  Widget build(final BuildContext context) {
    final color = this.color ?? EdnaTheme.orange;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        children: [
          GaugeCircle(
            fraction: fraction,
            color: color,
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 4),
          Text(
            trailing,
            style: EdnaTheme.numbers(
              color: color,
              fontSize: EdnaTheme.fontSmall,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title.toUpperCase(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: EdnaTheme.subHeading.copyWith(
              fontSize: EdnaTheme.fontTiny,
              letterSpacing: 0,
            ),
          ),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: color,
              fontSize: EdnaTheme.fontSmall,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

/// The closing circle of a [Gauge], around [child].
class GaugeCircle extends StatelessWidget {
  const GaugeCircle({
    super.key,
    required this.fraction,
    required this.color,
    required this.child,
  });

  final double fraction;
  final Color color;
  final Widget child;

  @override
  Widget build(final BuildContext context) => CustomPaint(
    painter: _GaugePainter(
      fraction: fraction,
      color: color,
      track: EdnaTheme.rule,
    ),
    child: SizedBox.square(dimension: 56, child: Center(child: child)),
  );
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter({
    required this.fraction,
    required this.color,
    required this.track,
  });

  final double fraction;
  final Color color;
  final Color track;

  static const double _stroke = 4;

  @override
  void paint(final Canvas canvas, final Size size) {
    final circle = (Offset.zero & size).deflate(_stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..color = track;
    canvas
      ..drawOval(circle, paint)
      ..drawArc(
        circle,
        -math.pi / 2,
        fraction * 2 * math.pi,
        false,
        paint..color = color,
      );
  }

  @override
  bool shouldRepaint(final _GaugePainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.color != color ||
      oldDelegate.track != track;
}
