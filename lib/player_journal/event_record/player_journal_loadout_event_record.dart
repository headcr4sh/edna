import 'package:edna/player_journal/player_journal.dart';

/// The ship the commander flies and everything fitted to it, written at
/// startup and after any change to the ship.
class PlayerJournalLoadoutEventRecord extends PlayerJournalEventRecord {
  static const type = 'Loadout';

  /// The internal ship type, e.g. `typex_3`.
  final String? _ship;
  String? get ship => _ship;

  final int? _shipId;
  int? get shipId => _shipId;

  final String? _shipName;
  String? get shipName => _shipName;

  final String? _shipIdent;
  String? get shipIdent => _shipIdent;

  final int? _hullValue;
  int? get hullValue => _hullValue;

  final int? _modulesValue;
  int? get modulesValue => _modulesValue;

  /// From 0 to 1.
  final double? _hullHealth;
  double? get hullHealth => _hullHealth;

  final double? _unladenMass;
  double? get unladenMass => _unladenMass;

  final int? _cargoCapacity;
  int? get cargoCapacity => _cargoCapacity;

  final double? _maxJumpRange;
  double? get maxJumpRange => _maxJumpRange;

  /// `Main` and `Reserve`, in tons.
  final Map<String, dynamic>? _fuelCapacity;
  Map<String, dynamic>? get fuelCapacity => _fuelCapacity;

  final int? _rebuy;
  int? get rebuy => _rebuy;

  final bool? _hot;
  bool? get hot => _hot;

  final List<LoadoutModule> _modules;
  List<LoadoutModule> get modules => _modules;

  /// The size of the main fuel tank in tons.
  double? get mainFuelCapacity => _fuelCapacity == null
      ? null
      : JournalFields(_fuelCapacity).decimal('Main');

  PlayerJournalLoadoutEventRecord({
    required super.timestamp,
    final String? ship,
    final int? shipId,
    final String? shipName,
    final String? shipIdent,
    final int? hullValue,
    final int? modulesValue,
    final double? hullHealth,
    final double? unladenMass,
    final int? cargoCapacity,
    final double? maxJumpRange,
    final Map<String, dynamic>? fuelCapacity,
    final int? rebuy,
    final bool? hot,
    final List<LoadoutModule> modules = const [],
  }) : _ship = ship,
       _shipId = shipId,
       _shipName = shipName,
       _shipIdent = shipIdent,
       _hullValue = hullValue,
       _modulesValue = modulesValue,
       _hullHealth = hullHealth,
       _unladenMass = unladenMass,
       _cargoCapacity = cargoCapacity,
       _maxJumpRange = maxJumpRange,
       _fuelCapacity = fuelCapacity,
       _rebuy = rebuy,
       _hot = hot,
       _modules = modules,
       super(event: PlayerJournalLoadoutEventRecord.type);

  /// Reads the event from its journal line [json]; never throws for missing
  /// or oddly typed fields, see [JournalFields].
  factory PlayerJournalLoadoutEventRecord.fromJson(
    final DateTime timestamp,
    final Map<String, dynamic> json,
  ) {
    final f = JournalFields(json);
    return PlayerJournalLoadoutEventRecord(
      timestamp: timestamp,
      ship: f.string('Ship'),
      shipId: f.integer('ShipID'),
      shipName: f.string('ShipName'),
      shipIdent: f.string('ShipIdent'),
      hullValue: f.integer('HullValue'),
      modulesValue: f.integer('ModulesValue'),
      hullHealth: f.decimal('HullHealth'),
      unladenMass: f.decimal('UnladenMass'),
      cargoCapacity: f.integer('CargoCapacity'),
      maxJumpRange: f.decimal('MaxJumpRange'),
      fuelCapacity: f.map('FuelCapacity'),
      rebuy: f.integer('Rebuy'),
      hot: f.boolean('Hot'),
      modules: [
        for (final m in f.objects('Modules') ?? const <Map<String, dynamic>>[])
          LoadoutModule(m),
      ],
    );
  }
}
