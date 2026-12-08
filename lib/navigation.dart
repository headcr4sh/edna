import 'package:edna/theme/edna_theme.dart';
import 'package:edna/news/news_page.dart' show ingameDate;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/l10n/tr.dart';
import 'package:flutter/material.dart';

/// The pieces of the navigation the app and the web app share, so that both
/// look the same.

/// What the app bar says for the page [page]: the commander, the system, ...
/// whatever fits the page and is known. Empty if nothing fits.
String appBarText(final String page) {
  final session = SessionStorage();
  final cmdr = session.commander?.name;
  final system = session.fsdJump?.starsystem ?? session.location?.starsystem;
  final parts = switch (page) {
    'ship_controls' ||
    'ship_status' ||
    'srv' ||
    'on_foot' ||
    'pilot_information' ||
    'wing' ||
    'comms' => [if (cmdr != null) 'CMDR $cmdr', ?system],
    'system_map' || 'galaxy_map' => [?system],
    'galnet_news' => [ingameDate()],
    _ => <String>[],
  };
  return parts.join('  ·  ');
}

/// The title of the app bar: what [appBarText] says for [page], nothing if
/// there is nothing to say.
class EdnaAppBarTitle extends StatelessWidget {
  const EdnaAppBarTitle({super.key, this.page = ''});

  final String page;

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: SessionStorage(),
    builder: (final context, _) {
      final text = appBarText(page);
      if (text.isEmpty) return const SizedBox.shrink();
      return Text(
        text.toUpperCase(),
        overflow: TextOverflow.ellipsis,
        style: TextStyle(letterSpacing: 2.5, color: EdnaTheme.orange),
      );
    },
  );
}

/// The top of the navigation: the logo between thin lines of the HUD colour.
class EdnaDrawerHeader extends StatelessWidget {
  const EdnaDrawerHeader({super.key});

  @override
  Widget build(final BuildContext context) => Container(
    height: 120,
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          EdnaTheme.orange.withValues(alpha: 0.28),
          EdnaTheme.orange.withValues(alpha: 0.03),
        ],
      ),
      border: Border(bottom: BorderSide(color: EdnaTheme.orange, width: 1)),
    ),
    child: Row(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: EdnaTheme.orange, width: 1.5),
            image: const DecorationImage(
              image: AssetImage('assets/icons/ed_logo_clean.png'),
              fit: BoxFit.scaleDown,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            'E.D.N.A.',
            style: TextStyle(
              fontFamily: EdnaTheme.fontFamily,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: 4,
              color: EdnaTheme.orange,
            ),
          ),
        ),
      ],
    ),
  );
}

/// What the entry for a page says below its title.
const Map<String, String> navSubtitles = {
  'ship_controls': 'Systems & Flight Controls',
  'ship_status': '<Ship_name>',
  'srv': 'Surface Vehicle',
  'on_foot': 'Suit & Surroundings',
  'system_map': 'Current System',
  'galaxy_map': 'Where You Are & Have Been',
  'camera_suite': 'Photo & Free Camera',
  'wing': 'Wing Mates',
  'comms': 'Messages & Commanders',
  'galnet_news': 'Latest Galnet Intel',
  'pilot_information': 'Ranks & Stats',
};

/// What the entry for the page [id] says below its title, in the language of
/// the app.
String navSubtitle(final String id) {
  final text = navSubtitles[id];
  return text == null ? '' : tr(text);
}
