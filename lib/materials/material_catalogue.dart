/// The three kinds of materials of the ship.
enum MaterialCategory {
  raw,
  manufactured,
  encoded;

  /// The name the journal uses in `Materials` (`Raw`, ...).
  String get journalName => switch (this) {
    raw => 'Raw',
    manufactured => 'Manufactured',
    encoded => 'Encoded',
  };

  static MaterialCategory? fromJournal(final Object? value) {
    if (value is! String) return null;
    final v = value.toLowerCase();
    if (v.contains('raw')) return raw;
    if (v.contains('manufactured')) return manufactured;
    if (v.contains('encoded')) return encoded;
    return null;
  }
}

/// What is known of one material: its grade (1 to 5) and its names.
class MaterialInfo {
  const MaterialInfo(this.category, this.grade, this.english, [this.german]);
  final MaterialCategory category;
  final int grade;
  final String english;

  /// `null` where the catalogue has no German name: the name the journal
  /// gives (in the language of the game) is shown instead.
  final String? german;
}

/// How many materials of a grade the ship can hold: G1 to G5.
const List<int> materialCaps = [300, 250, 200, 150, 100];

/// The cap of [grade], `null` if the grade is not known.
int? materialCap(final int? grade) =>
    grade == null || grade < 1 || grade > 5 ? null : materialCaps[grade - 1];

const _raw = MaterialCategory.raw;
const _mfd = MaterialCategory.manufactured;
const _enc = MaterialCategory.encoded;

/// Materials the catalogue knows by their journal name (lower case): every
/// raw material, the manufactured and encoded families of grade 1 to 5, and
/// the Guardian and Thargoid materials whose grade is certain. Others take the
/// name the journal gives them (`Name_Localised`) and have no known grade.
/// Written from memory and not checked against the game, see `TASKS.md`.
const Map<String, MaterialInfo> materialCatalogue = {
  ..._rawMaterials,
  ..._manufacturedMaterials,
  ..._encodedMaterials,
};

const Map<String, MaterialInfo> _rawMaterials = {
  'carbon': MaterialInfo(_raw, 1, 'Carbon', 'Kohlenstoff'),
  'iron': MaterialInfo(_raw, 1, 'Iron', 'Eisen'),
  'nickel': MaterialInfo(_raw, 1, 'Nickel', 'Nickel'),
  'phosphorus': MaterialInfo(_raw, 1, 'Phosphorus', 'Phosphor'),
  'sulphur': MaterialInfo(_raw, 1, 'Sulphur', 'Schwefel'),
  'chromium': MaterialInfo(_raw, 2, 'Chromium', 'Chrom'),
  'germanium': MaterialInfo(_raw, 2, 'Germanium', 'Germanium'),
  'manganese': MaterialInfo(_raw, 2, 'Manganese', 'Mangan'),
  'vanadium': MaterialInfo(_raw, 2, 'Vanadium', 'Vanadium'),
  'zinc': MaterialInfo(_raw, 2, 'Zinc', 'Zink'),
  'arsenic': MaterialInfo(_raw, 3, 'Arsenic', 'Arsen'),
  'niobium': MaterialInfo(_raw, 3, 'Niobium', 'Niob'),
  'selenium': MaterialInfo(_raw, 3, 'Selenium', 'Selen'),
  'tungsten': MaterialInfo(_raw, 3, 'Tungsten', 'Wolfram'),
  'zirconium': MaterialInfo(_raw, 3, 'Zirconium', 'Zirconium'),
  'cadmium': MaterialInfo(_raw, 4, 'Cadmium', 'Cadmium'),
  'mercury': MaterialInfo(_raw, 4, 'Mercury', 'Quecksilber'),
  'molybdenum': MaterialInfo(_raw, 4, 'Molybdenum', 'Molybdän'),
  'tin': MaterialInfo(_raw, 4, 'Tin', 'Zinn'),
  'antimony': MaterialInfo(_raw, 5, 'Antimony', 'Antimon'),
  'polonium': MaterialInfo(_raw, 5, 'Polonium', 'Polonium'),
  'ruthenium': MaterialInfo(_raw, 5, 'Ruthenium', 'Ruthenium'),
  'technetium': MaterialInfo(_raw, 5, 'Technetium', 'Technetium'),
  'tellurium': MaterialInfo(_raw, 5, 'Tellurium', 'Tellur'),
  'yttrium': MaterialInfo(_raw, 5, 'Yttrium', 'Yttrium'),
};

/// By family, grade 1 to 5 in each line.
const Map<String, MaterialInfo> _manufacturedMaterials = {
  // Chemical
  'chemicalstorageunits': MaterialInfo(_mfd, 1, 'Chemical Storage Units'),
  'chemicalprocessors': MaterialInfo(_mfd, 2, 'Chemical Processors'),
  'chemicaldistillery': MaterialInfo(_mfd, 3, 'Chemical Distillery'),
  'chemicalmanipulators': MaterialInfo(_mfd, 4, 'Chemical Manipulators'),
  'pharmaceuticalisolators': MaterialInfo(_mfd, 5, 'Pharmaceutical Isolators'),
  // Thermic
  'temperedalloys': MaterialInfo(_mfd, 1, 'Tempered Alloys'),
  'heatresistantceramics': MaterialInfo(_mfd, 2, 'Heat Resistant Ceramics'),
  'precipitatedalloys': MaterialInfo(_mfd, 3, 'Precipitated Alloys'),
  'thermicalloys': MaterialInfo(_mfd, 4, 'Thermic Alloys'),
  'militarygradealloys': MaterialInfo(_mfd, 5, 'Military Grade Alloys'),
  // Heat
  'heatconductionwiring': MaterialInfo(_mfd, 1, 'Heat Conduction Wiring'),
  'heatdispersionplate': MaterialInfo(_mfd, 2, 'Heat Dispersion Plate'),
  'heatexchangers': MaterialInfo(_mfd, 3, 'Heat Exchangers'),
  'heatvanes': MaterialInfo(_mfd, 4, 'Heat Vanes'),
  'protoheatradiators': MaterialInfo(_mfd, 5, 'Proto Heat Radiators'),
  // Conductive
  'basicconductors': MaterialInfo(_mfd, 1, 'Basic Conductors'),
  'conductivecomponents': MaterialInfo(_mfd, 2, 'Conductive Components'),
  'conductiveceramics': MaterialInfo(_mfd, 3, 'Conductive Ceramics'),
  'conductivepolymers': MaterialInfo(_mfd, 4, 'Conductive Polymers'),
  'biotechconductors': MaterialInfo(_mfd, 5, 'Biotech Conductors'),
  // Mechanical components
  'mechanicalscrap': MaterialInfo(_mfd, 1, 'Mechanical Scrap'),
  'mechanicalequipment': MaterialInfo(_mfd, 2, 'Mechanical Equipment'),
  'mechanicalcomponents': MaterialInfo(_mfd, 3, 'Mechanical Components'),
  'configurablecomponents': MaterialInfo(_mfd, 4, 'Configurable Components'),
  'improvisedcomponents': MaterialInfo(_mfd, 5, 'Improvised Components'),
  // Capacitors
  'gridresistors': MaterialInfo(_mfd, 1, 'Grid Resistors'),
  'hybridcapacitors': MaterialInfo(_mfd, 2, 'Hybrid Capacitors'),
  'electrochemicalarrays': MaterialInfo(_mfd, 3, 'Electrochemical Arrays'),
  'polymercapacitors': MaterialInfo(_mfd, 4, 'Polymer Capacitors'),
  'militarysupercapacitors': MaterialInfo(_mfd, 5, 'Military Supercapacitors'),
  // Shielding
  'wornshieldemitters': MaterialInfo(_mfd, 1, 'Worn Shield Emitters'),
  'shieldemitters': MaterialInfo(_mfd, 2, 'Shield Emitters'),
  'shieldingsensors': MaterialInfo(_mfd, 3, 'Shielding Sensors'),
  'compoundshielding': MaterialInfo(_mfd, 4, 'Compound Shielding'),
  'imperialshielding': MaterialInfo(_mfd, 5, 'Imperial Shielding'),
  // Composite
  'compactcomposites': MaterialInfo(_mfd, 1, 'Compact Composites'),
  'filamentcomposites': MaterialInfo(_mfd, 2, 'Filament Composites'),
  'highdensitycomposites': MaterialInfo(_mfd, 3, 'High Density Composites'),
  'fedproprietarycomposites': MaterialInfo(_mfd, 4, 'Proprietary Composites'),
  'fedcorecomposites': MaterialInfo(_mfd, 5, 'Core Dynamics Composites'),
  // Crystals
  'crystalshards': MaterialInfo(_mfd, 1, 'Crystal Shards'),
  'uncutfocuscrystals': MaterialInfo(_mfd, 2, 'Flawed Focus Crystals'),
  'focuscrystals': MaterialInfo(_mfd, 3, 'Focus Crystals'),
  'refinedfocuscrystals': MaterialInfo(_mfd, 4, 'Refined Focus Crystals'),
  'exquisitefocuscrystals': MaterialInfo(_mfd, 5, 'Exquisite Focus Crystals'),
  // Alloys
  'salvagedalloys': MaterialInfo(_mfd, 1, 'Salvaged Alloys'),
  'galvanisingalloys': MaterialInfo(_mfd, 2, 'Galvanising Alloys'),
  'phasealloys': MaterialInfo(_mfd, 3, 'Phase Alloys'),
  'protolightalloys': MaterialInfo(_mfd, 4, 'Proto Light Alloys'),
  'protoradiolicalloys': MaterialInfo(_mfd, 5, 'Proto Radiolic Alloys'),
  // Guardian
  'guardian_powercell': MaterialInfo(_mfd, 1, 'Guardian Power Cell'),
  'guardian_sentinel_wreckagecomponents': MaterialInfo(
    _mfd,
    1,
    'Guardian Wreckage Components',
  ),
  'guardian_powerconduit': MaterialInfo(_mfd, 2, 'Guardian Power Conduit'),
  'guardian_sentinel_weaponparts': MaterialInfo(
    _mfd,
    3,
    'Guardian Sentinel Weapon Parts',
  ),
  'guardian_techcomponent': MaterialInfo(
    _mfd,
    3,
    'Guardian Technology Component',
  ),
  // Thargoid
  'unknowncarapace': MaterialInfo(_mfd, 2, 'Thargoid Carapace'),
  'unknownenergycell': MaterialInfo(_mfd, 3, 'Thargoid Energy Cell'),
  'unknowntechnologycomponents': MaterialInfo(
    _mfd,
    4,
    'Thargoid Technological Components',
  ),
  'unknownenergysource': MaterialInfo(_mfd, 5, 'Sensor Fragment'),
};

/// By family, grade 1 to 5 in each line.
const Map<String, MaterialInfo> _encodedMaterials = {
  // Emission data
  'scrambledemissiondata': MaterialInfo(
    _enc,
    1,
    'Exceptional Scrambled Emission Data',
  ),
  'archivedemissiondata': MaterialInfo(_enc, 2, 'Irregular Emission Data'),
  'emissiondata': MaterialInfo(_enc, 3, 'Unexpected Emission Data'),
  'decodedemissiondata': MaterialInfo(_enc, 4, 'Decoded Emission Data'),
  'compactemissionsdata': MaterialInfo(
    _enc,
    5,
    'Abnormal Compact Emissions Data',
  ),
  // Wake scans
  'disruptedwakeechoes': MaterialInfo(
    _enc,
    1,
    'Atypical Disrupted Wake Echoes',
  ),
  'fsdtelemetry': MaterialInfo(_enc, 2, 'Anomalous FSD Telemetry'),
  'wakesolutions': MaterialInfo(_enc, 3, 'Strange Wake Solutions'),
  'hyperspacetrajectories': MaterialInfo(
    _enc,
    4,
    'Eccentric Hyperspace Trajectories',
  ),
  'dataminedwake': MaterialInfo(_enc, 5, 'Datamined Wake Exceptions'),
  // Shield data
  'shieldcyclerecordings': MaterialInfo(
    _enc,
    1,
    'Distorted Shield Cycle Recordings',
  ),
  'shieldsoakanalysis': MaterialInfo(
    _enc,
    2,
    'Inconsistent Shield Soak Analysis',
  ),
  'shielddensityreports': MaterialInfo(_enc, 3, 'Untypical Shield Scans'),
  'shieldpatternanalysis': MaterialInfo(
    _enc,
    4,
    'Aberrant Shield Pattern Analysis',
  ),
  'shieldfrequencydata': MaterialInfo(
    _enc,
    5,
    'Peculiar Shield Frequency Data',
  ),
  // Encryption
  'encryptedfiles': MaterialInfo(_enc, 1, 'Unusual Encrypted Files'),
  'encryptioncodes': MaterialInfo(_enc, 2, 'Tagged Encryption Codes'),
  'symmetrickeys': MaterialInfo(_enc, 3, 'Open Symmetric Keys'),
  'encryptionarchives': MaterialInfo(_enc, 4, 'Atypical Encryption Archives'),
  'adaptiveencryptors': MaterialInfo(_enc, 5, 'Adaptive Encryptors Capture'),
  // Data archives
  'bulkscandata': MaterialInfo(_enc, 1, 'Anomalous Bulk Scan Data'),
  'scanarchives': MaterialInfo(_enc, 2, 'Unidentified Scan Archives'),
  'scandatabanks': MaterialInfo(_enc, 3, 'Classified Scan Databanks'),
  'encodedscandata': MaterialInfo(_enc, 4, 'Divergent Scan Data'),
  'classifiedscandata': MaterialInfo(_enc, 5, 'Classified Scan Fragment'),
  // Firmware
  'legacyfirmware': MaterialInfo(_enc, 1, 'Specialised Legacy Firmware'),
  'consumerfirmware': MaterialInfo(_enc, 2, 'Modified Consumer Firmware'),
  'industrialfirmware': MaterialInfo(_enc, 3, 'Cracked Industrial Firmware'),
  'securityfirmware': MaterialInfo(_enc, 4, 'Security Firmware Patch'),
  'embeddedfirmware': MaterialInfo(_enc, 5, 'Modified Embedded Firmware'),
};
