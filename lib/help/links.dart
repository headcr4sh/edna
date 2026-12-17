import 'dart:async' show unawaited;

import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/help/podcasts.dart' show PodcastsSection;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart' show HudBorder;
import 'package:edna/widgets/hud_section.dart' show HudSectionHeading;
import 'package:material_ui/material_ui.dart';

/// A place on the web worth knowing about: a service, a community, an app.
final class EdnaLink {
  const EdnaLink(this.name, this.about, this.url);

  final String name;

  /// What it is, in one to three lines; translated with `tr` when shown.
  final String about;
  final String url;
}

/// Links which belong together, under a heading.
final class EdnaLinkSection {
  const EdnaLinkSection(this.id, this.icon, this.links);

  final String id;
  final IconData icon;
  final List<EdnaLink> links;

  String get heading => switch (id) {
    'services' => tr('Services & APIs'),
    'communities' => tr('Communities'),
    'companions' => tr('Companion apps'),
    _ => tr('Tools & planners'),
  };

  String get intro => switch (id) {
    'services' => tr(
      'The services E.D.N.A. asks and sends data to, and their documentation.',
    ),
    'communities' => tr('Players helping players: join in, fly together.'),
    'companions' => tr(
      'Apps with a scope like E.D.N.A.\'s, and its inspiration. They work '
      'well side by side with it.',
    ),
    _ => tr('Plan ships, engineering and expeditions.'),
  };
}

/// The services, communities and apps of the Elite Dangerous ecosystem
/// E.D.N.A. is part of.
const List<EdnaLinkSection> ednaLinks = [
  EdnaLinkSection('services', Icons.hub_outlined, [
    EdnaLink(
      'Frontier Companion API',
      'Frontier\'s own API for the profile, markets and fleet carriers of the '
          'logged-in commander.',
      'https://hosting.zaonce.net/docs/oauth2/instructions.html',
    ),
    EdnaLink(
      'EDDN - Elite Dangerous Data Network',
      'The relay through which tools share markets, exploration data and more '
          'with everyone else.',
      'https://github.com/EDCD/EDDN',
    ),
    EdnaLink(
      'EDSM - Elite Dangerous Star Map',
      'Star map, travel logs and an API for systems, bodies and stations.',
      'https://www.edsm.net/en/api',
    ),
    EdnaLink(
      'Inara',
      'Commander profiles, squadrons, markets and an API to keep them '
          'up to date.',
      'https://inara.cz/elite/inara-api-docs/',
    ),
    EdnaLink(
      'Spansh',
      'Route plotters (neutron, road to riches, fleet carrier) and fast '
          'searches for systems and stations.',
      'https://spansh.co.uk',
    ),
    EdnaLink(
      'I.N.T.R.A.',
      'Mission and target system pairs and statistics for bounty hunters.',
      'https://iniv.space/intra/',
    ),
  ]),
  EdnaLinkSection('communities', Icons.groups_outlined, [
    EdnaLink(
      'EDCD - Elite Dangerous Community Developers',
      'The developers behind EDDN, EDMarketConnector, EDDI and shared game '
          'data such as FDevIDs.',
      'https://edcd.github.io',
    ),
    EdnaLink(
      'The Fuel Rats',
      'Out of fuel? They come to you, anywhere in the galaxy, free of charge.',
      'https://fuelrats.com',
    ),
    EdnaLink(
      'The Hull Seals',
      'Hull repairs for ships in trouble, by commanders for commanders.',
      'https://hullseals.space',
    ),
    EdnaLink(
      'Canonn Interstellar Research Group',
      'Research into the mysteries of the galaxy: Thargoids, Guardians, '
          'biology and more.',
      'https://canonn.science',
    ),
    EdnaLink(
      'Frontier Forums',
      'The official forums of Elite Dangerous.',
      'https://forums.frontier.co.uk/forums/elite-dangerous/',
    ),
    EdnaLink(
      'r/EliteDangerous',
      'The Elite Dangerous community on Reddit.',
      'https://www.reddit.com/r/EliteDangerous/',
    ),
  ]),
  EdnaLinkSection('companions', Icons.extension_outlined, [
    EdnaLink(
      'EDDI',
      'Voice companion which reacts to what happens in the game, with '
          'VoiceAttack integration.',
      'https://github.com/EDCD/EDDI',
    ),
    EdnaLink(
      'EDMarketConnector',
      'Shares markets and journal data with EDDN, EDSM and Inara; extended '
          'by many plugins.',
      'https://github.com/EDCD/EDMarketConnector',
    ),
    EdnaLink(
      'EDDiscovery',
      'Journal browser, 3D galaxy map, exploration and route tools in one '
          'application.',
      'https://github.com/EDDiscovery/EDDiscovery',
    ),
    EdnaLink(
      'ICARUS Terminal',
      'Ship, navigation and engineering panels in a window or on another '
          'device, in the style of the game. E.D.N.A. uses its icons.',
      'https://github.com/iaincollins/icarus',
    ),
    EdnaLink(
      'Elite Observatory',
      'Watches the journal for interesting finds and notifies about them.',
      'https://github.com/Xjph/ObservatoryCore',
    ),
    EdnaLink(
      'ED Odyssey Materials Helper',
      'Tracks on-foot materials, engineering blueprints and wishlists.',
      'https://github.com/jixxed/ed-odyssey-materials-helper',
    ),
    EdnaLink(
      'EDDA',
      'Copilot for route planning, voice alerts and trading; free and open '
          'source, for Windows (Linux in alpha).',
      'https://edda-app.com/',
    ),
  ]),
  EdnaLinkSection('tools', Icons.build_outlined, [
    EdnaLink(
      'Coriolis',
      'Ship builder: outfitting, engineering and the resulting performance.',
      'https://coriolis.io',
    ),
    EdnaLink(
      'EDSY',
      'Ship builder with detailed engineering and experimental effects.',
      'https://edsy.org',
    ),
    EdnaLink(
      'RES Distances Calculator',
      'Systems with Resource Extraction Sites and Compromised Nav Beacons, '
          'and where in them, kept by CMDR VicTic.',
      'https://edtools.cc/res.php',
    ),
    EdnaLink(
      'EDAstro',
      'Maps and statistics drawn from the data of the community.',
      'https://edastro.com',
    ),
    EdnaLink(
      'EDCAS - Elite Dangerous Commander Assistant System',
      'Galaxy database from the journals of commanders and EDDN: markets, '
          'modules, factions, exobiology and trade routes. Supported by the '
          'squadron Legion LXVI.',
      'https://edcas.de/',
    ),
    EdnaLink(
      'ED Server Tick',
      'Live countdown to the next BGS tick of any system, with its tick '
          'history. From the data of EDCAS.',
      'https://edservertick.de/',
    ),
    EdnaLink(
      'Raven Colonial',
      'Plans colonised systems and tracks construction sites and fleet '
          'carrier cargo, together with other commanders.',
      'https://ravencolonial.com/',
    ),
  ]),
];

/// The services, communities and apps around E.D.N.A., on one page.
class LinksView extends StatelessWidget {
  const LinksView({super.key, this.sections = ednaLinks});

  final List<EdnaLinkSection> sections;

  @override
  Widget build(final BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: ListView(
        key: const ValueKey('links-list'),
        padding: const EdgeInsets.all(16),
        children: [
          for (final section in sections) ...[
            HudSectionHeading(
              key: ValueKey('links-${section.id}'),
              icon: section.icon,
              title: section.heading,
              intro: section.intro,
            ),
            for (final link in section.links) LinkTile(link: link),
            const SizedBox(height: 12),
          ],
          const PodcastsSection(),
        ],
      ),
    ),
  );
}

/// One link: its name, what it is and where, opened in the browser of the
/// system when tapped.
class LinkTile extends StatelessWidget {
  const LinkTile({super.key, required this.link});

  final EdnaLink link;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    final url = Uri.parse(link.url);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: accent.withValues(alpha: 0.05),
        shape: HudBorder(side: EdnaTheme.frameSide()),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('link-${link.url}'),
          onTap: () => unawaited(openLink(url)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        link.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: EdnaTheme.textHighEmphasis,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr(link.about),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: EdnaTheme.fontSmall,
                          color: EdnaTheme.label,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${url.host}${url.path == '/' ? '' : url.path}',
                        style: TextStyle(
                          fontSize: EdnaTheme.fontSmall,
                          color: accent,
                          decoration: TextDecoration.underline,
                          decorationColor: accent.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.open_in_new, size: 18, color: accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
