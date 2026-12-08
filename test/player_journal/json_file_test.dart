import 'dart:io';

import 'package:edna/player_journal/json_file.dart';
import 'package:edna/player_journal/status.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> until(final bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue);
}

String status(final int flags) =>
    '{"timestamp":"${DateTime.now().toUtc().toIso8601String()}",'
    '"event":"Status","Flags":$flags}';

void main() {
  late Directory dir;
  late File file;
  late JsonFile<Status> json;
  late int notified;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('edna_json_file');
    file = File('${dir.path}/Status.json')..writeAsStringSync(status(0x100));
    json = JsonFile(file: file, decoder: Status.fromJson);
    notified = 0;
    json.addListener(() => notified++);
    await until(() => json.model != null);
    notified = 0;
  });

  tearDown(() {
    json.close();
    dir.deleteSync(recursive: true);
  });

  test('a file read mid-write keeps the last status', () async {
    expect(json.model!.lightsOn, isTrue);
    // The game truncates the file before it writes the new status.
    file.writeAsStringSync('');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(json.model!.lightsOn, isTrue);
    expect(json.model!.online, isTrue);
    file.writeAsStringSync('{"timestamp":"2026-12-08T12:00:00Z","Fla');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(json.model!.lightsOn, isTrue);
    expect(notified, 0, reason: 'nothing changed for the listeners');

    file.writeAsStringSync(status(0));
    await until(() => json.model!.lightsOn == false);
    expect(notified, 1);
  });

  test('a half written file is read again', () async {
    file.writeAsStringSync('{"timestamp":');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    // Completed without the watcher telling - the retry finds it.
    file.writeAsStringSync(status(0));
    await until(() => json.model!.lightsOn == false);
  });

  test('a deleted file is no status', () async {
    file.deleteSync();
    await until(() => json.model == null);
  });
}
