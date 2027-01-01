import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/carrier/carrier_orders.dart';
import 'package:edna/carrier/carrier_history.dart';
import 'package:edna/carrier/carrier_tracker.dart';
import 'package:edna/carrier/fleet_carrier_snapshot.dart';
import 'package:edna/codex/fdev_catalogue.dart' show fdevCommodities;
import 'package:edna/frontier/capi_model.dart' show CapiCarrier;
import 'package:edna/galaxy_map/journal_writer.dart';
import 'package:edna/player_state/state_table.dart';
import 'package:edna/player_state/state_table_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show DatabaseExecutor, Transaction;

DateTime? _date(Object? value) => value is int
    ? DateTime.fromMillisecondsSinceEpoch(value, isUtc: true)
    : null;

Map<String, Object?> _json(Object? value) =>
    value is String ? Map<String, Object?>.from(jsonDecode(value) as Map) : {};

/// One commander's projection, with the context needed to resume mid-file.
final class FleetCarrierJournal {
  FleetCarrierJournal([Map<String, Object?> json = const {}])
    : tracker = CarrierTracker.fromJournalState(json),
      sequence = json['sequence'] as int? ?? 0,
      revision = json['revision'] as int? ?? 0,
      historyRevision = json['historyRevision'] as int? ?? 0,
      emptyAfter = json['emptyAfter'] as int?,
      emptyAt = _date(json['emptyAt']),
      fuelAt = _date(json['fuelAt']),
      dynamicAt = _date(json['dynamicAt']);

  final CarrierTracker tracker;
  int sequence, revision;
  int historyRevision;
  int? emptyAfter;
  DateTime? emptyAt, fuelAt, dynamicAt;
  final moves = <(int, CarrierCargoMove)>[];
  final history = <(int, CarrierHistoryEvent)>[];
  final orders = <(int, DateTime, CarrierOrderChange)>[];
  final observations = <(int, DateTime, CarrierOrderChange)>[];
  final purchases = <int, DateTime>{};
  final retired = <int>{};

  void clearWritten() {
    moves.clear();
    history.clear();
    orders.clear();
    observations.clear();
    purchases.clear();
    retired.clear();
  }

  /// The player deleted their save: the carrier is gone with it.
  void startOver() {
    final market = tracker.state.id;
    final gone = {...retired, ?market};
    tracker.clear();
    clearWritten();
    retired.addAll(gone);
    emptyAfter = null;
    emptyAt = fuelAt = dynamicAt = null;
    revision++;
  }

  void _record(int market, CarrierHistoryEvent event) {
    history.add((market, event));
    historyRevision++;
  }

  void apply(Map<String, dynamic> event) {
    final old = tracker.state;
    final oldFuel = tracker.currentFuel;
    tracker.apply(event);
    final state = tracker.state;
    final id = state.id;
    final at = DateTime.tryParse('${event['timestamp']}');
    final purchased =
        event['event'] == 'CarrierBuy' &&
        (event['CarrierType'] == null ||
            event['CarrierType'] == 'FleetCarrier') &&
        id != null &&
        id == event['CarrierID'] &&
        at != null;
    final changedCarrier = id != old.id && id != null;
    if (changedCarrier || purchased) {
      fuelAt = dynamicAt = null;
      emptyAfter = purchased ? sequence : null;
      emptyAt = purchased ? at : null;
    }
    if (purchased) {
      purchases[id] = at;
      moves.removeWhere((entry) => entry.$2.marketId == id);
      history.removeWhere((entry) => entry.$1 == id);
      orders.removeWhere((entry) => entry.$1 == id);
      final previous = old.id;
      final expiry = old.decommission;
      if (previous != null &&
          previous != id &&
          expiry != null &&
          !expiry.isAfter(at)) {
        retired.add(previous);
        moves.removeWhere((entry) => entry.$2.marketId == previous);
        history.removeWhere((entry) => entry.$1 == previous);
        orders.removeWhere((entry) => entry.$1 == previous);
        observations.removeWhere((entry) => entry.$1 == previous);
      }
    }
    for (final move in tracker.lastMoves) {
      moves.add((++sequence, move));
    }
    if (at == null) return;
    if (id != null) {
      final order = CarrierOrderChange.fromEvent(event, id);
      if (order != null) {
        orders.add((id, at, order));
      }
      if (id == event['CarrierID'] &&
          (event['CarrierType'] == null ||
              event['CarrierType'] == 'FleetCarrier')) {
        final entry = CarrierHistoryEvent.fromOwnerEvent(event, at);
        if (entry != null) _record(id, entry);
        // A management reading establishes the baseline. Record changes to
        // known tariffs there, or rates first reported by a settings event.
        if (event['event'] == 'CarrierFinance' ||
            event['event'] == 'CarrierStats') {
          final previous = old.id == id
              ? old.serviceTariffs
              : const <String, int>{};
          for (final MapEntry(key: service, value: rate)
              in state.serviceTariffs.entries) {
            final before = previous[service];
            if (rate == before ||
                (before == null && event['event'] == 'CarrierStats')) {
              continue;
            }
            _record(
              id,
              CarrierHistoryEvent(
                at,
                CarrierHistoryKind.settings,
                action: 'tariff',
                subject: service,
                detail: before?.toString(),
                amount: rate,
              ),
            );
          }
        }
      }
    }
    final stats =
        event['event'] == 'CarrierStats' &&
        (event['CarrierType'] == null ||
            event['CarrierType'] == 'FleetCarrier') &&
        id != null &&
        id == event['CarrierID'];
    final space = event['SpaceUsage'];
    final absoluteCargo = stats && space is Map && space['Cargo'] is int;
    final fuelUpdate =
        oldFuel != tracker.currentFuel ||
        (stats && event['FuelLevel'] is num) ||
        (event['event'] == 'CarrierDepositFuel' &&
            (event['CarrierType'] == null ||
                event['CarrierType'] == 'FleetCarrier') &&
            id != null &&
            id == event['CarrierID'] &&
            event['Total'] is num);
    if (absoluteCargo && tracker.cargoTons == 0) {
      emptyAfter = sequence;
      emptyAt = at;
    }
    if (fuelUpdate) fuelAt = at;
    if (tracker.lastMoves.isNotEmpty ||
        absoluteCargo ||
        fuelUpdate ||
        changedCarrier ||
        state.spaceFree != old.spaceFree ||
        state.spaceReserved != old.spaceReserved ||
        state.spacePacks != old.spacePacks ||
        state.spaceServices != old.spaceServices ||
        purchased) {
      revision++;
      dynamicAt = at;
    } else if (old.blackMarketOpen != state.blackMarketOpen) {
      revision++;
    }
    final system = state.system;
    if (id != null && system != null) {
      if (state.jumpedAt != old.jumpedAt ||
          (old.jump != null &&
              state.jump == null &&
              old.jump!.system == state.system &&
              state.system != old.system)) {
        _record(
          id,
          CarrierHistoryEvent(at, CarrierHistoryKind.jump, subject: system),
        );
      }
    }
  }

  Map<String, Object?> toJson() => {
    ...tracker.toJournalState(),
    'sequence': sequence,
    'revision': revision,
    'historyRevision': historyRevision,
    'emptyAfter': ?emptyAfter,
    'emptyAt': ?emptyAt?.millisecondsSinceEpoch,
    'fuelAt': ?fuelAt?.millisecondsSinceEpoch,
    'dynamicAt': ?dynamicAt?.millisecondsSinceEpoch,
  };
}

/// Small tables sharing the primary journal cursor transaction in galaxy.db.
abstract final class FleetCarrierStore {
  /// What the journal tells: [FleetCarrierJournal.toJson].
  static const table = StateTable(
    'fleet_carrier',
    {
      'state.id': 'market INTEGER',
      'state.callsign': 'callsign TEXT',
      'state.name': 'name TEXT',
      'state.system': 'system TEXT',
      'state.orbitAddress': 'orbit_address TEXT',
      'state.orbitBody': 'orbit_body INTEGER',
      'state.tritium': 'tritium INTEGER',
      'state.range': 'jump_range REAL',
      'state.rangeMax': 'max_jump_range REAL',
      'state.docking': 'docking_access TEXT',
      'state.notorious': 'allow_notorious BOOLEAN',
      'state.balance': 'balance INTEGER',
      'state.reserve': 'reserve INTEGER',
      'state.available': 'available INTEGER',
      'state.space': 'space_total INTEGER',
      'state.free': 'space_free INTEGER',
      'state.spacePacks': 'space_packs INTEGER',
      'state.spaceReserved': 'space_reserved INTEGER',
      'state.spaceServices': 'space_services INTEGER',
      'state.decommission': 'decommission TEXT',
      'state.pending': 'pending_decommission BOOLEAN',
      'state.jump.system': 'jump_system TEXT',
      'state.jump.address': 'jump_address TEXT',
      'state.jump.body': 'jump_body TEXT',
      'state.jump.departure': 'jump_departure TEXT',
      'state.jumpedAt': 'jumped_at TEXT',
      'docked': 'docked_market INTEGER',
      'cargoTons': 'cargo_tons INTEGER',
      'statsAt': 'stats_at TEXT',
      'knownFuel': 'known_fuel INTEGER',
      'reservationUncertain': 'reservation_uncertain BOOLEAN',
      'marketObserved': 'market_observed BOOLEAN',
      'shipPacks.space': 'ship_pack_space INTEGER',
      'shipPacks.packs': 'ship_packs TEXT_LIST',
      'modulePacks.space': 'module_pack_space INTEGER',
      'modulePacks.packs': 'module_packs TEXT_LIST',
      'sequence': 'sequence INTEGER',
      'revision': 'revision INTEGER',
      'historyRevision': 'history_revision INTEGER',
      'emptyAfter': 'empty_after INTEGER',
      'emptyAt': 'empty_at INTEGER',
      'fuelAt': 'fuel_at INTEGER',
      'dynamicAt': 'dynamic_at INTEGER',
    },
    children: [
      StateTable(
        'fleet_carrier_tariff',
        {'#': 'service TEXT', '': 'rate INTEGER'},
        at: 'state.serviceTariffs',
        index: 'position',
      ),
      StateTable(
        'fleet_carrier_service',
        {
          'role': 'role TEXT',
          'on': 'activated BOOLEAN',
          'en': 'enabled BOOLEAN',
          'crew': 'crew_name TEXT',
        },
        at: 'state.services',
        index: 'position',
      ),
      StateTable(
        'fleet_carrier_purchase',
        {'#': 'commodity TEXT', '': 'quantity INTEGER'},
        at: 'purchaseQuantities',
        index: 'position',
      ),
    ],
  );

  /// Takes over what versions before 27 saved as JSON.
  static Future<void> takeSnapshots(DatabaseExecutor db) async {
    if (!await StateTableStore.has(db, 'fleet_carrier', 'journal')) return;
    final old = await db.query('fleet_carrier');
    await db.execute('DROP TABLE fleet_carrier');
    await StateTableStore.create(db, table);
    final batch = db.batch();
    for (final row in old) {
      StateTableStore.write(
        batch.execute,
        row['commander_id']! as String,
        table,
        _json(row['journal']),
      );
    }
    await batch.commit(noResult: true);
  }

  static Future<void> create(DatabaseExecutor db) async {
    await StateTableStore.create(db, table);
    await db.execute(
      'CREATE TABLE IF NOT EXISTS fleet_carrier_move (commander_id TEXT NOT NULL '
      'REFERENCES commander(fid), sequence INTEGER NOT NULL, market INTEGER NOT NULL, '
      'at INTEGER NOT NULL, symbol TEXT NOT NULL, tons INTEGER NOT NULL, space_tons INTEGER, '
      'PRIMARY KEY(commander_id, sequence)) WITHOUT ROWID',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS fleet_carrier_move_market ON fleet_carrier_move '
      '(commander_id, market, at)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS fleet_carrier_frontier (commander_id TEXT NOT NULL PRIMARY KEY '
      'REFERENCES commander(fid), market INTEGER NOT NULL, at INTEGER NOT NULL, '
      'snapshot TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS fleet_carrier_history (id INTEGER PRIMARY KEY, '
      'commander_id TEXT NOT NULL REFERENCES commander(fid), market INTEGER NOT NULL, '
      'at INTEGER NOT NULL, kind TEXT NOT NULL, action TEXT, subject TEXT, detail TEXT, amount INTEGER)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS fleet_carrier_history_date '
      'ON fleet_carrier_history (commander_id, market, at DESC, id DESC)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS fleet_carrier_order (id INTEGER PRIMARY KEY, '
      'commander_id TEXT NOT NULL REFERENCES commander(fid), market INTEGER NOT NULL, '
      'at INTEGER NOT NULL, $_change)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS fleet_carrier_order_item (order_id INTEGER '
      'NOT NULL REFERENCES fleet_carrier_order(id) ON DELETE CASCADE, '
      '$_item, PRIMARY KEY(order_id, position)) WITHOUT ROWID',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS fleet_carrier_order_market ON fleet_carrier_order '
      '(commander_id, market, id)',
    );
    // The game overwrites its companion files. Keep the decoded observations
    // so the matching journal entry can still use them during a later replay.
    await db.execute(
      'CREATE TABLE IF NOT EXISTS fleet_carrier_observation (market INTEGER NOT NULL, '
      'at INTEGER NOT NULL, $_change, '
      'PRIMARY KEY(market, at, board)) WITHOUT ROWID',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS fleet_carrier_observation_item ('
      'market INTEGER NOT NULL, at INTEGER NOT NULL, board TEXT NOT NULL, '
      '$_item, PRIMARY KEY(market, at, board, position), '
      'FOREIGN KEY(market, at, board) REFERENCES '
      'fleet_carrier_observation(market, at, board) ON DELETE CASCADE) '
      'WITHOUT ROWID',
    );
  }

  // A [CarrierOrderChange], and the orders it is about.
  static const _change = 'board TEXT NOT NULL, kind TEXT NOT NULL, symbol TEXT';
  static const _item =
      'position INTEGER NOT NULL, symbol TEXT NOT NULL, buy INTEGER NOT NULL, '
      'quantity INTEGER NOT NULL, price INTEGER, name TEXT';

  static List<Object?> _changeValues(CarrierOrderChange change) => [
    change.board.name,
    change.kind.name,
    change.symbol,
  ];

  static Iterable<List<Object?>> _itemValues(CarrierOrderChange change) => [
    for (final (i, order) in change.orders.indexed)
      [
        i,
        order.symbol,
        order.buy ? 1 : 0,
        order.quantity,
        order.price,
        order.name,
      ],
  ];

  static CarrierOrderChange _changeOf(
    Map<String, Object?> row,
    Iterable<Map<String, Object?>> items,
  ) => CarrierOrderChange(
    CarrierMarket.values.byName(row['board']! as String),
    CarrierOrderChangeKind.values.byName(row['kind']! as String),
    [
      for (final item in items)
        CarrierOrder(
          symbol: item['symbol']! as String,
          buy: item['buy'] == 1,
          quantity: item['quantity']! as int,
          price: item['price'] as int?,
          name: item['name'] as String?,
        ),
    ],
    symbol: row['symbol'] as String?,
  );

  /// Takes over the orders and observations which versions before 33 kept as
  /// JSON.
  static Future<void> takeJson(DatabaseExecutor db) async {
    if (!await StateTableStore.has(db, 'fleet_carrier_order', 'change')) {
      return;
    }
    const tables = ['fleet_carrier_order', 'fleet_carrier_observation'];
    await db.execute('DROP INDEX IF EXISTS fleet_carrier_order_market');
    for (final table in tables) {
      await db.execute('ALTER TABLE $table RENAME TO old_$table');
    }
    await create(db);
    for (final (table, keys, itemKeys) in const [
      ('fleet_carrier_order', 'id, commander_id, market, at', 'o.id'),
      ('fleet_carrier_observation', 'market, at', "o.market, o.at, o.board"),
    ]) {
      const valid = "json_extract(o.change, '\$.kind') IS NOT NULL";
      await db.execute(
        'INSERT INTO $table SELECT $keys, '
        "json_extract(o.change, '\$.board'), json_extract(o.change, '\$.kind'), "
        "json_extract(o.change, '\$.symbol') FROM old_$table o WHERE $valid",
      );
      await db.execute(
        "INSERT INTO ${table}_item SELECT $itemKeys, j.key, "
        "${[
          for (final f in const ['symbol', 'buy', 'quantity', 'price', 'name']) f == 'buy' ? "coalesce(json_extract(j.value, '\$.buy'), 0)" : "json_extract(j.value, '\$.$f')",
        ].join(', ')} "
        "FROM old_$table o, json_each(o.change, '\$.orders') j WHERE $valid",
      );
      await db.execute('DROP TABLE old_$table');
    }
  }

  static Future<Map<CarrierObservation, CarrierOrderChange>> observations(
    DatabaseExecutor db,
  ) async {
    final items = <(Object?, Object?, Object?), List<Map<String, Object?>>>{};
    for (final item in await db.query(
      'fleet_carrier_observation_item',
      orderBy: 'position',
    )) {
      (items[(item['market'], item['at'], item['board'])] ??= []).add(item);
    }
    return {
      for (final row in await db.query('fleet_carrier_observation'))
        (
          row['market'] as int,
          CarrierMarket.values.byName(row['board'] as String),
          _date(row['at'])!,
        ): _changeOf(
          row,
          items[(row['market'], row['at'], row['board'])] ?? const [],
        ),
    };
  }

  static Future<Map<String, FleetCarrierJournal>> load(
    DatabaseExecutor db,
  ) async => {
    for (final MapEntry(:key, :value) in (await StateTableStore.load(db, const [
      table,
    ])).entries)
      key: _decode(value),
  };

  static FleetCarrierJournal _decode(StateRows? rows) => FleetCarrierJournal(
    (table.decode(rows ?? const {}) as Map?)?.cast() ?? const {},
  );

  static void resetJournal(JournalWriter txn) {
    txn.execute('DELETE FROM fleet_carrier_move', []);
    txn.execute('DELETE FROM fleet_carrier_history', []);
    txn.execute('DELETE FROM fleet_carrier_order', []);
    StateTableStore.delete(txn.execute, table);
    txn.execute(
      "UPDATE fleet_carrier_frontier SET snapshot = json_remove(snapshot, "
      "'\$.callsign', '\$.name', '\$.reserved', '\$.dockingAccess', '\$.notoriousAccess', "
      "'\$.state', '\$.details.servicesCrew', '\$.details.finance.taxation', "
      "'\$.details.finance.service_taxation', '\$.details.finance.bankReservedBalance', "
      "'\$.details.finance.bankBalance')",
      [],
    );
  }

  static Future<List<({String fid, int market})>> purgeDecommissioned(
    JournalWriter txn, {
    String? fid,
  }) async {
    final expired = await txn.query(
      "SELECT f.commander_id, f.market FROM fleet_carrier f "
      "WHERE julianday(f.decommission) <= julianday(?) "
      "AND NOT EXISTS (SELECT 1 FROM journal_read WHERE full_read_started IS NOT NULL) "
      "AND (? IS NULL OR f.commander_id = ?)",
      [DateTime.now().toUtc().toIso8601String(), fid, fid],
    );
    for (final row in expired) {
      final commander = row['commander_id']! as String;
      _deleteCarrierData(txn, commander, row['market']);
      StateTableStore.delete(txn.execute, table, commander);
    }
    return [
      for (final row in expired)
        (fid: row['commander_id']! as String, market: row['market']! as int),
    ];
  }

  static void _deleteCarrierData(
    JournalWriter txn,
    Object? commander,
    Object? market,
  ) {
    for (final table in [
      'fleet_carrier_move',
      'fleet_carrier_history',
      'fleet_carrier_order',
      'fleet_carrier_frontier',
    ]) {
      txn.execute('DELETE FROM $table WHERE commander_id = ? AND market = ?', [
        commander,
        market,
      ]);
    }
    txn.execute('DELETE FROM fleet_carrier_observation WHERE market = ?', [
      market,
    ]);
  }

  static Future<Map<String, Object?>> readHistory(
    DatabaseExecutor db,
    String fid,
    int market,
    Map<String, Object?> filter,
  ) async {
    const pageSize = 50;
    final start = filter['start'];
    final end = filter['end'];
    final kind = filter['kind'];
    final anchor = filter['through'];
    final where =
        "FROM fleet_carrier_history h "
        "JOIN fleet_carrier f ON f.commander_id = h.commander_id "
        "WHERE h.commander_id = ? AND h.market = ? AND f.market = h.market "
        "AND (f.decommission IS NULL OR "
        "julianday(f.decommission) > julianday('now')) "
        "${start is int ? 'AND h.at >= ? ' : ''}"
        "${end is int ? 'AND h.at < ? ' : ''}"
        "${kind is String ? 'AND h.kind = ? ' : ''}";
    final args = [
      fid,
      market,
      if (start is int) start,
      if (end is int) end,
      if (kind is String) kind,
    ];
    // Keep page boundaries stable when new journal events arrive.
    final totals = await db.rawQuery(
      'SELECT COUNT(*) AS count, MAX(h.id) AS lastId $where'
      '${anchor is int ? 'AND h.id <= ?' : ''}',
      [...args, if (anchor is int) anchor],
    );
    final through = anchor is int
        ? anchor
        : totals.single['lastId'] as int? ?? 0;
    final count = totals.single['count'] as int;
    final pages = (count + pageSize - 1) ~/ pageSize;
    final requested = filter['page'];
    final page = (requested is int ? requested : 1).clamp(
      1,
      pages == 0 ? 1 : pages,
    );
    final rows = pages == 0
        ? const <Map<String, Object?>>[]
        : await db.rawQuery(
            'SELECT h.id, h.at, h.kind, h.action, h.subject, h.detail, h.amount '
            '${where}AND h.id <= ? ORDER BY h.at DESC, h.id DESC LIMIT ? OFFSET ?',
            [...args, through, pageSize, (page - 1) * pageSize],
          );
    return {'events': rows, 'page': page, 'pages': pages, 'through': through};
  }

  static void write(
    JournalWriter txn,
    String commander,
    FleetCarrierJournal journal,
  ) {
    for (final market in journal.retired) {
      _deleteCarrierData(txn, commander, market);
    }
    for (final MapEntry(key: market, value: at) in journal.purchases.entries) {
      for (final table in [
        'fleet_carrier_move',
        'fleet_carrier_history',
        'fleet_carrier_order',
      ]) {
        txn.execute(
          'DELETE FROM $table WHERE commander_id = ? AND market = ?',
          [commander, market],
        );
      }
      txn.execute(
        'DELETE FROM fleet_carrier_frontier WHERE commander_id = ? AND at <= ?',
        [commander, at.millisecondsSinceEpoch],
      );
    }
    StateTableStore.write(txn.execute, commander, table, journal.toJson());
    for (final (sequence, move) in journal.moves) {
      txn.execute(
        'INSERT INTO fleet_carrier_move VALUES (?, ?, ?, ?, ?, ?, ?)',
        [
          commander,
          sequence,
          move.marketId,
          move.at.millisecondsSinceEpoch,
          move.symbol,
          move.tons,
          move.spaceTons,
        ],
      );
    }
    for (final (market, event) in journal.history) {
      // CarrierLocation and CarrierJump can report the same arrival.
      final arrival =
          event.kind == CarrierHistoryKind.jump && event.action == null;
      final at = event.at.millisecondsSinceEpoch;
      final uniqueArrival = arrival
          ? ' WHERE NOT EXISTS (SELECT 1 FROM fleet_carrier_history '
                'WHERE commander_id = ? AND market = ? AND kind = ? AND action IS NULL '
                'AND subject = ? AND at BETWEEN ? AND ?)'
          : '';
      txn.execute(
        'INSERT INTO fleet_carrier_history '
        '(commander_id, market, at, kind, action, subject, detail, amount) '
        'SELECT ?, ?, ?, ?, ?, ?, ?, ?$uniqueArrival',
        [
          commander,
          market,
          at,
          event.kind.name,
          event.action,
          event.subject,
          event.detail,
          event.amount,
          if (arrival) ...[
            commander,
            market,
            event.kind.name,
            event.subject,
            at - 120000,
            at + 120000,
          ],
        ],
      );
    }
    for (final (market, at, change) in journal.orders) {
      txn.execute(
        'INSERT INTO fleet_carrier_order '
        '(commander_id, market, at, board, kind, symbol) VALUES (?, ?, ?, ?, ?, ?)',
        [
          commander,
          market,
          at.millisecondsSinceEpoch,
          ..._changeValues(change),
        ],
      );
      for (final values in _itemValues(change)) {
        txn.execute(
          'INSERT INTO fleet_carrier_order_item VALUES '
          '((SELECT max(id) FROM fleet_carrier_order), ?, ?, ?, ?, ?, ?)',
          values,
        );
      }
    }
    for (final (market, at, change) in journal.observations) {
      txn.execute(
        'INSERT OR REPLACE INTO fleet_carrier_observation VALUES (?, ?, ?, ?, ?)',
        [market, at.millisecondsSinceEpoch, ..._changeValues(change)],
      );
      for (final values in _itemValues(change)) {
        txn.execute(
          'INSERT INTO fleet_carrier_observation_item '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [market, at.millisecondsSinceEpoch, change.board.name, ...values],
        );
      }
    }
  }

  static Future<FleetCarrierJournal> _journal(
    DatabaseExecutor db,
    Map<String, Object?> row,
  ) async {
    final fid = row['fid']! as String;
    return _decode(
      (await StateTableStore.load(db, const [table], commander: fid))[fid],
    );
  }

  static Future<Map<String, Object?>?> _row(
    DatabaseExecutor db,
    String fid,
  ) async => (await db.rawQuery(
    'SELECT c.fid, j.revision, j.market AS carrier, f.market, f.at, f.snapshot FROM commander c '
    'LEFT JOIN fleet_carrier j ON j.commander_id = c.fid '
    'LEFT JOIN fleet_carrier_frontier f ON f.commander_id = c.fid WHERE c.fid = ?',
    [fid],
  )).firstOrNull;

  /// The revision includes journal changes which had already committed when
  /// a refresh started, as well as a competing refresh from another client.
  static Future<(int, int?, int?, int?)?> revision(
    DatabaseExecutor db,
    String fid,
  ) async {
    final row = await _row(db, fid);
    return row == null ? null : _revision(row);
  }

  static (int, int?, int?, int?) _revision(Map<String, Object?> row) => (
    row['revision'] as int? ?? 0,
    row['carrier'] as int?,
    row['market'] as int?,
    row['at'] as int?,
  );

  // Keep the journal as the source for owner settings. Upkeep is only
  // reported by Frontier, so keep those values from its finance section.
  static Map<String, Object?> _frontierDetails(Map<Object?, Object?> data) {
    final finance = data['finance'];
    return {
      for (final key in [
        'theme',
        'orders',
        'carrierLocker',
        'marketFinances',
        'blackmarketFinances',
      ])
        if (data[key] case final Object value) key: value,
      if (finance is Map && finance['maintenance'] is int)
        'finance': {
          for (final key in [
            'maintenance',
            'coreCost',
            'servicesCost',
            'jumpsCost',
            'maintenanceToDate',
          ])
            if (finance[key] case final int value) key: value,
        },
    };
  }

  static Future<bool> replaceFrontier(
    DatabaseExecutor db,
    String fid,
    (int, int?, int?, int?) expected,
    CapiCarrier carrier,
    Map<String, Object?> details,
    DateTime at,
  ) async {
    final row = await _row(db, fid);
    final market = carrier.marketId;
    if (row == null ||
        _revision(row) != expected ||
        expected.$2 != market ||
        carrier.cargoAt == null) {
      return false;
    }
    final journalState = (await _journal(db, row)).tracker.state;
    await db.rawInsert(
      'INSERT INTO fleet_carrier_frontier (commander_id, market, at, snapshot) '
      'VALUES (?, ?, ?, ?) ON CONFLICT(commander_id) DO UPDATE SET '
      'market = excluded.market, at = excluded.at, snapshot = excluded.snapshot',
      [
        fid,
        market,
        at.millisecondsSinceEpoch,
        jsonEncode({
          ...carrier.toJson(),
          if (journalState.blackMarketOpen) 'blackMarketOpen': true,
          'details': _frontierDetails(details),
        }),
      ],
    );
    return true;
  }

  /// Keep the independent CarrierStats total intact. A correction fixes the
  /// manifest without moving cargo or consuming any additional capacity.
  static Future<bool> correctCargo(
    Transaction txn,
    String fid,
    int market,
    String symbol,
    int expected,
    int quantity,
  ) async {
    final row = await _row(txn, fid);
    if (row == null) return false;
    final stock = await read(txn, fid, loaded: row);
    if (stock == null ||
        stock.carrier.id != market ||
        (stock.cargo[symbol] ?? 0) != expected ||
        quantity < 0 ||
        quantity > (stock.carrier.spaceTotal ?? 25000) ||
        (expected == 0 &&
            !fdevCommodities.any((item) => item.symbol == symbol))) {
      return false;
    }
    if (quantity == expected) return true;
    final journal = await _journal(txn, row);
    final at = DateTime.now().toUtc();
    journal.moves.add((
      ++journal.sequence,
      CarrierCargoMove(
        at: at,
        marketId: market,
        symbol: symbol,
        tons: quantity - expected,
        spaceTons: 0,
      ),
    ));
    journal.revision++;
    journal.dynamicAt = at;
    final writer = JournalWriter.live(txn);
    write(writer, fid, journal);
    await writer.flush();
    return true;
  }

  static Future<FleetCarrierSnapshot?> read(
    DatabaseExecutor db,
    String fid, {
    Map<String, Object?>? loaded,
  }) async {
    final row = loaded ?? await _row(db, fid);
    if (row == null) return null;
    final journal = await _journal(db, row);
    final state = journal.tracker.state;
    final market = state.id;
    if (market == null) {
      return null;
    }
    final raw = market == row['market']
        ? _json(row['snapshot'])
        : <String, Object?>{};
    final frontier = CapiCarrier.tryFromJson(raw);
    final frontierAt = frontier == null ? null : _date(row['at']);
    final emptyAt = journal.emptyAt;
    final fromFrontier =
        frontierAt != null && (emptyAt == null || !emptyAt.isAfter(frontierAt));
    final cargo = fromFrontier ? {...frontier!.cargo} : <String, int>{};
    final rules = fromFrontier ? 'at > ?' : 'sequence > ?';
    final movements = await db.rawQuery(
      'SELECT symbol, SUM(tons) AS tons, SUM(COALESCE(space_tons, tons)) AS space_tons '
      'FROM fleet_carrier_move '
      'WHERE commander_id = ? AND market = ? AND $rules GROUP BY symbol',
      [
        fid,
        market,
        fromFrontier
            ? frontierAt.millisecondsSinceEpoch
            : journal.emptyAfter ?? 0,
      ],
    );
    var usedSpaceChange = 0;
    for (final move in movements) {
      final symbol = move['symbol'] as String;
      final tons = move['tons'] as int;
      usedSpaceChange += move['space_tons'] as int;
      final quantity = (cargo[symbol] ?? 0) + tons;
      if (quantity == 0) {
        cargo.remove(symbol);
      } else {
        cargo[symbol] = quantity;
      }
    }
    bool afterFrontier(DateTime? at) =>
        frontierAt == null || (at != null && at.isAfter(frontierAt));
    final total = journal.tracker.cargoTons;
    final frontierFree = frontier?.freeSpace?.toSigned(32);
    // The tracker already applies each own transfer and trade to the last
    // CarrierStats free-space reading. A Frontier refresh can disagree with it.
    final free =
        state.spaceFree ??
        (fromFrontier && frontierFree != null
            ? frontierFree - usedSpaceChange
            : null);
    final fuel = afterFrontier(journal.fuelAt)
        ? journal.tracker.currentFuel
        : frontier?.fuel;
    final extra = raw['details'];
    final details = extra is Map<Object?, Object?>
        ? _frontierDetails(extra)
        : const <String, Object?>{};
    final orderBook = CarrierOrderBook()
      ..loadFrontier(
        details['orders'],
        frontierAt,
        blackMarketOpen: raw['blackMarketOpen'] == true,
      );
    final items = <Object?, List<Map<String, Object?>>>{};
    for (final item in await db.rawQuery(
      'SELECT i.* FROM fleet_carrier_order_item i '
      'JOIN fleet_carrier_order o ON o.id = i.order_id '
      'WHERE o.commander_id = ? AND o.market = ? ORDER BY i.position',
      [fid, market],
    )) {
      (items[item['order_id']] ??= []).add(item);
    }
    for (final order in await db.rawQuery(
      'SELECT * FROM fleet_carrier_order WHERE commander_id = ? AND market = ? ORDER BY id',
      [fid, market],
    )) {
      orderBook.apply(
        _changeOf(order, items[order['id']] ?? const []),
        _date(order['at'])!,
      );
    }
    return FleetCarrierSnapshot(
      carrier: CarrierState.tryFromJson({
        ...state.toJson(),
        'system': state.system ?? frontier?.system,
        'tritium': fuel,
        'free': free,
        'balance': state.balance ?? frontier?.balance,
      })!,
      cargo: Map.unmodifiable(cargo),
      cargoTotal: total,
      modulePackSpace: journal.tracker.modulePackSpace,
      shipPackSpace: journal.tracker.shipPackSpace,
      cargoHasBaseline: frontier != null || journal.emptyAfter != null,
      dynamicAt: afterFrontier(journal.dynamicAt)
          ? journal.dynamicAt
          : frontierAt,
      frontierAt: frontierAt,
      historyRevision: journal.historyRevision,
      details: details,
      orders: {
        for (final entry in orderBook.orders.entries)
          entry.key: entry.value.values.toList(),
      },
    );
  }
}
