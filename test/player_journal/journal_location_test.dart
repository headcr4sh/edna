import 'dart:io';

import 'package:edna/app_settings.dart';
import 'package:edna/input/input_bindings_file.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';

Future<void> until(final bool Function() done) async {
  for (var i = 0; i < 150 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue);
}

/// A user directory as the game lays it out, below [root].
Directory userDir(final Directory root, final String name) {
  final user = Directory(path.join(root.path, name));
  Directory(
    path.join(
      user.path,
      'Saved Games',
      'Frontier Developments',
      'Elite Dangerous',
    ),
  ).createSync(recursive: true);
  Directory(
    path.join(
      user.path,
      'AppData',
      'Local',
      'Frontier Developments',
      'Elite Dangerous',
      'Options',
      'Bindings',
    ),
  ).createSync(recursive: true);
  return user;
}

String journalOf(final Directory user) => path.join(
  user.path,
  'Saved Games',
  'Frontier Developments',
  'Elite Dangerous',
);

String status(final int flags) =>
    '{"timestamp":"${DateTime.now().toUtc().toIso8601String()}",'
    '"event":"Status","Flags":$flags}';

void main() {
  late Directory root;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('edna_journal_location');
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await EdnaAppSettings().initialize();
  });

  tearDown(() {
    EdnaAppSettings().journalDirOverride = null;
    PlayerJournal().refreshLocation();
    root.deleteSync(recursive: true);
  });

  test('Status.json is read from the configured journal directory', () async {
    final a = journalOf(userDir(root, 'a'));
    final b = journalOf(userDir(root, 'b'));
    File(path.join(a, 'Status.json')).writeAsStringSync(status(0x100));
    File(path.join(b, 'Status.json')).writeAsStringSync(status(0));

    EdnaAppSettings().journalDirOverride = a;
    await until(() => PlayerJournal.journalDirectory()?.path == a);
    PlayerJournal().refreshLocation();
    expect(PlayerJournal().statusDirectory, Directory(a).absolute.path);
    await until(() => PlayerJournal().status.lightsOn);

    // Changed in the preferences: the status follows.
    EdnaAppSettings().journalDirOverride = b;
    await until(() => PlayerJournal.journalDirectory()?.path == b);
    PlayerJournal().refreshLocation();
    expect(PlayerJournal().statusDirectory, Directory(b).absolute.path);
    await until(
      () => PlayerJournal().status.online && !PlayerJournal().status.lightsOn,
    );
  });

  test('key bindings and HUD colours are found next to the journal', () {
    final user = userDir(root, 'proton');
    final options = optionsNextToJournal(Directory(journalOf(user)));
    expect(
      options,
      path.join(
        user.path,
        'AppData',
        'Local',
        'Frontier Developments',
        'Elite Dangerous',
        'Options',
      ),
    );
    // A journal directory of another shape - a copy, say - says nothing.
    expect(optionsNextToJournal(root), isNull);
  });

  test('the key bindings file follows the configured journal', () async {
    final user = userDir(root, 'custom');
    EdnaAppSettings().journalDirOverride = journalOf(user);
    await until(
      () => PlayerJournal.journalDirectory()?.path == journalOf(user),
    );
    expect(inputBindingsCustomFile().path, startsWith(user.path));
  });
}
