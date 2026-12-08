import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:flutter/material.dart';

/// The pieces of the navigation the app and the web app share, so that both
/// look the same.

/// The title of the app bar: the name of the app with its long name below.
class EdnaAppBarTitle extends StatelessWidget {
  const EdnaAppBarTitle({super.key});

  @override
  Widget build(final BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l10n.appTitle, overflow: TextOverflow.ellipsis),
        Text(
          l10n.appName,
          textScaler: const TextScaler.linear(0.6),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

/// The orange header with the logo at the top of the navigation.
class EdnaDrawerHeader extends StatelessWidget {
  const EdnaDrawerHeader({super.key});

  @override
  Widget build(final BuildContext context) => DrawerHeader(
    decoration: const BoxDecoration(color: Colors.orange),
    child: Container(
      width: 32.0,
      height: 32.0,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 2.0)],
        border: Border.all(color: Colors.deepOrange, width: 2.0),
        image: const DecorationImage(
          image: AssetImage('assets/icons/ed_logo_clean.png'),
          fit: BoxFit.scaleDown,
        ),
      ),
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
