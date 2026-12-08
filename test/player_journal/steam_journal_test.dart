import 'dart:io';

import 'package:edna/player_journal/steam_journal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory home;
  setUp(() => home = Directory.systemTemp.createTempSync('edna-steam-'));
  tearDown(() => home.deleteSync(recursive: true));

  String steam() => p.join(home.path, '.local', 'share', 'Steam');

  void write(final String file, final String text) => File(file)
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  String vdf(final String games) =>
      '''
"libraryfolders"
{
	"0"
	{
		"path"		"${steam()}"
		"label"		""
		"apps"
		{
			"228980"		"123"
		}
	}
	"1"
	{
		"path"		"$games"
		// a comment
		"apps"
		{
			"359320"		"40000000"
		}
	}
}
''';

  test('parses the VDF of current Steam', () {
    final libraries = librariesOf(vdf('/mnt/games/Steam'));
    expect(libraries.map((l) => l.path), ['/mnt/games/Steam', steam()]);
    expect(libraries.first.hasElite, isTrue);
  });

  test('parses the old format and escapes', () {
    final libraries = librariesOf(r'''
"LibraryFolders"
{
	"TimeNextStatsReport"		"1"
	"1"		"/mnt/My \"Games\""
}
''');
    expect(libraries.single.path, '/mnt/My "Games"');
    expect(parseVdf('"a" {'), isNull);
  });

  test('finds the journal in the library the game is installed in', () {
    final games = p.join(home.path, 'games');
    write(p.join(steam(), 'steamapps', 'libraryfolders.vdf'), vdf(games));
    expect(findSteamJournal(home.path)!.path, journalInLibrary(games));
    // Once the game left a journal somewhere, that one wins.
    Directory(journalInLibrary(steam())).createSync(recursive: true);
    expect(findSteamJournal(home.path)!.path, journalInLibrary(steam()));
  });

  test('finds Flatpak Steam and app manifests', () {
    final flatpak = p.join(
      home.path,
      '.var',
      'app',
      'com.valvesoftware.Steam',
      '.local',
      'share',
      'Steam',
    );
    write(
      p.join(flatpak, 'steamapps', 'libraryfolders.vdf'),
      '"libraryfolders" { "0" { "path" "$flatpak" } }',
    );
    write(p.join(flatpak, 'steamapps', 'appmanifest_359320.acf'), '');
    expect(findSteamJournal(home.path)!.path, journalInLibrary(flatpak));
  });

  test('nothing without Steam or without the game', () {
    expect(findSteamJournal(home.path), isNull);
    write(
      p.join(steam(), 'steamapps', 'libraryfolders.vdf'),
      '"libraryfolders" { "0" { "path" "${steam()}" } }',
    );
    expect(findSteamJournal(home.path), isNull);
    write(p.join(steam(), 'steamapps', 'libraryfolders.vdf'), 'garbage {{');
    expect(findSteamJournal(home.path), isNull);
  });
}
