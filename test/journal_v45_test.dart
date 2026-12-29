import 'package:edna/crime/crime_tracker.dart';
import 'package:edna/feed/feed_text.dart';
import 'package:edna/feed/feed_tracker.dart';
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

  // CommitCrime has Jurisdictions in place of Faction, Fine and Bounty; the
  // new CrimeConfirm and CrimeBountyPayoff. Their shapes as d47, EDNexus and
  // ed-journal-tool found them in journals of 4.5.
  final piracy = <String, dynamic>{
    'timestamp': '2026-12-10T02:11:07Z',
    'event': 'CommitCrime',
    'CrimeType': 'piracy',
    'Victim': 'Someone',
    'Jurisdictions': [
      {
        'Type': 'Faction',
        'Name': 'HIP 12837 Crimson Creative Serv',
        'FactionID': 36029357268896099,
        'Bounty': 20000,
        'Confirmed': false,
        'Hostile': false,
      },
      {
        'Type': 'Power',
        'Name': 'Denton Patreus',
        'PowerID': 200050,
        'Bounty': 5000,
        'Confirmed': true,
        'Hostile': true,
      },
    ],
  };

  test('a CommitCrime with Jurisdictions parses', () {
    final r =
        PlayerJournalEventRecord.fromJson(piracy)
            as PlayerJournalCommitCrimeEventRecord;
    expect(r.bounty, isNull);
    expect(r.jurisdictions.map((j) => j.name), [
      'HIP 12837 Crimson Creative Serv',
      'Denton Patreus',
    ]);
    final power = r.jurisdictions.last;
    expect(power.type, 'Power');
    expect(power.powerId, 200050);
    expect(power.bounty, 5000);
    expect(power.confirmed, isTrue);
    expect(power.hostile, isTrue);
    expect(r.jurisdictions.first.factionId, 36029357268896099);
    expect(journalEventDefinition('CrimeConfirm'), isNotNull);
    expect(journalEventDefinition('CrimeBountyPayoff'), isNotNull);
    expect(journalEventDefinition('Surrender'), isNotNull);
  });

  test('crimes are owed once confirmed and settled by CrimeBountyPayoff', () {
    final t = CrimeTracker()..apply(piracy);
    // Only the confirmed one is owed; both are listed.
    expect(t.sheet.bountiesOnYou, {'Denton Patreus': 5000});
    final crime = t.sheet.crimes.single;
    expect(crime.jurisdictions.first.confirmed, isFalse);
    expect(crime.jurisdictions.last.power, isTrue);
    expect(
      Crime.tryFromJson(crime.toJson())!.jurisdictions.map((j) => j.toJson()),
      crime.jurisdictions.map((j) => j.toJson()),
    );

    t.apply({
      'timestamp': '2026-12-10T02:15:00Z',
      'event': 'CrimeConfirm',
      'Jurisdictions': [
        {
          'Type': 'Faction',
          'Name': 'HIP 12837 Crimson Creative Serv',
          'FactionID': 36029357268896099,
          'ConfirmedBounty': 20000,
          'ConfirmedFine': 1000,
        },
      ],
    });
    expect(t.sheet.bountiesOnYou, {
      'Denton Patreus': 5000,
      'HIP 12837 Crimson Creative Serv': 20000,
    });
    expect(t.sheet.fines, {'HIP 12837 Crimson Creative Serv': 1000});

    t.apply({
      'timestamp': '2026-12-10T02:20:00Z',
      'event': 'CrimeBountyPayoff',
      'WasGlobalPayoff': 0,
      'Jurisdictions': [
        {
          'Type': 'Faction',
          'Name': 'HIP 12837 Crimson Creative Serv',
          'FactionID': 36029357268896099,
          'CrimeTier': 2,
          'Bounty': 20000,
          'Fine': 1000,
        },
      ],
    });
    expect(t.sheet.bountiesOnYou, {'Denton Patreus': 5000});
    expect(t.sheet.fines, isEmpty);

    t.apply({
      'timestamp': '2026-12-10T02:30:00Z',
      'event': 'CrimeBountyPayoff',
      'WasGlobalPayoff': 1,
      'Jurisdictions': [],
    });
    expect(t.sheet.bountiesOnYou, isEmpty);
  });

  test('a crime of 4.5 shows its bounty in the feed', () {
    final t = FeedTracker();
    expect(t.apply(piracy), isTrue);
    expect(feedText(t.entries.last), contains('25,000'));
  });

  test('a crime saved before 4.5 was supported still loads', () {
    final c = Crime.tryFromJson({
      'at': '2026-11-01T12:00:00Z',
      'type': 'assault',
      'faction': 'Sirius Corp',
      'bounty': 400,
    })!;
    expect(c.jurisdictions.single.name, 'Sirius Corp');
    expect(c.jurisdictions.single.bounty, 400);
  });
}
