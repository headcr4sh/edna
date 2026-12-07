import 'package:edna/player_journal/player_journal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Status exposes the flags of journal version 33-38', () {
    final s = Status(
      timestamp: DateTime.now(),
      event: 'Status',
      flags: 0x00080000 | 0x40000000,
      flags2: 0x00080000 | 0x00000800,
    );
    expect(s.lowFuel, isTrue);
    expect(s.inHyperspace, isTrue);
    expect(s.fsdHyperdriveCharging, isTrue);
    expect(s.veryHot, isTrue);
    expect(s.veryCold, isFalse);
    expect(s.beingInterdicted, isFalse);
  });

  test('Statistics: passengers by kind', () {
    final r = PlayerJournalStatisticsEventRecord(
      timestamp: DateTime.now(),
      passengers: {
        'Passengers_Missions_Bulk': 9,
        'Passengers_Missions_Tourist_vip_delivered': 3,
        'Passengers_Missions_Tourist_bulk_ejected': 1,
        'Passengers_Missions_Refugee_bulk_delivered': 4,
      },
    );
    final kinds = r.passengersByKind;
    expect(kinds.keys, unorderedEquals(['Tourist', 'Refugee']));
    expect(kinds['Tourist']!.vipDelivered, 3);
    expect(kinds['Tourist']!.ejected, 1);
    expect(kinds['Refugee']!.delivered, 4);
  });
}
