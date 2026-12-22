import 'dart:io' show File;

import 'package:edna/player_journal/player_journal.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

void main() {
  group('journalEventCatalogue', () {
    test('has no duplicate names', () {
      final names = journalEventCatalogue.map((e) => e.name).toList();
      final duplicates = [
        for (final name in names.toSet())
          if (names.where((n) => n == name).length > 1) name,
      ];
      expect(duplicates, isEmpty);
      expect(journalEventsByName, hasLength(names.length));
    });

    test('is about as complete as the journal documentation', () {
      expect(journalEventCatalogue.length, greaterThanOrEqualTo(270));
    });

    test('puts every event into a category, and every category is used', () {
      for (final definition in journalEventCatalogue) {
        expect(
          JournalEventCategory.values,
          contains(definition.category),
          reason: definition.name,
        );
        expect(definition.name, matches(RegExp(r'^[A-Za-z]+$')));
      }
      expect(
        journalEventCatalogue.map((e) => e.category).toSet(),
        JournalEventCategory.values.toSet(),
      );
    });

    test('knows the events every journal starts with', () {
      for (final name in [
        'Fileheader',
        'Commander',
        'LoadGame',
        'Rank',
        'Progress',
        'Reputation',
        'Statistics',
        'Shutdown',
        'Continued',
      ]) {
        expect(journalEventDefinition(name), isNotNull, reason: name);
      }
      expect(journalEventDefinition('NoSuchEvent'), isNull);
    });

    test('recognises the fieldless construction completion event', () {
      final record = PlayerJournalEventRecord.tryParse(
        '{"timestamp":"2026-12-22T13:27:32Z","event":"CompleteConstruction"}',
      );
      expect(record?.eventCategory, JournalEventCategory.colonisation);
    });

    test('names the companion file of each announcing event', () {
      final announced = {
        for (final e in journalEventCatalogue)
          if (e.companionFile != null) e.name: e.companionFile,
      };
      expect(announced, {
        'Cargo': CompanionFile.cargo,
        'Market': CompanionFile.market,
        'NavRoute': CompanionFile.navRoute,
        'ModuleInfo': CompanionFile.modulesInfo,
        'Outfitting': CompanionFile.outfitting,
        'Shipyard': CompanionFile.shipyard,
        'Backpack': CompanionFile.backpack,
        'ShipLocker': CompanionFile.shipLocker,
        'FCMaterials': CompanionFile.fcMaterials,
      });
      // Every companion file but the status is announced by an event.
      expect(
        CompanionFile.values.toSet().difference(announced.values.toSet()),
        {CompanionFile.status},
      );
    });

    test('knows every event of the test journals', () {
      final dir = path.join('test', 'player_journal', 'testdata');
      final events = <String>{};
      for (final file in [
        path.join(dir, 'journal01', 'Journal.210430110100.01.log'),
        path.join(
          dir,
          'events',
          'Dedicated',
          'Journal.2024-11-01T120000.01.log',
        ),
      ]) {
        for (final line in File(file).readAsLinesSync()) {
          final record = PlayerJournalEventRecord.tryParse(line);
          if (record != null) events.add(record.event);
        }
      }
      // The sample journal ends with a line the game cut short.
      events.remove('Shutdow');
      expect(events.where((e) => journalEventDefinition(e) == null), isEmpty);
    });
  });
}
