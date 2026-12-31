import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/ship/ship_model.dart';
import 'package:edna/version.dart' show ednaServiceVersion;

/// One ship of the Ship Loadout Exchange Format (SLEF), with which Inara and
/// other tools hand ship builds to each other:
/// https://inara.cz/elite/inara-api-docs-slef/
///
/// A SLEF text is always a list of these, even for a single ship. [data]
/// follows the journal's `Loadout` event: `Ship` and `Modules` (each with
/// `Slot`, `Item` and, if engineered, `Engineering` with `BlueprintName`,
/// `Level`, `Quality` and `ExperimentalEffect`) are required, everything else
/// of the event may come along.
class SlefShip {
  const SlefShip({
    required this.appName,
    required this.appVersion,
    required this.data,
    this.appUrl,
    this.appCustomProperties,
  });

  /// The [ship] as E.D.N.A. hands it over. Pure Dart, so that clients, which
  /// get the [ShipLoadout] but not the journal event, can build it as well.
  factory SlefShip.of(final ShipLoadout ship) => SlefShip(
    appName: 'E.D.N.A.',
    appVersion: ednaServiceVersion,
    data: {
      'Ship': ship.ship,
      'ShipID': ?ship.shipId,
      'ShipName': ?ship.name,
      'ShipIdent': ?ship.ident,
      'HullValue': ?ship.hullValue,
      'ModulesValue': ?ship.modulesValue,
      'HullHealth': ?ship.hullHealth,
      'UnladenMass': ?ship.unladenMass,
      'CargoCapacity': ?ship.cargoCapacity,
      'MaxJumpRange': ?ship.maxJumpRange,
      if (ship.fuelMain != null || ship.fuelReserve != null)
        'FuelCapacity': {'Main': ?ship.fuelMain, 'Reserve': ?ship.fuelReserve},
      'Rebuy': ?ship.rebuy,
      'Modules': [
        for (final m in ship.modules)
          {
            'Slot': m.slot,
            'Item': m.item,
            'On': ?m.on,
            'Priority': ?m.priority,
            'Health': ?m.health,
            if (m.blueprint != null && m.grade != null && m.quality != null)
              'Engineering': {
                'BlueprintName': m.blueprint,
                'Level': m.grade,
                'Quality': m.quality,
                'ExperimentalEffect': ?m.experimental,
                if (m.modifiers.isNotEmpty)
                  'Modifiers': [
                    for (final x in m.modifiers)
                      {
                        'Label': x.label,
                        'Value': ?x.value,
                        'ValueStr': ?x.text,
                        'OriginalValue': ?x.original,
                        if (x.lessIsGood case final less?)
                          'LessIsGood': less ? 1 : 0,
                      },
                  ],
              },
          },
      ],
    },
  );

  final String appName;
  final String appVersion;

  /// Where the ship came from; Inara takes it back there, posted as
  /// `externalslefimport`.
  final String? appUrl;
  final Map<String, Object?>? appCustomProperties;

  /// The loadout, see the class comment.
  final Map<String, Object?> data;

  String get ship => data['Ship']! as String;

  Map<String, Object?> toJson() => {
    'header': {
      'appName': appName,
      'appVersion': appVersion,
      'appURL': ?appUrl,
      'appCustomProperties': ?appCustomProperties,
    },
    'data': data,
  };

  /// The ship of [json], or `null` if a required part is missing.
  static SlefShip? tryFromJson(final Object? json) {
    if (json is! Map) return null;
    final header = json['header'];
    final data = json['data'];
    if (header is! Map || data is! Map || !_isLoadout(data)) return null;
    final name = header['appName'];
    final version = header['appVersion'];
    if (name is! String || version is! String) return null;
    final url = header['appURL'];
    final custom = header['appCustomProperties'];
    return SlefShip(
      appName: name,
      appVersion: version,
      appUrl: url is String ? url : null,
      appCustomProperties: custom is Map
          ? custom.cast<String, Object?>()
          : null,
      data: data.cast<String, Object?>(),
    );
  }

  static bool _isLoadout(final Map<Object?, Object?> data) {
    final modules = data['Modules'];
    return data['Ship'] is String &&
        modules is List &&
        modules.every((final m) {
          if (m is! Map || m['Slot'] is! String || m['Item'] is! String) {
            return false;
          }
          final eng = m['Engineering'];
          return eng == null ||
              eng is Map &&
                  eng['BlueprintName'] is String &&
                  eng['Level'] is num &&
                  eng['Quality'] is num;
        });
  }

  /// [ships] as SLEF text.
  static String encode(final Iterable<SlefShip> ships) =>
      jsonEncode([for (final s in ships) s.toJson()]);

  /// The ships of a SLEF [text]: a list or, as some write it, an object of
  /// entries. Entries lacking a required part are left out; text which is
  /// no SLEF at all gives none.
  static List<SlefShip> decode(final String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return const [];
    }
    final entries = switch (json) {
      final List<Object?> list => list,
      final Map<Object?, Object?> map => map.values,
      _ => const <Object?>[],
    };
    return [for (final e in entries) ?tryFromJson(e)];
  }
}
