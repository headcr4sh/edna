import 'package:edna/player_journal/journal_format.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    currentJournalFormat = JournalFormat.unknown;
    currentJournalGameVersion = null;
    PlayerJournalEventRecord.resetReports();
  });

  test('the game version of the Fileheader tells the format', () {
    // As in real journals.
    expect(journalFormatOf('4.4.2.1'), JournalFormat.supported);
    expect(journalFormatOf('4.3.0.1'), JournalFormat.supported);
    expect(journalFormatOf('4.0.0.1904'), JournalFormat.supported);
    expect(journalFormatOf('3.8.0.404'), JournalFormat.outdated);
    expect(journalFormatOf('2.4'), JournalFormat.outdated);
    expect(journalFormatOf('4.5.0.0'), JournalFormat.supported);
    expect(journalFormatOf('4.6.0.0'), JournalFormat.newer);
    expect(journalFormatOf('5.0.0.0 (beta)'), JournalFormat.newer);
    expect(journalFormatOf(''), JournalFormat.unknown);
    expect(journalFormatOf(null), JournalFormat.unknown);
    expect(journalFormatNotice('4.4.2.1'), isNull);
    expect(journalFormatNotice('4.6.0.0'), contains('4.6.0.0'));
    expect(journalFormatNotice('3.8.0.404'), contains('older'));
  });

  test('a Fileheader of an odd shape still parses', () {
    final r = PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-12-08T12:00:00Z',
      'event': 'Fileheader',
      'part': 1,
      'gameversion': '9.0.0.0',
    });
    expect(r, isA<PlayerJournalFileheaderEventRecord>());
    expect((r as PlayerJournalFileheaderEventRecord).gameVersion, '9.0.0.0');
  });

  test('with an unknown format, parser warnings say problems are expected', () {
    final reports = <String>[];
    PlayerJournalEventRecord.reportProblem = reports.add;
    currentJournalFormat = JournalFormat.newer;
    currentJournalGameVersion = '4.6.0.0';
    // A known event in a shape E.D.N.A. cannot read.
    PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-12-08T12:00:00Z',
      'event': 'Music',
      'MusicTrack': {'changed': true},
    });
    expect(reports, hasLength(1));
    expect(reports.single, contains('expected'));
    expect(reports.single, contains('4.6.0.0'));
  });

  test('a Fileheader sets the format as it is parsed, told once', () {
    final reports = <String>[];
    PlayerJournalEventRecord.reportProblem = reports.add;
    for (var i = 0; i < 2; i++) {
      PlayerJournalEventRecord.fromJson({
        'timestamp': '2026-12-08T12:00:00Z',
        'event': 'Fileheader',
        'part': 1,
        'gameversion': '4.6.0.0',
        'build': 'r1 ',
      });
    }
    expect(currentJournalFormat, JournalFormat.newer);
    expect(currentJournalGameVersion, '4.6.0.0');
    expect(reports, hasLength(1));
    expect(reports.single, contains('newer than E.D.N.A. knows'));
    // Told once, not twice over.
    expect('expected'.allMatches(reports.single), hasLength(1));

    // The very next line, before anything took the header, knows it.
    PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-12-08T12:00:01Z',
      'event': 'Music',
      'MusicTrack': {'changed': true},
    });
    expect(reports, hasLength(2));
    expect(reports.last, contains('4.6.0.0, newer than E.D.N.A. knows'));

    // A supported journal: nothing is told, and the format is reset.
    PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-12-08T12:00:02Z',
      'event': 'Fileheader',
      'gameversion': '4.4.2.1',
    });
    expect(currentJournalFormat, JournalFormat.supported);
    expect(reports, hasLength(2));
  });
}
