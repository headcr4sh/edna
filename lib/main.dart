import 'package:edna/help/third_party.dart' show registerBundledLicenses;
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:edna/network/response_cache.dart' show mobileDataDirectory;
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart' show getDatabasesPath;
import 'package:flutter/services.dart' show SystemChrome, SystemUiMode;

import 'dart:developer' as dev;

import './init_nonweb.dart'
    if (dart.library.html) 'init_web.dart'
    show configureApp;
import './app.dart' show EdnaApp;
import './network/trust.dart' show EdnaTrust;

Future<void> main(final List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  // Who this instance is has to be known before any server or client starts.
  await EdnaTrust().initialize();
  dev.log(
    'Performing platform-specific pre-launch configuration',
    name: 'main',
  );
  configureApp();
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    // Where the SQLite caches of a client live.
    mobileDataDirectory = await getDatabasesPath();
  }
  // Phones and tablets: hide status and navigation bars. Swiping from the
  // screen edge reveals them temporarily.
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }
  dev.log('Starting E.D.N.A. app', name: 'main');
  await initializeDateFormatting();
  registerBundledLicenses();
  runApp(EdnaApp());
}
