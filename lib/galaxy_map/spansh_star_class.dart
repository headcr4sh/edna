/// The journal class for a Spansh system's optional `mainStar`. The
/// [Spansh schema](https://docs.spansh.co.uk/systems.schema.json) also allows
/// planet types here, so only store recognised stellar classes.
String? spanshStarClass(final Object? mainStar) => _classes[mainStar];

/// The catalogue description for a journal star class, when available.
String? spanshStarName(final String code) => _names[code];

final _names = {for (final entry in _classes.entries) entry.value: entry.key};

const _classes = {
  'O (Blue-White) Star': 'O',
  'B (Blue-White) Star': 'B',
  'A (Blue-White) Star': 'A',
  'F (White) Star': 'F',
  'G (White-Yellow) Star': 'G',
  'K (Yellow-Orange) Star': 'K',
  'M (Red dwarf) Star': 'M',
  'B (Blue-White super giant) Star': 'B_BlueWhiteSuperGiant',
  'A (Blue-White super giant) Star': 'A_BlueWhiteSuperGiant',
  'F (White super giant) Star': 'F_WhiteSuperGiant',
  'G (White-Yellow super giant) Star': 'G_WhiteSuperGiant',
  'K (Yellow-Orange giant) Star': 'K_OrangeGiant',
  'M (Red giant) Star': 'M_RedGiant',
  'M (Red super giant) Star': 'M_RedSuperGiant',
  'L (Brown dwarf) Star': 'L',
  'T (Brown dwarf) Star': 'T',
  'Y (Brown dwarf) Star': 'Y',
  'T Tauri Star': 'TTS',
  'Herbig Ae/Be Star': 'AeBe',
  'C Star': 'C',
  'CJ Star': 'CJ',
  'CN Star': 'CN',
  'MS-type Star': 'MS',
  'S-type Star': 'S',
  'Wolf-Rayet Star': 'W',
  'Wolf-Rayet C Star': 'WC',
  'Wolf-Rayet N Star': 'WN',
  'Wolf-Rayet NC Star': 'WNC',
  'Wolf-Rayet O Star': 'WO',
  'White Dwarf (D) Star': 'D',
  'White Dwarf (DA) Star': 'DA',
  'White Dwarf (DAB) Star': 'DAB',
  'White Dwarf (DAV) Star': 'DAV',
  'White Dwarf (DAZ) Star': 'DAZ',
  'White Dwarf (DB) Star': 'DB',
  'White Dwarf (DBV) Star': 'DBV',
  'White Dwarf (DBZ) Star': 'DBZ',
  'White Dwarf (DC) Star': 'DC',
  'White Dwarf (DCV) Star': 'DCV',
  'White Dwarf (DQ) Star': 'DQ',
  'Neutron Star': 'N',
  'Black Hole': 'H',
  'Supermassive Black Hole': 'SupermassiveBlackHole',
};
