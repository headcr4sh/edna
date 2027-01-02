@Tags(['preview'])
library;

import 'dart:async' show StreamController;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File, Platform;
import 'dart:math' show Random, cos, pi, sin;
import 'dart:typed_data' show ByteData;

import 'package:edna/adaptive_shell.dart' show AdaptiveShell;
import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/cargo/cargo_service.dart' show CargoService;
import 'package:edna/chat/commander_info.dart' show CommanderDirectory;
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/player_journal/journal_state.dart' show JournalState;
import 'package:edna/edsm/edsm_api.dart' show EdsmApi, EdsmBodies, EdsmStation;
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/galaxy_map/galaxy_service.dart' show GalaxyService;
import 'package:edna/galaxy_map/visited_systems.dart'
    show JournalByteProgress, JournalImport, VisitedSystems;
import 'package:edna/input/action_emitter.dart' show ActionTransport;
import 'package:edna/input/edna_actions.dart' show EdnaActions;
import 'package:edna/input/game_action.dart' show GameAction;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/nav_structure.dart';
import 'package:edna/navigation.dart' show EdnaAppBarTitle, EdnaDrawerHeader;
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/cargo_page.dart' show CargoPage;
import 'package:edna/status/chat_page.dart' show ChatPage;
import 'package:edna/status/emergency_page.dart' show EmergencyPage;
import 'package:edna/status/galaxy_map_page.dart' show GalaxyMapPage;
import 'package:edna/status/system_map_page.dart' show SystemMapPage;
import 'package:edna/status/missions_page.dart' show MissionsPage;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/system_map/system_body.dart' show EdsmStatus;
import 'package:edna/system_map/system_map_service.dart' show SystemMapService;
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import '../mock_preferences.dart';

/// Renders pages of E.D.N.A. during a made-up game session on the screens of
/// a desktop, a phone and a tablet, and writes them to
/// `website/screenshots/` - for the web page of the app and to compose
/// pictures of a cockpit with several devices.
///
/// The session is `testdata/demo_session.log`: a journal as the game writes
/// it, of an invented commander. Its times are moved so that it ends now. It
/// is replayed into the state of the app here: nothing goes to EDSM, EDDN,
/// Inara or any other service. What EDSM would add - the systems around the
/// player - is made up here as well, see [_OfflineEdsm].
///
/// Like `portrait_preview_test.dart` this is a scratch harness, skipped by
/// default (see `dart_test.yaml`). Run it with
/// `flutter test --run-skipped --update-goldens --enable-impeller
/// --enable-flutter-gpu test/ui/screenshots_test.dart`; without Flutter GPU
/// the galaxy map has no 3D view.

/// A device: its screen in logical pixels and how many physical pixels it has
/// per logical one.
typedef _Device = ({String name, Size size, double ratio});

const List<_Device> _devices = [
  (name: 'desktop', size: Size(1920, 1080), ratio: 1),
  (name: 'phone_portrait', size: Size(390, 844), ratio: 3),
  (name: 'phone_landscape', size: Size(844, 390), ratio: 3),
  (name: 'tablet_portrait', size: Size(820, 1180), ratio: 2),
  (name: 'tablet_landscape', size: Size(1180, 820), ratio: 2),
];

/// The pages shown, by their id in the navigation; the website shows them in
/// this order (website/script.js).
final Map<String, Widget Function()> _pages = {
  'missions': () => const MissionsPage(),
  'cargo': () => const CargoPage(),
  // EDSM and Inara are not asked about the commanders who wrote: the page
  // as it is when they know none of them.
  'comms': () => ChatPage(
    directory: CommanderDirectory(
      data: RemoteData(
        persist: false,
        direct: (_, _) async => throw StateError('offline'),
      ),
    ),
  ),
  'system_map': () => const SystemMapPage(),
  'galaxy_map': () => const GalaxyMapPage(),
  // The logos come from the groups' websites, which the test does not ask:
  // the page as it is without them, not as if the websites were down.
  'emergency': () => EmergencyPage(logoFor: (_) => null),
};

/// The status file at the end of the session: in supercruise in Diso, on
/// the way to Shinrarta Dezhra.
final Status _status = Status.fromServer(
  online: true,
  // In the main ship, shields up, supercruise.
  flags: 0x01000000 | 0x10 | 0x08,
  flags2: 0,
  guiFocus: 0,
  extra: const {
    'Pips': [4, 6, 2],
    'FireGroup': 1,
    'Fuel': {'FuelMain': 26.4, 'FuelReservoir': 0.58},
    'Cargo': 24,
    'LegalState': 'Clean',
    'Balance': 48112608,
    'Destination': {'System': 3932277478122, 'Body': 0, 'Name': 'Zaonce'},
  },
);

/// EDSM as the screenshots need it, without asking it: the bodies of a
/// system are those of the journal, the systems nearby are made up.
class _OfflineEdsm extends EdsmApi {
  @override
  Future<EdsmBodies> bodies(final String systemName) async =>
      const EdsmBodies(EdsmStatus.ok);

  @override
  Future<List<GalaxySystem>> nearby(
    final String systemName, {
    final int radius = 100,
    final int limit = 400,
  }) async => _nearby;

  @override
  Future<List<EdsmStation>?> marketStations(final String systemName) async =>
      const [];
}

/// Made-up systems around Diso, named like those of the catalogues.
final List<GalaxySystem> _nearby = () {
  final random = Random(7);
  const catalogues = ['HIP', 'LHS', 'LTT', 'Ross', 'Wolf', 'BD+', 'LP', 'GJ'];
  return [
    for (var i = 0; i < 70; i++)
      () {
        final r = 8 + random.nextDouble() * 90;
        final a = random.nextDouble() * 2 * pi;
        return GalaxySystem(
          name:
              '${catalogues[random.nextInt(catalogues.length)]} '
              '${100 + random.nextInt(9800)}',
          x: 72.16 + r * cos(a),
          y: 48.75 + (random.nextDouble() - 0.5) * 40,
          z: 70.75 + r * sin(a),
        );
      }(),
  ];
}();

/// Systems the commander visited before the session.
const List<GalaxySystem> _visited = [
  GalaxySystem(name: 'Sol', x: 0, y: 0, z: 0, visits: 14),
  GalaxySystem(
    name: 'Shinrarta Dezhra',
    x: 55.72,
    y: 17.59,
    z: 27.16,
    visits: 9,
  ),
  GalaxySystem(name: 'Lave', x: 75.75, y: 48.75, z: 70.75, visits: 31),
  GalaxySystem(name: 'Leesti', x: 72.75, y: 48.75, z: 68.25, visits: 22),
  GalaxySystem(name: 'Diso', x: 72.16, y: 48.75, z: 70.75, visits: 18),
  GalaxySystem(name: 'Riedquat', x: 68.06, y: 48.75, z: 69.75, visits: 4),
  GalaxySystem(name: 'Achenar', x: 67.5, y: -119.47, z: 24.84, visits: 2),
  GalaxySystem(name: 'Alioth', x: -33.66, y: 72.47, z: -20.66, visits: 3),
];

class _OfflineVisits extends VisitedSystems {
  @override
  Future<int> importJournals(
    final Directory directory, {
    final JournalState? Function()? live,
    final void Function(JournalImport progress)? progress,
    final void Function(JournalByteProgress progress)? onBytes,
    final bool all = false,
  }) async => 0;

  @override
  Future<List<GalaxySystem>> all({final String? commander}) async => _visited;
}

/// Takes every action, as a connected server would.
class _Transport implements ActionTransport {
  @override
  bool get isConnected => true;
  @override
  Listenable? get changes => null;
  @override
  Future<void> send(final GameAction action) async {}
}

class _Replay extends PlayerJournalEventRecordSource {
  _Replay(this.records);

  final List<PlayerJournalEventRecord> records;
  final _controller = StreamController<PlayerJournalEventRecord>.broadcast();

  @override
  Stream<PlayerJournalEventRecord> stream() => _controller.stream;

  void play() => records.forEach(_controller.add);
}

/// The events of the demo session, moved in time so that it ends a minute ago.
List<PlayerJournalEventRecord> _session() {
  final lines = File(
    'test/ui/testdata/demo_session.log',
  ).readAsLinesSync().where((final l) => l.trim().isNotEmpty);
  final json = [
    for (final line in lines) jsonDecode(line) as Map<String, dynamic>,
  ];
  final last = DateTime.parse(json.last['timestamp'] as String);
  final shift =
      DateTime.now().toUtc().difference(last) - const Duration(minutes: 1);
  return [
    for (final event in json)
      PlayerJournalEventRecord.fromJson(
        jsonDecode(
              jsonEncode({
                ...event,
                'timestamp': DateTime.parse(
                  event['timestamp'] as String,
                ).add(shift).toIso8601String(),
                // Missions expire as long after the end as they did then.
                if (event['Expiry'] case final String expiry)
                  'Expiry': DateTime.parse(
                    expiry,
                  ).add(shift).toUtc().toIso8601String(),
              }),
            )
            as Map<String, dynamic>,
      ),
  ];
}

final _fontPath =
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';

Future<void> _loadFonts() async {
  Future<ByteData> read(final String file) async =>
      (await File(file).readAsBytes()).buffer.asByteData();
  final roboto = FontLoader('Roboto');
  for (final file in [
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
    'Roboto-Light.ttf',
  ]) {
    roboto.addFont(read('$_fontPath/$file'));
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(read('$_fontPath/MaterialIcons-Regular.otf'));
  await icons.load();
  for (final (family, files) in const [
    ('Aldrich', ['Aldrich-Regular.ttf']),
    ('Sintony', ['Sintony-Regular.ttf', 'Sintony-Bold.ttf']),
    ('ShareTechMono', ['ShareTechMono-Regular.ttf']),
  ]) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(read('assets/fonts/$file'));
    }
    await loader.load();
  }
  final icarus = FontLoader('IcarusTerminal')
    ..addFont(read('assets/fonts/IcarusTerminal.ttf'));
  await icarus.load();
  final edna = FontLoader('EdnaIcons')
    ..addFont(read('assets/fonts/EdnaIcons.ttf'));
  await edna.load();
}

/// The app as `EdnaApp` lays it out, on [page].
Widget _app(final String page) {
  final location = PlayerJournal().status.location;
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    theme: EdnaTheme.darkTheme,
    darkTheme: EdnaTheme.darkTheme,
    themeMode: ThemeMode.dark,
    builder: (context, child) =>
        EdnaTheme.backdrop(child ?? const SizedBox.shrink()),
    home: AdaptiveShell(
      pageKey: page,
      title: EdnaAppBarTitle(page: page),
      actions: [
        IconButton(
          icon: const Icon(Icons.info_outline),
          tooltip: tr('Info'),
          onPressed: () {},
        ),
        IconButton(
          icon: const Icon(Icons.settings_outlined),
          tooltip: tr('Preferences'),
          onPressed: () {},
        ),
      ],
      body: _pages[page]!(),
      bottomNavigationBar: subNavigationBar(
        currentPage: page,
        location: location,
        onPage: (_) {},
      ),
      navigation: EdnaSectionNavigation(
        currentPage: page,
        location: location,
        header: const EdnaDrawerHeader(),
        onSection: (_) {},
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => PlayerJournal());

  setUp(() async {
    mockPreferences(<String, Object>{
      'app.mode': 'server',
      'app.theme': 'dark',
      'navigation.activity': 'exploration',
    });
    await EdnaAppSettings().initialize();
  });

  for (final device in _devices) {
    for (final page in _pages.keys) {
      testWidgets('${device.name} $page', (final tester) async {
        await tester.runAsync(_loadFonts);
        tester.view
          ..physicalSize = device.size * device.ratio
          ..devicePixelRatio = device.ratio;
        addTearDown(tester.view.reset);

        final session = SessionStorage();
        final replay = _Replay(_session());
        session.listenTo(replay);
        final edsm = _OfflineEdsm();
        final systemMap = SystemMapService(api: edsm)..start(session);
        final galaxy = GalaxyService(api: edsm, visited: _OfflineVisits())
          ..start(session);
        final cargo = CargoService(api: edsm)..start(session);
        addTearDown(() {
          systemMap.stop();
          galaxy.stop();
          cargo.stop();
        });
        EdnaActions().configure(EdnaAppMode.client, transport: _Transport());
        PlayerJournal().followServer(
          GameStateMessage(
            loading: false,
            running: true,
            status: _status,
            journal: const {},
          ),
        );
        replay.play();
        // The replay settles after a second without events.
        await tester.pump(const Duration(seconds: 2));

        await tester.pumpWidget(_app(page));
        // Not pumpAndSettle: some pages keep scheduling frames. The
        // hologram reveal of the page takes a moment.
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        // The logo in the navigation is read from the assets, outside of the
        // fake time of the test.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pump();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            '../../website/screenshots/${device.name}/${page == 'system_map' ? 'survey' : page}.png',
          ),
        );
        await tester.pumpWidget(const SizedBox.shrink());
        session.clear();
      });
    }
  }
}
