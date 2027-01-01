import 'dart:convert' show base64Url, jsonDecode, jsonEncode, utf8;
import 'dart:io' show GZipCodec;

/// The ship builders the loadout links to. Both read the game's own `Loadout`
/// event from the link and show the ship with all its figures - the way
/// EDMarketConnector links to them (`plugins/edsy.py`, `plugins/coriolis.py`).
enum Shipyard {
  edsy('EDSY', 'https://edsy.org/#/I='),
  coriolis('Coriolis', 'https://coriolis.io/import?data=');

  const Shipyard(this.title, this._prefix);

  final String title;
  final String _prefix;

  /// The ship of [buildCode] (see [encodeShipBuild]) at this shipyard;
  /// `null` for anything which is not a build code.
  ///
  /// Scheme, host and path are fixed and the code may only hold the letters
  /// of base64url, so whatever it holds cannot send the browser elsewhere.
  Uri? url(final String? buildCode) {
    if (buildCode == null || !_code.hasMatch(buildCode)) return null;
    return Uri.parse('$_prefix$buildCode');
  }

  static final RegExp _code = RegExp(r'^[A-Za-z0-9_-]{1,65536}(%3D){0,2}$');
}

/// The `Loadout` event [json] as the shipyards read it: gzipped JSON,
/// base64url, padding written `%3D`. Done where the journal is read; clients
/// get the code with the ship, so that browsers need no gzip of their own.
String encodeShipBuild(final Map<String, dynamic> json) =>
    _compress(jsonEncode(json));

/// Keep an immutable snapshot. During replay the next loadout often
/// supersedes this one before anyone needs its shipyard link.
String Function() deferShipBuild(final Map<String, dynamic> json) {
  String? snapshot = jsonEncode(json);
  String? code;
  return () {
    code ??= _compress(snapshot!);
    snapshot = null;
    return code!;
  };
}

String _compress(String snapshot) => base64Url
    .encode(GZipCodec().encode(utf8.encode(snapshot)))
    .replaceAll('=', '%3D');

/// The experimental effect an `EngineerCraft` event tells of, if any.
String? craftedEffect(final Map<String, dynamic> craft) =>
    (craft['ExperimentalEffect'] ?? craft['ApplyExperimentalEffect'])
        as String?;

/// The build [code] with the module an `EngineerCraft` event changed as it is
/// now.
String engineerShipBuild(final String code, final Map<String, dynamic> craft) {
  final build =
      jsonDecode(
            utf8.decode(
              GZipCodec().decode(base64Url.decode(code.replaceAll('%3D', '='))),
            ),
          )
          as Map<String, dynamic>;
  for (final module in build['Modules'] as List? ?? const []) {
    if (module is! Map || module['Slot'] != craft['Slot']) continue;
    final before = module['Engineering'];
    final effect =
        craftedEffect(craft) ??
        (before is Map && before['BlueprintName'] == craft['BlueprintName']
            ? before['ExperimentalEffect']
            : null);
    module['Item'] = craft['Module'] ?? module['Item'];
    module['Engineering'] = {
      for (final key in const [
        'Engineer',
        'EngineerID',
        'BlueprintID',
        'BlueprintName',
        'Level',
        'Quality',
        'Modifiers',
      ])
        key: ?craft[key],
      'ExperimentalEffect': ?effect,
    };
  }
  return encodeShipBuild(build);
}
