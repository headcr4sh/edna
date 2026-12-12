import 'dart:io' show Directory, File, FileMode;

import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:flutter_test/flutter_test.dart';

String _jump(final String time, final String system, final double x) =>
    '{"timestamp":"2026-12-01T$time","event":"FSDJump","StarSystem":"$system",'
    '"StarPos":[$x,0.0,0.0]}\n';

String _location(final String time, final String system, final double x) =>
    '{"timestamp":"2026-12-01T$time","event":"Location","StarSystem":"$system",'
    '"StarPos":[$x,0.0,0.0]}\n';

String _commander(final String time, final String fid) =>
    '{"timestamp":"2026-12-01T$time","event":"Commander","FID":"$fid",'
    '"Name":"Cmdr $fid"}\n';

void main() {
  late Directory dir;
  late Directory journal;
  late VisitedSystems visited;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna_visited');
    journal = Directory('${dir.path}/journal')..createSync();
    visited = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
  });
  tearDown(() async {
    await visited.close();
    dir.deleteSync(recursive: true);
  });

  File log(final String name) => File('${journal.path}/$name');

  test('every log file is read, each visit kept with its commander', () async {
    log('Journal.2026-11-30T100000.01.log').writeAsStringSync(
      _commander('10:00:00Z', 'F1') +
          _location('10:00:01Z', 'Sol', 0) +
          _jump('10:05:00Z', 'Alpha Centauri', 3) +
          // Logging in again where the player was is no visit.
          _location('10:06:00Z', 'Alpha Centauri', 3) +
          _jump('10:10:00Z', 'Sol', 0),
    );
    log('Journal.2026-12-01T100000.01.log').writeAsStringSync(
      _commander('11:00:00Z', 'F2') + _jump('11:05:00Z', 'Barnard\'s Star', 6),
    );
    final progress = <JournalImport>[];
    expect(await visited.importJournals(journal, progress: progress.add), 4);
    expect(progress.last, (done: 2, files: 2));

    final first = await visited.all(commander: 'F1');
    expect(first.map((s) => s.name), ['Sol', 'Alpha Centauri']);
    expect(first.first.visits, 2);
    expect((await visited.all(commander: 'F2')).single.name, "Barnard's Star");
    expect(await visited.all(), hasLength(3));
  });

  test('only what was written since is read again', () async {
    final file = log('Journal.2026-12-01T100000.01.log')
      ..writeAsStringSync(
        _commander('10:00:00Z', 'F1') + _jump('10:05:00Z', 'Sol', 0),
      );
    expect(await visited.importJournals(journal), 1);
    // The game writes on; its last line is not complete yet.
    file.writeAsStringSync(
      '${_jump('10:10:00Z', 'Lave', 75)}{"timestamp":"2026-12-01T10:1',
      mode: FileMode.append,
    );
    expect(await visited.importJournals(journal), 1);
    file.writeAsStringSync(
      '5:00Z","event":"FSDJump","StarSystem":"Diso","StarPos":[72,48,70]}\n',
      mode: FileMode.append,
    );
    // The commander of the file is remembered with how far it was read.
    expect(await visited.importJournals(journal), 1);
    expect((await visited.all(commander: 'F1')).map((s) => s.name), [
      'Diso',
      'Lave',
      'Sol',
    ]);

    // A new run reads nothing twice.
    await visited.close();
    expect(await visited.importJournals(journal), 0);
    expect(await visited.all(commander: 'F1'), hasLength(3));
  });

  test('a store which cannot be opened remembers nothing', () async {
    final broken = VisitedSystems(file: () => File(dir.path));
    expect(await broken.importJournals(journal), 0);
    expect(await broken.all(), isEmpty);
  });
}
