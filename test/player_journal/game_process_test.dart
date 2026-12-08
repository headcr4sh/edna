import 'dart:io';

import 'package:edna/player_journal/game_process.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory proc;
  setUp(() => proc = Directory.systemTemp.createTempSync('edna-proc-'));
  tearDown(() => proc.deleteSync(recursive: true));

  void process(final String pid, final String cmdline) =>
      File('${proc.path}/$pid/cmdline')
        ..createSync(recursive: true)
        ..writeAsStringSync(cmdline);

  test('finds the game among the processes, also under Proton', () async {
    process('1', '/sbin/init\u0000');
    process('self', 'EliteDangerous64.exe');
    expect(await gameProcessIn(proc), isFalse, reason: 'not a pid');
    process(
      '4711',
      'Z:\\home\\cmdr\\.local\\share\\Steam\\steamapps\\common\\Elite '
          'Dangerous\\Products\\elite-dangerous-odyssey-64\\'
          'EliteDangerous64.exe\u0000',
    );
    expect(await gameProcessIn(proc), isTrue);
  });

  test('nothing to look at: unknown', () async {
    expect(await gameProcessIn(Directory('${proc.path}/missing')), isNull);
  });

  test('a Flatpak sandbox is recognised by its marker file', () {
    expect(inFlatpak('${proc.path}/.flatpak-info'), isFalse);
    File('${proc.path}/.flatpak-info').writeAsStringSync('[Application]\n');
    expect(inFlatpak('${proc.path}/.flatpak-info'), isTrue);
  });
}
