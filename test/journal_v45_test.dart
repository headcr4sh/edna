import 'package:edna/frontier/capi_model.dart';
import 'package:edna/player_journal/journal_format.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/ship/module_names.dart';
import 'package:flutter_test/flutter_test.dart';

// Game 4.5 "Law & Disorder" (December 2026): no new journal manual; the
// changes as EDCD's EDDI, FDevIDs and EDMC found them.
void main() {
  test('journals of game 4.5 are supported', () {
    expect(journalFormatOf('4.5.0.0'), JournalFormat.supported);
  });

  test('a Loadout without Hot, of the new Copperhead, parses', () {
    final r = PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-12-10T12:00:00Z',
      'event': 'Loadout',
      'Ship': 'mediumsmuggler01',
      'ShipID': 12,
      'Modules': [
        {
          'Slot': 'Armour',
          'Item': 'mediumsmuggler01_armour_grade1',
          'On': true,
          'Priority': 1,
        },
        {
          'Slot': 'TinyHardpoint1',
          'Item': 'hpt_scanjammer',
          'On': true,
          'Priority': 0,
        },
      ],
    });
    expect(r, isA<PlayerJournalLoadoutEventRecord>());
    final loadout = r as PlayerJournalLoadoutEventRecord;
    expect(loadout.hot, isNull);
    expect(shipTypeName(loadout.ship!), 'Copperhead');
    expect(moduleName('hpt_scanjammer'), contains('Scanner Scrambler'));
  });
}
