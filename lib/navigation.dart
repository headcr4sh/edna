import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart';
import 'package:edna/news/news_page.dart' show ingameDate, daysSinceLastArticle;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:material_ui/material_ui.dart';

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
    'comms' ||
    'feed' ||
    'crime' ||
    'emergency' => [if (cmdr != null) 'CMDR $cmdr', ?system],
    'fleet' => [
      if (session.capi?.carrier case final c?) c.callsign,
      if ((session.capi?.ships.length ?? 0) > 0)
        tr('{n} ships', {'n': '${session.capi!.ships.length}'}),
    ],
    'system_map' ||
    'cargo' ||
    'materials' ||
    'bounty_hunting' ||
    'missions' => [?system],
    'route' => [
      if (session.navRoute.destination case final d?) d.system,
      if (!session.navRoute.isEmpty && !session.navRoute.arrived)
        tr('{n} jumps', {'n': '${session.navRoute.jumpsLeft}'}),
    ],
    'mining' => [
      if (session.mining.totalRefined > 0) '${session.mining.totalRefined} t',
      ?system,
    ],
    'survey' => [
      ?session.survey.system,
      if (session.survey.bodyCount case final n?)
        tr('{scanned} of {total} bodies', {
          'scanned': session.survey.scanned,
          'total': n,
        }),
    ],
    'earnings' => [
      if (!session.earnings.isEmpty) formatCredits(session.earnings.net),
    ],
    'colonisation' => [
      if (session.colonisation.current case final site?) ...[
        ?site.station,
        '${(site.progress * 100).clamp(0, 100).toStringAsFixed(0)} %',
      ] else
        ?session.colonisation.claim?.system,
    ],
    'powerplay' => [
      ?session.powerplay.system?.system,
      if (session.powerplay.sessionMerits != 0)
        tr('{merits} merits', {
          'merits': formatNumber(session.powerplay.sessionMerits),
        }),
    ],
    'galaxy_map' => [
      session.galaxyMap?.current?.name ?? tr('Position unknown'),
    ],
    'galnet_news' => [ingameDate()],
    'local_news' => [?system],
    _ => <String>[],
  };
  return parts.join('  ·  ');
}

/// What the app bar says below [appBarText], in small letters: on the galaxy
/// map how many systems of the sector of the player were visited.
String appBarSubtext(final String page) {
  if (page == 'galnet_news') {
    final days = daysSinceLastArticle.value;
    if (days == null) return '';
    return days == 0
        ? tr('Last article today')
        : tr('Last article {count} days ago', {'count': days});
  }
  if (page == 'comms') {
    final received = SessionStorage().chat.where((m) => !m.own);
    if (received.isEmpty) return '';
    final latest = received
        .map((m) => m.at)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final age = DateTime.now().difference(latest);
    if (age.inMinutes < 1) return tr('Last message just now');
    if (age.inHours < 1) {
      return tr('Last message {count} min ago', {'count': age.inMinutes});
    }
    if (age.inDays < 1) {
      return tr('Last message {count} h ago', {'count': age.inHours});
    }
    return tr('Last message {count} d ago', {'count': age.inDays});
  }
  if (page == 'wing') {
    final wing = SessionStorage().wing;
    if (wing == null) return '';
    final since = wing.since?.toLocal();
    final count = tr('{count} wing mates', {'count': wing.members.length});
    if (since == null) return count;
    final time =
        '${since.hour.toString().padLeft(2, '0')}:'
        '${since.minute.toString().padLeft(2, '0')}';
    return '$count · ${tr('since {time}', {'time': time})}';
  }
  if (page != 'galaxy_map') return '';
  final map = SessionStorage().galaxyMap;
  final name = map?.current?.name;
  if (map == null || name == null) return '';
  // Systems of the sector are named after it: "Eorld Byoi AB-C d1-2".
  final sector = RegExp(
    r'^(.+?) [A-Z]{2}-[A-Z] [a-h]\d+(?:-\d+)?$',
  ).firstMatch(name)?.group(1);
  if (sector == null) {
    return tr('{count} systems visited', {'count': map.visited.length});
  }
  final count = map.visited.where((s) => s.name.startsWith('$sector ')).length;
  return tr('{count} systems visited in {sector}', {
    'count': count,
    'sector': sector,
  });
}

/// The title of the app bar: what [appBarText] says for [page], nothing if
/// there is nothing to say.
class EdnaAppBarTitle extends StatelessWidget {
  const EdnaAppBarTitle({super.key, this.page = ''});

  final String page;

  @override
  Widget build(final BuildContext context) => StreamBuilder<int>(
    // The age of the last message goes on while nothing else happens.
    stream: Stream.periodic(const Duration(seconds: 30), (i) => i),
    builder: (final context, _) => ListenableBuilder(
      listenable: Listenable.merge([SessionStorage(), daysSinceLastArticle]),
      builder: (final context, _) {
        final text = appBarText(page);
        if (text.isEmpty) return const SizedBox.shrink();
        final sub = appBarSubtext(page);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text.toUpperCase(),
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                letterSpacing: 2.5,
                color: EdnaTheme.orange,
                shadows: HudFx.textBloom(EdnaTheme.orange, strength: 0.8),
              ),
            ),
            if (sub.isNotEmpty)
              Text(
                sub.toUpperCase(),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 2.5,
                  color: EdnaTheme.orange.withValues(alpha: 0.65),
                ),
              ),
          ],
        );
      },
    ),
  );
}

/// The top of the navigation: the logo between thin lines of the HUD colour.
///
/// Under the name it tells a [notice], such as a lost connection to the
/// server, with an optional [noticeDetail]. The room for it is always kept, so
/// that nothing moves or changes size when a notice comes or goes.
class EdnaDrawerHeader extends StatelessWidget {
  const EdnaDrawerHeader({super.key, this.notice, this.noticeDetail});

  final String? notice;
  final String? noticeDetail;

  /// The height kept for the notice: two lines of its text.
  static const double _noticeHeight = 32;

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
      boxShadow: [
        BoxShadow(
          color: EdnaTheme.orange.withValues(alpha: 0.25),
          blurRadius: 10,
          offset: const Offset(0, 1),
          spreadRadius: -6,
        ),
      ],
    ),
    child: Row(
      children: [
        HudRing(
          size: 72,
          child: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: HudFx.bloom(EdnaTheme.orange, strength: 0.5),
              image: const DecorationImage(
                image: AssetImage('assets/icons/ed_logo_clean.png'),
                fit: BoxFit.scaleDown,
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // One line, whatever the width: the notice below keeps its room.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'E.D.N.A.',
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: EdnaTheme.fontFamily,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 4,
                    color: EdnaTheme.orange,
                    shadows: HudFx.textBloom(EdnaTheme.orange),
                  ),
                ),
              ),
              SizedBox(
                height: _noticeHeight,
                child: notice == null ? null : _notice(notice!),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _notice(final String text) {
    final style = TextStyle(fontSize: 11, height: 1.3, color: EdnaTheme.warn);
    return Column(
      key: const ValueKey('nav-notice'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.cloud_off, size: 13, color: EdnaTheme.warn),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        if (noticeDetail != null)
          Text(
            noticeDetail!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.copyWith(
              color: EdnaTheme.warn.withValues(alpha: 0.75),
            ),
          ),
      ],
    );
  }
}

/// A page some part of the app wants shown, e.g. the galaxy map from the
/// missions; the app and the web app go there and set it back to `null`.
final ValueNotifier<String?> pageRequest = ValueNotifier<String?>(null);

/// A system the galaxy map should show, see [showSystemOnGalaxyMap]: the map
/// takes it and sets it back to `null`.
final ValueNotifier<String?> galaxyMapFocus = ValueNotifier<String?>(null);

/// A commander whose messages the comms page should show: it takes the name
/// into its search and sets this back to `null`.
final ValueNotifier<String?> commsFilter = ValueNotifier<String?>(null);

/// Opens the comms page on what the commander [name] said.
void showMessagesInComms(final String name) {
  commsFilter.value = name;
  pageRequest.value = 'comms';
}

/// Opens the galaxy map on the system [name].
void showSystemOnGalaxyMap(final String name) {
  galaxyMapFocus.value = name;
  pageRequest.value = 'galaxy_map';
}

/// What the entry for a page says below its title.
const Map<String, String> navSubtitles = {
  'ship_controls': 'Systems & Flight Controls',
  'ship_status': '<Ship_name>',
  'srv': 'Surface Vehicle',
  'on_foot': 'Suit & Surroundings',
  'system_map': 'Current System',
  'galaxy_map': 'Where You Are & Have Been',
  'bounty_hunting': 'Hunting Grounds (I.N.T.R.A.)',
  'missions': 'Destinations & Time Left',
  'route': 'Plotted Jumps & Fuel Stars',
  'mining': 'Prospector & Refinery',
  'earnings': 'Credits of This Session',
  'colonisation': 'Claims & Construction Sites',
  'powerplay': 'Pledge, System & Factions',
  'emergency': 'Fuel Rats & Hull Seals',
  'survey': 'Honk, Scan, Map & Sample',
  'cargo': 'Hold & Selling Prices',
  'materials': 'Raw, Manufactured & Encoded',
  'locker': 'Ship Locker & Backpack',
  'local_news': 'System & Station Bulletin',
  'camera_suite': 'Photo & Free Camera',
  'gallery': 'Screenshots Taken',
  'bookmarks': 'Places to Find Again',
  'carrier': 'Jumps, Tritium & Services',
  'station': 'Outfitting & Shipyard',
  'wing': 'Wing Mates',
  'comms': 'Messages & Commanders',
  'feed': 'Notable Events',
  'crime': 'Bounties, Bonds & Fines',
  'fleet': 'Ships, Carrier & Goals',
  'galnet_news': 'Latest Galnet Intel',
  'pilot_information': 'Ranks & Stats',
};

/// What the entry for the page [id] says below its title, in the language of
/// the app.
String navSubtitle(final String id) {
  final text = navSubtitles[id];
  return text == null ? '' : tr(text);
}
