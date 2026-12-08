import 'package:edna/theme/edna_theme.dart';
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/l10n/tr.dart';
import 'package:flutter/material.dart';

/// The pieces of the navigation the app and the web app share, so that both
/// look the same.

/// The title of the app bar: the name of the app in wide capitals with its
/// long name below.
class EdnaAppBarTitle extends StatelessWidget {
  const EdnaAppBarTitle({super.key});

  @override
  Widget build(final BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          (l10n?.appTitle ?? 'E.D.N.A.').toUpperCase(),
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          (l10n?.appName ?? 'Elite Dangerous Navigation Assistant')
              .toUpperCase(),
          style: TextStyle(
            fontSize: 10,
            letterSpacing: 2.5,
            color: EdnaTheme.orange.withValues(alpha: 0.65),
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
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
  'pilot_information': 'Ranks & Stats',
};

/// What the entry for the page [id] says below its title, in the language of
/// the app.
String navSubtitle(final String id) {
  final text = navSubtitles[id];
  return text == null ? '' : tr(text);
}
