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
import './network/trust.dart' show EdnaTrust;

Future<void> main(final List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  // From the start: everything said and every error, see the debug page.
  installLogCapture();
  // Who this instance is has to be known before any server or client starts.
  await EdnaTrust().initialize();
  app.log(
    'Performing platform-specific pre-launch configuration',
    name: 'main',
  );
  configureApp();
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    // Where the SQLite caches of a client live.
    mobileDataDirectory = await getDatabasesPath();
  }
  // The size the player allows the log is known before it is opened: a
  // smaller default would cut down a larger log.
  final settings = await EdnaAppSettings().initialize();
  await useLogDatabase(maxBytes: settings.logMaxBytes);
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
