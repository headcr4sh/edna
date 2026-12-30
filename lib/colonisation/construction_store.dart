import 'dart:convert';

import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/colonisation/colony_plan.dart';
import 'package:edna/colonisation/facility_data.dart';
import 'package:edna/colonisation/plan_store.dart';
import 'package:edna/galaxy_map/journal_writer.dart';
import 'package:edna/system_map/station_store.dart';
import 'package:edna/system_map/system_station.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show DatabaseExecutor;

/// Per-commander construction depots and shared, market-identified stations.
abstract final class ConstructionStore {
  // A claim can precede the first visit and the catalogue entry. Keep this
  // sparse relation independent of the lifetime of the construction ship.
  static Future<void> create(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS colony(
    system_address INTEGER PRIMARY KEY,
    commander_id INTEGER NOT NULL REFERENCES commander(id))''');
    await db.execute(
      'CREATE TABLE IF NOT EXISTS galaxy_colonisation ('
      'commander_id INTEGER PRIMARY KEY REFERENCES commander(id), snapshot TEXT NOT NULL)',
    );
    await db.execute('''CREATE TABLE IF NOT EXISTS construction_site(
      commander_id INTEGER NOT NULL REFERENCES commander(id),
      market_id INTEGER NOT NULL, priority INTEGER NOT NULL,
      system_address INTEGER, name TEXT, completed INTEGER NOT NULL,
      primary_ship INTEGER NOT NULL, planned_type TEXT, subtype TEXT, layout TEXT,
      parent_id INTEGER, depot TEXT NOT NULL,
      PRIMARY KEY(commander_id, market_id)) WITHOUT ROWID''');
    await db.execute('''CREATE TABLE IF NOT EXISTS station_details(
      market_id INTEGER PRIMARY KEY, system_address INTEGER NOT NULL,
      planned_type TEXT, subtype TEXT, layout TEXT,
      primary_port INTEGER NOT NULL DEFAULT 0,
      link_receiver INTEGER NOT NULL DEFAULT 0)''');
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS one_primary_port '
      'ON station_details(system_address) WHERE primary_port=1',
    );
  }

  /// Backfill existing depots from the quantities already stored locally.
  static Future<void> identifySites(DatabaseExecutor db) async {
    for (final row in await db.query(
      'construction_site',
      where: 'subtype IS NULL',
    )) {
      final site = ConstructionDepot.tryFromJson(depotData(row));
      if (site == null) continue;
      final identified = site.identify();
      if (identical(site, identified)) continue;
      await db.update(
        'construction_site',
        {
          'planned_type': identified.plan.type,
          'subtype': identified.plan.subtype,
          'layout': identified.plan.layout,
        },
        where: 'commander_id=? AND market_id=?',
        whereArgs: [row['commander_id'], site.marketId],
      );
    }
  }

  static void setClaim(
    JournalWriter txn,
    int commander,
    ColonyClaimChange change,
  ) {
    txn.execute(
      change.claimed
          ? 'INSERT INTO colony(system_address, commander_id) VALUES (?, ?) '
                'ON CONFLICT(system_address) DO UPDATE SET commander_id=excluded.commander_id'
          : 'DELETE FROM colony WHERE system_address=? AND commander_id=?',
      [change.address, commander],
    );
  }

  static Future<Map<String, ({int id, ColonisationTracker tracker})>> load(
    DatabaseExecutor db, [
    String? fid,
  ]) async {
    final rows = await db.rawQuery(
      'SELECT c.id, c.fid, g.snapshot FROM galaxy_colonisation g JOIN commander c ON c.id=g.commander_id WHERE (? IS NULL OR c.fid=?)',
      [fid, fid],
    );
    final result = <String, ({int id, ColonisationTracker tracker})>{};
    for (final row in rows) {
      final id = row['id'] as int;
      final data =
          jsonDecode(row['snapshot'] as String) as Map<String, dynamic>;
      final sites = await db.rawQuery(
        'SELECT * FROM construction_site WHERE commander_id=? ORDER BY priority',
        [id],
      );
      data['depots'] = sites.map(depotData).toList();
      result[row['fid'] as String] = (
        id: id,
        tracker: ColonisationTracker()..restore(data),
      );
    }
    return result;
  }

  static Map<String, dynamic> depotData(Map<String, Object?> s) => {
    ...jsonDecode(s['depot'] as String) as Map<String, dynamic>,
    'marketId': s['market_id'],
    'systemAddress': s['system_address'],
    'station': s['name'],
    'complete': s['completed'] == 1,
    'primaryPort': s['primary_ship'] == 1,
    'plan': {
      'type': s['planned_type'],
      'subtype': s['subtype'],
      'layout': s['layout'],
      'parentId': s['parent_id'],
    },
  };

  static void write(
    void Function(String, List<Object?>) execute,
    int commander,
    ColonisationTracker tracker,
  ) {
    final header = tracker.snapshot(includeDepots: false);
    execute(
      'INSERT OR REPLACE INTO galaxy_colonisation (commander_id,snapshot) VALUES (?,?)',
      [commander, jsonEncode(header)],
    );
    execute('DELETE FROM construction_site WHERE commander_id=?', [commander]);
    final ineligible = [
      ...tracker.state.removed.keys,
      for (final site in tracker.state.depots)
        if (site.failed || site.primaryPort) site.marketId,
    ];
    if (ineligible.isNotEmpty) {
      execute(
        'DELETE FROM planned_demolition WHERE commander_id=? '
        'AND market_id IN (SELECT value FROM json_each(?))',
        [commander, jsonEncode(ineligible)],
      );
    }
    for (final (i, s) in tracker.state.depots.indexed) {
      final payload = s.toJson()
        ..removeWhere(
          (key, _) => const {
            'marketId',
            'systemAddress',
            'station',
            'primaryPort',
            'complete',
            'plan',
          }.contains(key),
        );
      execute(
        '''INSERT INTO construction_site
        (commander_id,market_id,priority,system_address,name,completed,primary_ship,planned_type,subtype,layout,parent_id,depot)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?)''',
        [
          commander,
          s.marketId,
          i,
          s.systemAddress,
          s.station,
          s.complete ? 1 : 0,
          s.primaryPort ? 1 : 0,
          s.plan.type,
          s.plan.subtype,
          s.plan.layout,
          s.plan.parentId,
          jsonEncode(payload),
        ],
      );
    }
  }

  static Future<void> reconcile(
    JournalWriter txn,
    StationObservations observations,
    Map<String, ColonisationTracker> trackers,
    Set<String> changed,
    Set<int> changedScans,
  ) async {
    await _realisePlans(txn, observations, trackers, changed, changedScans);
    for (final visit in observations.encounters) {
      final tracker = trackers[visit.fid];
      if (tracker == null) continue;
      final eligible = tracker.state.depots
          .where(
            (site) =>
                site.complete &&
                site.systemAddress == visit.address &&
                !visit.at.isBefore(site.updated) &&
                (site.primaryPort
                    ? visit.docked
                    : site.siteName?.toLowerCase() == visit.name.toLowerCase()),
          )
          .toList();
      if (eligible.isEmpty) continue;
      final stations = (await txn.query(StationStore.catalogue, [
        visit.address,
      ])).map(SystemStation.fromJson).toList();
      final station = stations
          .where((s) => s.marketId == visit.market)
          .firstOrNull;
      if (station == null) continue;
      final named = eligible.where((s) => !s.primaryPort).toList();
      final ships = eligible.where((s) => s.primaryPort).toList();
      ConstructionDepot? site;
      if (named.length == 1 &&
          stations
                  .where(
                    (s) => s.name.toLowerCase() == visit.name.toLowerCase(),
                  )
                  .length <=
              1) {
        site = named.single;
      } else if (named.isEmpty &&
          ships.length == 1 &&
          station.port &&
          (station.primaryPort || stations.where((s) => s.port).length == 1)) {
        site = ships.single;
      }
      if (site == null) continue;
      if (site.primaryPort && !await _canPromote(txn, visit.address, station)) {
        continue;
      }
      _save(
        txn,
        visit.address,
        station,
        stations,
        _inherit(station, site.plan),
        station.primaryPort || site.primaryPort,
      );
      _transfer(txn, tracker, visit.fid, site, station);
      changed.add(visit.fid);
      changedScans.add(visit.address);
      await txn.flush();
    }
  }

  // Only the current owner's plan can block a primary designation. An old
  // owner's private plans may still exist after the claim changed hands.
  static Future<bool> _canPromote(
    JournalWriter txn,
    int address,
    SystemStation station,
  ) async =>
      station.primaryPort ||
      (await txn.query(
        'SELECT 1 FROM planned_demolition JOIN colony USING (commander_id,system_address) '
        'WHERE system_address=? AND market_id=?',
        [address, station.marketId],
      )).isEmpty;

  // The station replacing a depot has its own market ID.
  static void _transfer(
    JournalWriter txn,
    ColonisationTracker tracker,
    String fid,
    ConstructionDepot depot,
    SystemStation station,
  ) {
    if (station.primaryPort || depot.primaryPort) {
      txn.execute('DELETE FROM planned_demolition WHERE market_id=?', [
        depot.marketId,
      ]);
    } else {
      txn.execute(
        'UPDATE OR REPLACE planned_demolition SET market_id=? '
        'WHERE commander_id=(SELECT id FROM commander WHERE fid=?) '
        'AND system_address=? AND market_id=?',
        [station.marketId, fid, depot.systemAddress, depot.marketId],
      );
    }
    tracker.transferred(depot.marketId);
  }

  // Match against the state after the journal batch, not individual historical
  // names encountered in a replay. Only a commander's own depots inherit data.
  static Future<void> _realisePlans(
    JournalWriter txn,
    StationObservations observations,
    Map<String, ColonisationTracker> trackers,
    Set<String> changed,
    Set<int> changedScans,
  ) async {
    final addresses = {
      for (final visit in observations.encounters) visit.address,
      for (final fid in changed)
        for (final site in trackers[fid]!.state.depots) ?site.systemAddress,
    };
    if (addresses.isEmpty) return;
    final plans = await PlanStore.inSystems(txn, addresses);
    final catalogues = <int, List<SystemStation>>{};
    for (final row in plans) {
      final address = row['system_address'] as int;
      final fid = row['fid'] as String;
      final tracker = changed.contains(fid) ? trackers[fid] : null;
      if (tracker == null && !changedScans.contains(address)) continue;
      final plan = PlannedFacility.fromJson(row);
      final key = plan.name.toLowerCase();
      final matches = tracker?.state.depots.where(
        (site) =>
            !site.failed &&
            site.systemAddress == address &&
            (site.siteName?.toLowerCase() == key ||
                plan.primary && site.primaryPort),
      );
      if (matches != null && matches.length > 1) continue;
      final site = matches?.firstOrNull;
      if (site != null) {
        if (site.surface != plan.surface ||
            !tracker!.edit(site.marketId, _fillGaps(site.plan, plan.plan))) {
          continue;
        }
        if (plan.paused) tracker.setEnabled(site.marketId, false);
      } else {
        // A commander can first encounter the finished facility, especially
        // a non-dockable installation. It never had a depot in this journal.
        if (!changedScans.contains(address)) continue;
        final stations = catalogues[address] ??=
            (await txn.query(StationStore.catalogue, [address]))
                .map(
                  (s) => SystemStation.fromJson({
                    ...s,
                    'name': PlanStore.stationName(s),
                  }),
                )
                .toList();
        final station = stations.where((s) => s.name == key).singleOrNull;
        if (station == null) continue;
        // Without a current claim there may be several commanders' plans.
        // Never pick one arbitrarily for a shared market.
        if (plans.any(
          (other) =>
              other['system_address'] == address &&
              other['fid'] != fid &&
              PlanStore.stationName(other) == key,
        )) {
          continue;
        }
        final knownLayer = station.surface || station.resolvedType != null;
        if (knownLayer && station.surface != plan.surface) {
          continue;
        }
        _save(
          txn,
          address,
          station,
          stations,
          _inherit(station, plan.plan),
          station.primaryPort,
        );
      }
      txn.execute('DELETE FROM planned_facility WHERE id=?', [plan.id]);
      changedScans.add(address);
    }
  }

  static FacilityData _inherit(SystemStation station, FacilityData plan) =>
      _fillGaps(
        FacilityData(
          type: station.resolvedType,
          subtype: station.subtype,
          layout: station.layout,
          parentId: station.parentId,
        ),
        plan,
      );

  // A station may have been classified more precisely than the project.
  // Never attach a layout belonging to a different type or subtype.
  static FacilityData _fillGaps(FacilityData station, FacilityData site) {
    final type = station.type ?? site.type;
    final compatible = facilityType(type) == facilityType(site.type);
    final subtype = station.subtype ?? (compatible ? site.subtype : null);
    return FacilityData(
      type: type,
      subtype: subtype,
      layout:
          station.layout ??
          (compatible && subtype == site.subtype ? site.layout : null),
      parentId: station.parentId ?? site.parentId,
    );
  }

  static void _save(
    JournalWriter txn,
    int address,
    SystemStation station,
    List<SystemStation> stations,
    FacilityData data,
    bool primary, {
    bool? linkReceiver,
  }) {
    final market = station.marketId;
    final receiver =
        !primary &&
        (linkReceiver ??
            (station.linkReceiver && station.parentId == data.parentId));
    if (primary || linkReceiver == true) {
      final tie = station.linkTie(stations, data.parentId, primary: primary);
      if (tie != null) {
        for (final rival in tie.rivals.where((s) => s.linkReceiver)) {
          txn.execute(
            'UPDATE station_details SET link_receiver=0 WHERE market_id=?',
            [rival.marketId],
          );
        }
      }
    }
    if (primary) {
      txn.execute('DELETE FROM planned_demolition WHERE market_id=?', [market]);
      txn.execute(
        'UPDATE planned_facility SET primary_port=0 WHERE system_address=? AND primary_port=1 '
        'AND commander_id=(SELECT commander_id FROM colony WHERE system_address=?)',
        [address, address],
      );
      txn.execute(
        'UPDATE station_details SET primary_port=0 WHERE system_address=? AND primary_port=1',
        [address],
      );
    }
    txn.execute(
      '''INSERT OR REPLACE INTO station_details
      (market_id,system_address,planned_type,subtype,layout,primary_port,link_receiver)
      VALUES (?,?,?,?,?,?,?)''',
      [
        market,
        address,
        data.type,
        data.subtype,
        data.layout,
        primary ? 1 : 0,
        receiver ? 1 : 0,
      ],
    );
    // The parent is one editable fact. Never leave a stale journal name
    // on a different body, or erase it when only the layout changed.
    txn.execute(
      'UPDATE station SET parent_body_id=?, parent_name=NULL, parent_source=NULL '
      'WHERE market_id=? AND parent_body_id IS NOT ?',
      [data.parentId, market, data.parentId],
    );
  }

  static Future<int?> editStation(
    JournalWriter txn,
    int market,
    Map<String, Object?> fields,
    String? fid,
    ColonisationTracker? tracker,
  ) async {
    final row = (await txn.query(
      'SELECT system_address FROM station WHERE market_id=?',
      [market],
    )).firstOrNull;
    if (row == null) return null;
    final address = row['system_address'] as int;
    final stations = (await txn.query(StationStore.catalogue, [
      address,
    ])).map(SystemStation.fromJson).toList();
    final stored = stations.where((s) => s.marketId == market).firstOrNull;
    if (stored == null) return null;
    final type = fields.containsKey('type')
        ? fields['type'] as String?
        : stored.resolvedType;
    final changed = facilityType(type) != facilityType(stored.resolvedType);
    if (changed && type != null && !facilityLayouts.containsKey(type)) {
      return null;
    }
    final station = changed
        ? SystemStation.fromJson({
            ...stored.toJson(),
            'station_type': type,
            'planned_type': type,
            'subtype': null,
            'layout': null,
            'link_receiver': 0,
            if (!canBePrimary(type)) 'primary_port': 0,
          })
        : stored;
    final primary = fields['primary'] as bool? ?? station.primaryPort;
    if (primary &&
        (!station.port || !await _canPromote(txn, address, station))) {
      return null;
    }
    var data = FacilityData(
      type: station.resolvedType,
      subtype: fields.containsKey('subtype')
          ? fields['subtype'] as String?
          : station.subtype,
      layout: fields.containsKey('layout')
          ? fields['layout'] as String?
          : station.layout,
      parentId: !fields.containsKey('parentId')
          ? station.parentId
          : fields['parentId'] as int?,
    );
    if (!data.valid) return null;
    final linkReceiver = fields['linkReceiver'] as bool?;
    if (linkReceiver == true) {
      final tie = station.linkTie(stations, data.parentId, primary: primary);
      if (tie == null || tie.automatic) return null;
    }
    if (primary && tracker != null && fid != null) {
      final ships = tracker.state.depots
          .where(
            (s) => s.complete && s.primaryPort && s.systemAddress == address,
          )
          .toList();
      if (ships.length == 1) {
        final ship = ships.single;
        data = _fillGaps(data, ship.plan);
        _transfer(txn, tracker, fid, ship, station);
      }
    }
    if (changed) {
      txn.execute('UPDATE station SET station_type=? WHERE market_id=?', [
        type,
        market,
      ]);
    }
    _save(
      txn,
      address,
      station,
      stations,
      data,
      primary,
      linkReceiver: linkReceiver,
    );
    return address;
  }
}
