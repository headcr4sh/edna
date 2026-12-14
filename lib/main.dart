import 'dart:async' show unawaited;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/debug/log_capture.dart'
    show installLogCapture, useLogDatabase;
import 'package:edna/help/third_party.dart' show registerBundledLicenses;
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:edna/network/response_cache.dart' show mobileDataDirectory;
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart' show getDatabasesPath;
import 'package:flutter/services.dart' show SystemChrome, SystemUiMode;

import 'package:edna/debug/app_log.dart' as app;

import './init_nonweb.dart'
    if (dart.library.html) 'init_web.dart'
    show configureApp;
import './app.dart' show EdnaApp;
import './navigation.dart' show pageArgument, requestDesktopPage;
import './app_blocked.dart' show EdnaBlockedApp;
import './l10n/tr.dart' show TrLocale;
import './network/client_versions.dart' show ClientVersions;
import './network/network.dart' show MdnsManager;
import './network/trust.dart' show EdnaTrust;
import './network/websocket_server.dart' show WebsocketServer;

Future<void> main(final List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  // `edna --page <id>`: the page to start on. Once running, the runner sends
  // it over `edna/window` instead, see `EdnaApp`.
  final page = pageArgument(args);
  if (page != null) requestDesktopPage(page);
  // From the start: everything said and every error, see the debug page.
  installLogCapture();
  // Who this instance is has to be known before any server or client starts.
  await EdnaTrust().initialize();
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    // Where the SQLite caches of a client live.
    mobileDataDirectory = await getDatabasesPath();
  }
  // The size the player allows the log is known before it is opened: a
  // smaller default would cut down a larger log.
  final settings = await EdnaAppSettings().initialize();
  await useLogDatabase(maxBytes: settings.logMaxBytes);
  // Before anything talks to anybody: whether this version may run at all.
  final versions = ClientVersions.instance;
  await versions.check();
  // Switched off while running: the services of this instance stop too.
  versions.blocked.addListener(() {
    if (!versions.blocked.value) return;
    runApp(const EdnaBlockedApp());
    unawaited(WebsocketServer().stop());
    unawaited(MdnsManager.instance.stop());
  });
  versions.watch();
  if (versions.blocked.value) {
    TrLocale.language = settings.locale?.languageCode;
    runApp(const EdnaBlockedApp());
    return;
  }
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
  app.log('Starting E.D.N.A. app', name: 'main');
  await initializeDateFormatting();
  registerBundledLicenses();
  runApp(EdnaApp());
}
