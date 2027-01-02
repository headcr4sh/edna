import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:edna/app_mode.dart' show EdnaAppMode, currentPlatformIsDesktop;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/colonisation/construction_materials.dart';
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/debug/log_capture.dart'
    show installLogCapture, useLogDatabase;
import 'package:edna/debug/startup_log.dart' show StartupLog;
import 'package:edna/galaxy_map/bookmarks.dart' show BookmarkStore;
import 'package:edna/galaxy_map/journal_importer.dart'
    show loadJournalImporterVersion;
import 'package:edna/galaxy_map/visited_systems.dart' show VisitedSystems;
import 'package:edna/help/third_party.dart' show registerBundledLicenses;
import 'package:edna/network/response_cache.dart'
    show mobileCacheDirectory, mobileDataDirectory;
import 'package:edna/render/map_startup.dart';
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'package:edna/status/session_checkpoints.dart' show SessionCheckpoints;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/window/game_overlay.dart'
    show gameOverlayArgument, runGameOverlay;
import 'package:edna/window/window_state.dart' show desktopWindow;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show SystemChrome, SystemUiMode;
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart'
    show getApplicationCacheDirectory;
import 'package:sqflite/sqflite.dart' show getDatabasesPath;

import './app.dart' show EdnaApp;
import './app_blocked.dart' show EdnaBlockedApp;
import './init_nonweb.dart'
    if (dart.library.html) 'init_web.dart'
    show configureApp;
import './l10n/tr.dart' show TrLocale, tr;
import './navigation.dart' show pageArgument, requestDesktopPage;
import './network/client_versions.dart' show ClientVersions;
import './network/network.dart' show MdnsManager;
import './network/trust.dart' show EdnaTrust;
import './network/websocket_server.dart' show WebsocketServer;
import './startup_screen.dart' show EdnaStartingApp, StartupProgress;

Future<void> main(final List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && args.contains(gameOverlayArgument)) {
    runGameOverlay();
    return;
  }
  // Everything said while starting, as text, from the first line on: a start
  // which fails before the app shows anything can be looked into.
  final startupLog = StartupLog.begin(args);
  // From the start: everything said and every error, see the debug page.
  installLogCapture();
  final progress = StartupProgress(logPath: startupLog?.file.path);
  try {
    // Restoring the window opens the preferences. Check compatibility before
    // that, before touching the keyring, and before starting any services.
    if (currentPlatformIsDesktop()) {
      await progress.run(
        tr('Checking the galaxy database'),
        VisitedSystems.checkSchemaAtStartup,
      );
    }
    await desktopWindow.restore();
    runApp(EdnaStartingApp(progress: progress));
    final app = await _start(args, progress);
    runApp(EdnaStartingApp(progress: progress, app: app));
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => startupLog?.end('Started: the first frame is drawn.'),
    );
  } on Object catch (error, stack) {
    progress.fail(error, stack);
    runApp(EdnaStartingApp(progress: progress));
  }
}

/// Starts what the app needs, step by step, see [StartupProgress.run], and
/// returns the app to show.
Future<Widget> _start(
  final List<String> args,
  final StartupProgress progress,
) async {
  // `edna --page <id>`: the page to start on. Once running, the runner sends
  // it over `edna/window` instead, see `EdnaApp`.
  final page = pageArgument(args);
  if (page != null) requestDesktopPage(page);
  // Who this instance is has to be known before any server or client starts.
  await progress.run(
    tr('Reading the identity of this device'),
    () => EdnaTrust().initialize(),
  );
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    // Where the SQLite caches of a client live.
    mobileDataDirectory = await getDatabasesPath();
    // Where what can be fetched again lives; the system may empty it.
    mobileCacheDirectory = (await getApplicationCacheDirectory()).path;
  }
  // The size the player allows the log is known before it is opened: a
  // smaller default would cut down a larger log.
  final settings = await progress.run(
    tr('Loading the preferences'),
    () => EdnaAppSettings().initialize(),
  );
  prepareMaps(settings.orreryAA);
  TrLocale.language = settings.locale?.languageCode;
  final local = !kIsWeb && settings.mode == EdnaAppMode.server;
  if (local) {
    HudColors().scheme = settings.hudScheme;
  } else {
    HudColors().applyJson(settings.rememberedHud);
  }
  await progress.run(
    tr('Opening the log'),
    () => useLogDatabase(maxBytes: settings.logMaxBytes),
  );
  // Before anything talks to anybody: whether this version may run at all.
  final versions = ClientVersions.instance;
  await progress.run(
    tr('Checking whether this version may run'),
    versions.check,
  );
  // Switched off while running: the services of this instance stop too.
  versions.blocked.addListener(() {
    if (!versions.blocked.value) return;
    runApp(const EdnaBlockedApp());
    unawaited(WebsocketServer().stop());
    unawaited(MdnsManager.instance.stop());
  });
  versions.watch();
  if (versions.blocked.value) return const EdnaBlockedApp();
  await progress.run(tr('Preparing the pages'), () async {
    app.log(
      'Performing platform-specific pre-launch configuration',
      name: 'main',
    );
    configureApp();
    // Phones and tablets: hide status and navigation bars. Swiping from the
    // screen edge reveals them temporarily.
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    await initializeDateFormatting();
    await ConstructionMaterials.load();
    registerBundledLicenses();
  });
  // What the session keeps in `galaxy.db`, used where the journal is read.
  SessionStorage().hostilePart
    ..openCommanders = VisitedSystems.instance.commanders
    ..commanderChanges = VisitedSystems.instance.commanderChanges;
  // Populate the local survey and visit store before any page asks for it.
  // GalaxyService will pick up new lines written during this import.
  if (local) {
    // Every journal is read again once by a new version of the importer,
    // see assets/journal-importer.json.
    final importer = await loadJournalImporterVersion();
    VisitedSystems.instance.importerVersion = importer;
    // Bookmarks of before they kept the name of their system find it here.
    BookmarkStore.instance.systemName = (address) async =>
        (await VisitedSystems.instance.position(int.parse(address)))?.name;
    final directory = PlayerJournal.localJournalPath();
    if (directory != null) {
      // The session reads the rest, and hands it to the import.
      final begin = await SessionCheckpoints.instance.load(directory);
      await progress.run(
        tr('Importing journals'),
        () => VisitedSystems.importAtStartup(
          directory,
          onBytes: progress.journalProgress,
          importerVersion: importer,
          until: begin,
        ),
      );
    }
  }
  if (versions.blocked.value) return const EdnaBlockedApp();
  app.log('Starting E.D.N.A. app', name: 'main');
  return EdnaApp();
}
