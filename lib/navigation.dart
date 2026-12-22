import 'dart:async' show Timer, unawaited;

import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/galaxy_map/galaxy_model.dart' show proceduralSector;
import 'package:edna/galaxy_map/view/saved_view.dart' show selectedOtherSystem;
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/nav_structure.dart' show navSectionOf;
import 'package:edna/network/service_health.dart' show ServiceHealth;
import 'package:edna/news/news_page.dart' show ingameDate, daysSinceLastArticle;
import 'package:edna/pilot_activity.dart' show PilotActivity;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart';
import 'package:edna/version.dart' show ednaVersion, ednaVersionDisplay;
import 'package:edna/widgets/edna_logo.dart' show EdnaLogo;
import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:material_ui/material_ui.dart';

/// The pieces of the navigation the app and the web app share, so that both
/// look the same.

/// What the app bar says for the page [page]: the commander, the system, ...
/// whatever fits the page and is known. Empty if nothing fits.
String appBarText(final String page, {String? selectedSystem}) {
  final session = SessionStorage();
  final cmdr = session.commander?.name;
  final system = session.fsdJump?.starsystem ?? session.location?.starsystem;
  final parts = switch (page) {
    'carrier' ||
    'carrier_cargo' ||
    'carrier_market' ||
    'carrier_bartender' ||
    'carrier_finance' ||
    'carrier_history' => [
      ?session.carrier.name,
      ?session.carrier.callsign,
      if (page == 'carrier') tr('Overview') else ?pageTitle(page),
    ],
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
      if ((session.capi?.ships.length ?? 0) > 0)
        tr('{n} ships', {'n': '${session.capi!.ships.length}'}),
    ],
    'system_map' => [?(selectedSystem ?? session.systemMap?.name ?? system)],
    'cargo' || 'materials' || 'bounty_hunting' || 'missions' => [?system],
    'route' => [
      if (session.navRoute.destination case final d?) d.system,
      if (!session.navRoute.isEmpty && !session.navRoute.arrived)
        tr('{n} jumps', {'n': '${session.navRoute.jumpsLeft}'}),
    ],
    'mining' => [
      if (session.mining.totalRefined > 0) '${session.mining.totalRefined} t',
      ?system,
    ],
    'survey' => [?(session.survey.system ?? system)],
    'colonisation' => [?pageTitle(page)],
    'powerplay' => [
      ?session.powerplay.system?.system,
      if (session.powerplay.sessionMerits != 0)
        tr('{merits} merits', {
          'merits': formatNumber(session.powerplay.sessionMerits),
        }),
    ],
    'galaxy_map' => [tr('Galaxy Map')],
    'galnet_news' => [ingameDate()],
    _ => <String>[],
  };
  return parts.join('  ·  ');
}

/// What the player sees of [page] in words; `null` for pages outside of the
/// navigation, such as the notices shown in place of a page.
String? pageTitle(final String page) => switch (page) {
  'ship_controls' => tr('Ship Controls'),
  'ship_status' => tr('Ship Status'),
  'srv' => 'SRV',
  'on_foot' => tr('On Foot'),
  'system_map' => tr('System Map'),
  'galaxy_map' => tr('Galaxy Map'),
  'bounty_hunting' => tr('Bounty Hunting'),
  'cargo' => tr('Cargo'),
  'materials' => tr('Materials'),
  'locker' => tr('Locker'),
  'missions' => tr('Missions'),
  'route' => tr('Route'),
  'mining' => tr('Mining'),
  'colonisation' => tr('Colonies'),
  'powerplay' => tr('Powerplay'),
  'codex' => tr('Codex'),
  'emergency' => tr('Emergency'),
  'survey' => tr('Exploration'),
  'camera_suite' => tr('Camera Suite'),
  'gallery' => tr('Gallery'),
  'bookmarks' => tr('Bookmarks'),
  'carrier' => tr('Fleet Carrier'),
  'carrier_cargo' => tr('Cargo'),
  'carrier_market' => tr('Market'),
  'carrier_bartender' => tr('Bartender'),
  'carrier_finance' => tr('Finance'),
  'carrier_history' => tr('History'),
  'station' => tr('Station'),
  'wing' => tr('Wing'),
  'pilot_information' => tr('Pilot Information'),
  'comms' => tr('Comms'),
  'feed' => tr('Feed'),
  'crime' => tr('Vouchers & Legal'),
  'fleet' => tr('Fleet'),
  'galnet_news' => tr('Galnet News'),
  'frontier_news' => tr('News from Frontier'),
  _ => null,
};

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
    final since = wing.since;
    final count = tr('{count} wing mates', {'count': wing.members.length});
    if (since == null) return count;
    final time = formatClock(since);
    return '$count · ${tr('since {time}', {'time': time})}';
  }
  if (page != 'galaxy_map') return '';
  final map = SessionStorage().galaxyMap;
  final name = map?.current?.name;
  if (map == null || name == null) return '';
  // Systems of the sector are named after it: "Eorld Byoi AB-C d1-2". Those
  // without a position count too, though the map cannot draw them.
  final sector = proceduralSector(name);
  if (sector == null) {
    return tr('{count} systems visited', {
      'count': map.visited.length + map.unplaced,
    });
  }
  final count =
      map.visited.where((s) => s.name.startsWith('$sector ')).length +
      map.unplacedInSector;
  return tr('{count} systems visited in {sector}', {
    'count': count,
    'sector': sector,
  });
}

/// The title of the app bar: the [ActivityMenu], and set apart from it by a
/// rule what [appBarText] says for [page], nothing if there is nothing to say.
///
/// Screen readers hear the text as a heading named after the page, see [pageTitle],
/// and are told the name when another page is shown: what the app bar shows
/// is about the game, not which page this is.
class EdnaAppBarTitle extends StatefulWidget {
  const EdnaAppBarTitle({super.key, this.page = ''});

  final String page;

  @override
  State<EdnaAppBarTitle> createState() => _EdnaAppBarTitleState();
}

class _EdnaAppBarTitleState extends State<EdnaAppBarTitle> {
  @override
  void didUpdateWidget(final EdnaAppBarTitle old) {
    super.didUpdateWidget(old);
    final title = pageTitle(widget.page);
    if (title == null || pageTitle(old.page) == title) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        title,
        Directionality.of(context),
      ),
    );
  }

  @override
  Widget build(final BuildContext context) => Row(
    children: [
      const ActivityMenu(),
      Expanded(
        child: Semantics(
          header: true,
          label: pageTitle(widget.page),
          child: _text(),
        ),
      ),
    ],
  );

  Widget _text() => StreamBuilder<int>(
    // The age of the last message goes on while nothing else happens.
    stream: Stream.periodic(const Duration(seconds: 30), (i) => i),
    builder: (final context, _) => ListenableBuilder(
      listenable: Listenable.merge([SessionStorage(), daysSinceLastArticle]),
      builder: (final context, _) {
        final text = appBarText(
          widget.page,
          selectedSystem: widget.page == 'system_map'
              ? selectedOtherSystem(context, SessionStorage().systemMap)?.name
              : null,
        );
        if (text.isEmpty) return const SizedBox.shrink();
        final sub = appBarSubtext(widget.page);
        return Row(
          children: [
            const HudVerticalRule(),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    text.toUpperCase(),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      letterSpacing: 1.2,
                      color: EdnaTheme.orange,
                    ),
                  ),
                  if (sub.isNotEmpty)
                    Text(
                      sub.toUpperCase(),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: EdnaTheme.fontTiny,
                        letterSpacing: 1.2,
                        color: EdnaTheme.orange.withValues(alpha: 0.65),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Lets the pilot choose a [PilotActivity]; shows the icon of the chosen one.
class ActivityMenu extends StatelessWidget {
  const ActivityMenu({super.key});

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: EdnaAppSettings(),
    builder: (final context, _) {
      final settings = EdnaAppSettings();
      final chosen = settings.pilotActivity;
      return PopupMenuButton<PilotActivity>(
        key: const ValueKey('activity-menu'),
        tooltip: [tr('Choose activity'), ?chosen?.label].join(' · '),
        position: PopupMenuPosition.under,
        initialValue: chosen,
        onSelected: (final activity) => settings.pilotActivity = activity,
        itemBuilder: (_) => [
          for (final activity in PilotActivity.values)
            PopupMenuItem(
              key: ValueKey('activity-${activity.name}'),
              value: activity,
              child: Row(
                children: [
                  Icon(activity.icon, color: EdnaTheme.orange),
                  const SizedBox(width: 12),
                  Text(activity.label),
                ],
              ),
            ),
        ],
        child: Container(
          height: kMinInteractiveDimension,
          padding: const EdgeInsets.only(left: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(chosen?.icon ?? Icons.assistant, color: EdnaTheme.orange),
              Icon(Icons.arrow_drop_down, size: 20, color: EdnaTheme.orange),
            ],
          ),
        ),
      );
    },
  );
}

/// The top of the navigation: the logo and the name on one line, and under
/// them, across the header, room for what there is to tell.
///
/// For the first [greetingTime] after E.D.N.A. starts, that is its version
/// ("DEVELOPER BUILD" for a build without one); after it a [notice], such as a
/// lost connection to the server, with an optional [noticeDetail]. Without a
/// notice it names the services which do not answer, see [ServiceHealth]. The
/// room is always kept, so that nothing moves or changes size when something
/// comes or goes.
class EdnaDrawerHeader extends StatefulWidget {
  const EdnaDrawerHeader({super.key, this.notice, this.noticeDetail});

  final String? notice;
  final String? noticeDetail;

  /// How long the version is shown after E.D.N.A. starts.
  static const Duration greetingTime = Duration(seconds: 5);

  /// Whether the version was shown for [greetingTime]: then it is not shown
  /// again, not even by a header built anew.
  static bool _greeted = false;

  /// Shows the version again, as after a start: for tests.
  @visibleForTesting
  static void debugResetGreeting() => _greeted = false;

  @override
  State<EdnaDrawerHeader> createState() => _EdnaDrawerHeaderState();
}

class _EdnaDrawerHeaderState extends State<EdnaDrawerHeader> {
  static const double _logoSize = 32;

  /// The height of the line of the name as Aldrich has it: 1475 units above the
  /// baseline and 430 below it, of 2048.
  static const double _lineHeight = (1475 + 430) / 2048;

  /// How far down the name goes, in parts of its height, for the middle of
  /// its capitals, 1434 units high, to be that of the logo.
  static const double _capsShift = (430 - (1475 - 1434)) / 2 / (1475 + 430);

  Timer? _greeting;

  @override
  void initState() {
    super.initState();
    if (!EdnaDrawerHeader._greeted) {
      _greeting = Timer(EdnaDrawerHeader.greetingTime, () {
        EdnaDrawerHeader._greeted = true;
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _greeting?.cancel();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => Container(
    height: 104,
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
      boxShadow: [
        BoxShadow(
          color: EdnaTheme.orange.withValues(alpha: 0.25),
          blurRadius: 10,
          offset: const Offset(0, 1),
          spreadRadius: -6,
        ),
      ],
    ),
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        // The upper left, where the name is, shaded: dark in
        // the corner, fading out towards the right and the bottom with no
        // edge, so that they stand out of the lit header. Over the whole
        // header, its padding too.
        Positioned(
          left: -16,
          top: -16,
          right: -16,
          bottom: -16,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.topLeft,
                  radius: 2.6,
                  colors: [
                    Colors.black.withValues(alpha: 0.65),
                    Colors.black.withValues(alpha: 0.45),
                    Colors.black.withValues(alpha: 0),
                  ],
                  stops: const [0, 0.45, 1],
                ),
              ),
            ),
          ),
        ),
        _content(),
      ],
    ),
  );

  Widget _content() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          EdnaLogo(size: _logoSize, color: EdnaTheme.orange),
          const SizedBox(width: 10),
          Expanded(child: _name()),
        ],
      ),
      const SizedBox(height: 6),
      Expanded(child: _told()),
    ],
  );

  /// The name, its line as high as the logo.
  Widget _name() => SizedBox(
    height: _logoSize,
    child: FittedBox(
      alignment: Alignment.centerLeft,
      child: FractionalTranslation(
        translation: const Offset(0, _capsShift),
        child: Text(
          'E.D.N.A.',
          maxLines: 1,
          textHeightBehavior: const TextHeightBehavior(
            applyHeightToFirstAscent: false,
            applyHeightToLastDescent: false,
          ),
          style: TextStyle(
            fontFamily: EdnaTheme.fontFamily,
            fontSize: EdnaTheme.fontDisplay,
            height: _lineHeight,
            letterSpacing: 2,
            color: EdnaTheme.orange,
            shadows: HudFx.textBloom(EdnaTheme.orange),
          ),
        ),
      ),
    ),
  );

  /// What there is to tell under the name, see [EdnaDrawerHeader].
  Widget _told() {
    if (!EdnaDrawerHeader._greeted) {
      return _notice(
        ednaVersion == 'undefined'
            ? tr('DEVELOPER BUILD')
            : tr('Version {version}', {'version': ednaVersionDisplay}),
        null,
        icon: Icons.info_outline,
        color: EdnaTheme.orange,
      );
    }
    if (widget.notice case final notice?) {
      return _notice(notice, widget.noticeDetail);
    }
    return ListenableBuilder(
      listenable: ServiceHealth.instance,
      builder: (final context, _) {
        final down = ServiceHealth.instance.troubles.keys;
        return down.isEmpty
            ? const SizedBox.shrink()
            : _notice(
                tr('Not answering: {services}', {
                  'services': [for (final s in down) s.label].join(', '),
                }),
                tr('See Status & information'),
              );
      },
    );
  }

  Widget _notice(
    final String text,
    final String? detail, {
    final IconData icon = Icons.cloud_off,
    final Color? color,
  }) {
    final tint = color ?? EdnaTheme.warn;
    final style = TextStyle(
      fontSize: EdnaTheme.fontSmall,
      height: 1.3,
      color: tint,
    );
    return Column(
      key: const ValueKey('nav-notice'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 13, color: tint),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                text,
                maxLines: detail == null ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: style.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        if (detail != null)
          Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.copyWith(color: tint.withValues(alpha: 0.75)),
          ),
      ],
    );
  }
}

/// A page some part of the app wants shown, e.g. the galaxy map from the
/// missions; the app and the web app go there and set it back to `null`.
final ValueNotifier<String?> pageRequest = ValueNotifier<String?>(null);

/// Whether the desktop may ask for [page] (`edna --page`, the D-Bus action
/// `show-page`, see `linux/runner/my_application.cc`): the pages of the
/// navigation, the preferences and About, never the notices shown in place
/// of a page.
bool isDesktopPage(final String page) =>
    navSectionOf(page) != null || page == 'preferences' || page == 'help_about';

/// The page of `--page <id>` or `--page=<id>` among the command line [args].
String? pageArgument(final List<String> args) {
  for (final (i, arg) in args.indexed) {
    if (arg.startsWith('--page=')) return arg.substring('--page='.length);
    if (arg == '--page' && i + 1 < args.length) return args[i + 1];
  }
  return null;
}

/// Shows [page] for the desktop, see [isDesktopPage]; anything else is only
/// logged.
void requestDesktopPage(final String page) {
  if (isDesktopPage(page)) {
    pageRequest.value = page;
  } else {
    debugPrint('No page "$page" to show.');
  }
}

/// A system the galaxy map should show. Bookmark targets carry an address.
final galaxyMapFocus = ValueNotifier<({String name, String? address})?>(null);

/// A commander whose messages the comms page should show: it takes the name
/// into its search and sets this back to `null`.
final ValueNotifier<String?> commsFilter = ValueNotifier<String?>(null);

/// Opens the comms page on what the commander [name] said.
void showMessagesInComms(final String name) {
  commsFilter.value = name;
  pageRequest.value = 'comms';
}

/// Opens the galaxy map on the system [name].
void showSystemOnGalaxyMap(final String name, {final String? address}) {
  galaxyMapFocus.value = (name: name, address: address);
  pageRequest.value = 'galaxy_map';
}
