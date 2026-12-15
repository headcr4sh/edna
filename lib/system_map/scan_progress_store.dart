import 'package:edna/codex/canonn_catalogue.dart';
import 'package:edna/exploration/bio_catalogue.dart';
import 'package:edna/system_map/scan_events.dart';
import 'package:edna/system_map/scan_rows.dart';
import 'package:edna/system_map/system_body.dart' show ringOwnerName;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show Batch, Database, DatabaseExecutor;

/// Journal observations shared by all local commanders and the progress each
/// commander made. All writes join the importer's body and cursor transaction.
final class ScanProgressStore {
  ScanProgressStore.batch(this._batch)
    : _scans = ScanRows(_batch, _insertScan, _updateScan);

  final Batch _batch;
  final ScanRows _scans;

  void flush() => _scans.flush();

  static const _insertScan = '''
    INSERT INTO commander_body
      (commander_id, system_address, body_id, scanned, scan_type,
       first_scanned_at, last_scanned_at, detailed,
       was_discovered, was_mapped, was_footfalled)
  ''';
  static const _updateScan = '''
    ON CONFLICT DO UPDATE SET
      scanned = 1,
      scan_type = coalesce(excluded.scan_type, scan_type),
      first_scanned_at = coalesce(first_scanned_at, excluded.first_scanned_at),
      last_scanned_at = coalesce(excluded.last_scanned_at, last_scanned_at),
      detailed = max(detailed, excluded.detailed),
      was_discovered = coalesce(was_discovered, excluded.was_discovered),
      was_mapped = CASE WHEN mapped = 1 THEN coalesce(was_mapped, excluded.was_mapped)
                        ELSE coalesce(excluded.was_mapped, was_mapped) END,
      was_footfalled = coalesce(was_footfalled, excluded.was_footfalled)
  ''';

  static Future<void> create(final Database db) async {
    await db.execute('''
      CREATE TABLE commander_system (
        commander_id INTEGER NOT NULL REFERENCES commander(id),
        system_address INTEGER NOT NULL,
        honked INTEGER NOT NULL DEFAULT 0, honked_at INTEGER,
        body_count INTEGER, non_body_count INTEGER, progress REAL,
        all_found INTEGER NOT NULL DEFAULT 0, all_found_at INTEGER, found_count INTEGER,
        discovery_bodies INTEGER, beacon_bodies INTEGER,
        PRIMARY KEY (commander_id, system_address)
      ) WITHOUT ROWID
    ''');
    await db.execute('''
      CREATE TABLE commander_body (
        commander_id INTEGER NOT NULL REFERENCES commander(id),
        system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        scanned INTEGER NOT NULL DEFAULT 0, scan_type TEXT,
        first_scanned_at INTEGER, last_scanned_at INTEGER,
        detailed INTEGER NOT NULL DEFAULT 0, mapped INTEGER NOT NULL DEFAULT 0,
        mapped_at INTEGER, probes_used INTEGER, efficiency_target INTEGER,
        was_discovered INTEGER, was_mapped INTEGER, was_footfalled INTEGER,
        PRIMARY KEY (commander_id, system_address, body_id),
        FOREIGN KEY (system_address, body_id) REFERENCES body(system_address, body_id)
      ) WITHOUT ROWID
    ''');
    await db.execute('''
      CREATE TABLE body_signal (
        system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        type TEXT NOT NULL COLLATE NOCASE, name TEXT, count INTEGER NOT NULL,
        dss INTEGER NOT NULL,
        PRIMARY KEY (system_address, body_id, type),
        FOREIGN KEY (system_address, body_id) REFERENCES body(system_address, body_id)
      ) WITHOUT ROWID
    ''');
    // Keep genus-only observations distinct from identified variants. There
    // can be several species of the same genus on one body (e.g. Brain Trees).
    await db.execute('''
      CREATE TABLE body_organism (
        id INTEGER PRIMARY KEY,
        system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        symbol TEXT NOT NULL COLLATE NOCASE,
        genus TEXT, genus_name TEXT, species TEXT, species_name TEXT,
        variant TEXT, variant_name TEXT, entry_id INTEGER,
        UNIQUE (system_address, body_id, symbol),
        FOREIGN KEY (system_address, body_id) REFERENCES body(system_address, body_id)
      )
    ''');
    await db.execute('''
      CREATE TABLE commander_organism (
        commander_id INTEGER NOT NULL REFERENCES commander(id),
        organism_id INTEGER NOT NULL REFERENCES body_organism(id),
        codex_scanned INTEGER NOT NULL DEFAULT 0, codex_at INTEGER, was_logged INTEGER,
        samples INTEGER NOT NULL DEFAULT 0, sampled_at INTEGER, analysed_at INTEGER,
        PRIMARY KEY (commander_id, organism_id)
      ) WITHOUT ROWID
    ''');
  }

  /// The corresponding body row (possibly a stub) must precede this entry.
  void add(
    final int address,
    final int? commanderId,
    final Map<String, dynamic> event,
  ) {
    final type = event['event'];
    final at = switch (event['timestamp']) {
      final String t => DateTime.tryParse(t)?.millisecondsSinceEpoch,
      _ => null,
    };
    final seconds = at == null ? null : at ~/ 1000;
    // DiscoveryScan reports newly discovered bodies in a single burst, even
    // on passive scans. Neither count is a personal FSS completion or honk.
    if (type == 'DiscoveryScan' || type == 'NavBeaconScan') {
      if (commanderId == null) return;
      final beacon = type == 'NavBeaconScan';
      final count = event[beacon ? 'NumBodies' : 'Bodies'];
      if (count is! int) return;
      final field = beacon ? 'beacon_bodies' : 'discovery_bodies';
      _batch.execute(
        '''
        INSERT INTO commander_system (commander_id, system_address, $field)
        VALUES (?, ?, ?)
        ON CONFLICT DO UPDATE SET $field = excluded.$field
      ''',
        [commanderId, address, count],
      );
      return;
    }
    if (type == 'FSSDiscoveryScan' || type == 'FSSAllBodiesFound') {
      if (commanderId == null) return;
      final honk = type == 'FSSDiscoveryScan';
      final found = !honk || event['Progress'] == 1;
      _batch.execute(
        '''
        INSERT INTO commander_system
          (commander_id, system_address, honked, honked_at, body_count,
           non_body_count, progress, all_found, all_found_at, found_count)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT DO UPDATE SET
          honked = max(honked, excluded.honked),
          honked_at = coalesce(excluded.honked_at, honked_at),
          body_count = coalesce(excluded.body_count, body_count),
          non_body_count = coalesce(excluded.non_body_count, non_body_count),
          progress = coalesce(excluded.progress, progress),
          all_found = max(all_found, excluded.all_found),
          all_found_at = coalesce(all_found_at, excluded.all_found_at),
          found_count = coalesce(excluded.found_count, found_count)
      ''',
        [
          commanderId,
          address,
          honk ? 1 : 0,
          honk ? seconds : null,
          _integer(event['BodyCount']),
          _integer(event['NonBodyCount']),
          event['Progress'] is num ? event['Progress'] : null,
          found ? 1 : 0,
          found ? seconds : null,
          _integer(event['Count']),
        ],
      );
      return;
    }
    final id = event[type == 'ScanOrganic' ? 'Body' : 'BodyID'];
    if (id is! int || id < 0) return;
    final name = _text(event['BodyName']);
    switch (type) {
      case 'Scan':
        if (commanderId == null || isBeaconScan(event)) {
          return;
        }
        // A subsequent auto-scan must not undo the detailed scan or rewrite
        // the first-discovery and first-mapping state after a successful DSS.
        _scans.add([
          commanderId,
          address,
          id,
          1,
          _text(event['ScanType']),
          seconds,
          seconds,
          event['ScanType'] == 'Detailed' ? 1 : 0,
          _bit(event['WasDiscovered']),
          _bit(event['WasMapped']),
          _bit(event['WasFootfalled']),
        ]);
      case 'FSSBodySignals' || 'SAASignalsFound':
        final dss = type == 'SAASignalsFound';
        if (event['Signals'] case final List<Object?> signals) {
          for (final signal in signals.whereType<Map<Object?, Object?>>()) {
            final key = _text(signal['Type']);
            final count = signal['Count'];
            if (key == null || count is! int || count < 0) continue;
            _batch.execute(
              '''
              INSERT INTO body_signal (system_address, body_id, type, name, count, dss)
              VALUES (?, ?, ?, ?, ?, ?)
              ON CONFLICT DO UPDATE SET
                name = coalesce(excluded.name, name), count = excluded.count,
                dss = max(dss, excluded.dss)
            ''',
              [
                address,
                id,
                key,
                _text(signal['Type_Localised']),
                count,
                dss ? 1 : 0,
              ],
            );
          }
        }
        if (event['Genuses'] case final List<Object?> genuses) {
          for (final g in genuses.whereType<Map<Object?, Object?>>()) {
            final genus = _text(g['Genus']);
            if (genus == null) continue;
            _batch.execute(
              '''
              INSERT INTO body_organism
                (system_address, body_id, symbol, genus, genus_name)
              VALUES (?, ?, ?, ?, ?)
              ON CONFLICT DO UPDATE SET
                genus_name = coalesce(excluded.genus_name, genus_name)
            ''',
              [address, id, genus, genus, _text(g['Genus_Localised'])],
            );
          }
        }
        if (commanderId != null && dss && ringOwnerName(name) != null) {
          _mapped(commanderId, address, id, seconds, event);
        }
      case 'SAAScanComplete':
        if (commanderId != null) {
          _mapped(commanderId, address, id, seconds, event);
        }
      case 'ScanOrganic' || 'CodexEntry':
        _organism(_batch, commanderId, address, id, seconds, event);
    }
  }

  void _mapped(
    final int commanderId,
    final int address,
    final int id,
    final int? seconds,
    final Map<String, dynamic> event,
  ) {
    // Mappings and scans change the same row. Apply them in journal order.
    flush();
    _batch.execute(
      '''
      INSERT INTO commander_body
        (commander_id, system_address, body_id, mapped, mapped_at, probes_used, efficiency_target)
      VALUES (?, ?, ?, 1, ?, ?, ?)
      ON CONFLICT DO UPDATE SET
        mapped = 1, mapped_at = coalesce(mapped_at, excluded.mapped_at),
        probes_used = coalesce(excluded.probes_used, probes_used),
        efficiency_target = coalesce(excluded.efficiency_target, efficiency_target)
    ''',
      [
        commanderId,
        address,
        id,
        seconds,
        _integer(event['ProbesUsed']),
        _integer(event['EfficiencyTarget']),
      ],
    );
  }

  static String? _text(final Object? value) =>
      value is String && value.isNotEmpty ? value : null;

  static int? _integer(final Object? value) => value is int ? value : null;

  static int? _bit(final Object? value) =>
      value is bool ? (value ? 1 : 0) : null;

  static void _organism(
    final Batch batch,
    final int? commanderId,
    final int address,
    final int id,
    final int? seconds,
    final Map<String, dynamic> event,
  ) {
    final codex = event['event'] == 'CodexEntry';
    final entryId = _integer(event['EntryID']);
    final entry = canonnCodex[entryId];
    // Geological features are also confirmed through the Codex. Skip unrelated
    // Codex notices (stars, ships, etc.). A new organism may predate the catalogue.
    if (codex &&
        entry != null &&
        entry.category != 'Geology' &&
        !isSurfaceLife(entry)) {
      return;
    }
    final genus = _text(event['Genus']);
    final species = _text(event['Species']);
    final variant = _text(event[codex ? 'Name' : 'Variant']);
    final symbol = variant ?? species ?? genus ?? entry?.symbol;
    if (symbol == null) return;
    batch.execute(
      '''
      INSERT INTO body_organism
        (system_address, body_id, symbol, genus, genus_name, species, species_name,
         variant, variant_name, entry_id)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT DO UPDATE SET
        genus = coalesce(excluded.genus, genus),
        genus_name = coalesce(excluded.genus_name, genus_name),
        species = coalesce(excluded.species, species),
        species_name = coalesce(excluded.species_name, species_name),
        variant = coalesce(excluded.variant, variant),
        variant_name = coalesce(excluded.variant_name, variant_name),
        entry_id = coalesce(excluded.entry_id, entry_id)
    ''',
      [
        address,
        id,
        symbol,
        genus,
        _text(event['Genus_Localised']),
        species,
        _text(event['Species_Localised']),
        variant,
        _text(event[codex ? 'Name_Localised' : 'Variant_Localised']),
        entryId,
      ],
    );
    if (commanderId == null) return;
    final samples = switch (event['ScanType']) {
      'Log' => 1,
      'Sample' => 2,
      'Analyse' => 3,
      _ => 0,
    };
    batch.execute(
      '''
      INSERT INTO commander_organism
        (commander_id, organism_id, codex_scanned, codex_at, was_logged, samples, sampled_at, analysed_at)
      SELECT ?, id, ?, ?, ?, ?, ?, ? FROM body_organism
      WHERE system_address = ? AND body_id = ? AND symbol = ?
      ON CONFLICT DO UPDATE SET
        codex_scanned = max(codex_scanned, excluded.codex_scanned),
        codex_at = coalesce(codex_at, excluded.codex_at),
        was_logged = coalesce(max(was_logged, excluded.was_logged), was_logged, excluded.was_logged),
        samples = max(samples, excluded.samples),
        sampled_at = coalesce(excluded.sampled_at, sampled_at),
        analysed_at = coalesce(analysed_at, excluded.analysed_at)
    ''',
      [
        commanderId,
        codex ? 1 : 0,
        codex ? seconds : null,
        _bit(event['WasLogged']),
        samples,
        samples > 0 ? seconds : null,
        samples == 3 ? seconds : null,
        address,
        id,
        symbol,
      ],
    );
  }

  /// Materialise the stored facts in survey order. An interrupted sample is
  /// evidence of an identification, not an active sample on the next visit.
  static Future<List<Map<String, dynamic>>> read(
    final DatabaseExecutor db,
    final int address,
    final int? commanderId,
  ) async {
    final result = <Map<String, dynamic>>[];
    if (commanderId != null) {
      final args = [commanderId, address];
      final systems = await db.rawQuery('''
        SELECT * FROM commander_system WHERE commander_id = ? AND system_address = ?
      ''', args);
      for (final s in systems) {
        if (s['honked'] == 1) {
          result.add({
            'event': 'FSSDiscoveryScan',
            'SystemAddress': address,
            'BodyCount': ?s['body_count'],
            'NonBodyCount': ?s['non_body_count'],
            'Progress': ?s['progress'],
          });
        }
        if (s['all_found'] == 1) {
          result.add({
            'event': 'FSSAllBodiesFound',
            'SystemAddress': address,
            'Count': ?(s['found_count'] ?? s['body_count']),
          });
        }
      }
      final progress = await db.rawQuery('''
        SELECT c.*, b.name FROM commander_body c JOIN body b USING (system_address, body_id)
        WHERE c.commander_id = ? AND c.system_address = ?
        ORDER BY c.body_id
      ''', args);
      for (final p in progress) {
        result.add({
          'event': 'BodyProgress',
          'SystemAddress': address,
          'BodyID': p['body_id'],
          'BodyName': ?p['name'],
          'Scanned': p['scanned'] == 1,
          'ScanType': ?p['scan_type'],
          'Detailed': p['detailed'] == 1,
          'Mapped': p['mapped'] == 1,
          'ProbesUsed': ?p['probes_used'],
          'EfficiencyTarget': ?p['efficiency_target'],
          if (p['was_discovered'] != null)
            'WasDiscovered': p['was_discovered'] == 1,
          if (p['was_mapped'] != null) 'WasMapped': p['was_mapped'] == 1,
          if (p['was_footfalled'] != null)
            'WasFootfalled': p['was_footfalled'] == 1,
        });
      }
    }

    final signals = await db.rawQuery(
      '''
      SELECT s.*, b.name AS body_name FROM body_signal s JOIN body b USING (system_address, body_id)
      WHERE s.system_address = ? ORDER BY s.body_id, s.type
    ''',
      [address],
    );
    final organisms = await db.rawQuery(
      '''
      SELECT o.*, b.name AS body_name, c.codex_scanned, c.was_logged, c.samples
      FROM body_organism o JOIN body b USING (system_address, body_id)
      LEFT JOIN commander_organism c ON c.organism_id = o.id AND c.commander_id = ?
      WHERE o.system_address = ? ORDER BY o.body_id, o.id
    ''',
      [commanderId, address],
    );
    final byBody = <int, Map<String, dynamic>>{};
    Map<String, dynamic> observation(final Map<String, Object?> row) =>
        byBody.putIfAbsent(
          row['body_id'] as int,
          () => {
            'event': 'FSSBodySignals',
            'SystemAddress': address,
            'BodyID': row['body_id'],
            'BodyName': ?row['body_name'],
            'Signals': <Map<String, Object?>>[],
            'Genuses': <Map<String, Object?>>[],
          },
        );
    for (final s in signals) {
      final map = observation(s);
      if (s['dss'] == 1) map['event'] = 'SAASignalsFound';
      (map['Signals'] as List<Map<String, Object?>>).add({
        'Type': s['type'],
        'Type_Localised': ?s['name'],
        'Count': s['count'],
      });
    }
    for (final o in organisms) {
      if (o['genus'] == null || o['genus'] != o['symbol']) continue;
      final map = observation(o);
      map['event'] = 'SAASignalsFound';
      (map['Genuses'] as List<Map<String, Object?>>).add({
        'Genus': o['genus'],
        'Genus_Localised': ?o['genus_name'],
      });
    }
    result.addAll(byBody.values);
    for (final o in organisms) {
      final entry =
          canonnCodex[o['entry_id']] ?? bioCodexEntry(o['symbol'] as String);
      final genus =
          o['genus'] ??
          (entry != null && isSurfaceLife(entry) ? bioGenusOf(entry) : null);
      if (genus != null && (o['symbol'] != genus || o['samples'] != null)) {
        result.add({
          'event': 'ScanOrganic',
          'SystemAddress': address,
          'Body': o['body_id'],
          'ScanType': o['samples'] == 3 ? 'Analyse' : 'Identified',
          'Genus': genus,
          'Genus_Localised': ?o['genus_name'],
          'Species': ?o['species'],
          'Species_Localised': ?o['species_name'],
          'Variant': ?(o['variant'] ?? entry?.symbol),
          'Variant_Localised': ?(o['variant_name'] ?? entry?.name),
          if (o['was_logged'] != null) 'WasLogged': o['was_logged'] == 1,
        });
      }
      if (entry?.category == 'Geology' || o['codex_scanned'] == 1) {
        result.add({
          'event': 'CodexEntry',
          'SystemAddress': address,
          'BodyID': o['body_id'],
          'EntryID': ?o['entry_id'],
          'Name': o['symbol'],
          'Name_Localised': ?o['variant_name'],
        });
      }
    }
    return result;
  }
}
