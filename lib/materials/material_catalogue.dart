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
  const MaterialInfo(this.category, this.grade, this.english, this.german);
  final MaterialCategory category;
  final int grade;
  final String english;
  final String german;
}

/// How many materials of a grade the ship can hold: G1 to G5.
const List<int> materialCaps = [300, 250, 200, 150, 100];

/// The cap of [grade], `null` if the grade is not known.
int? materialCap(final int? grade) =>
    grade == null || grade < 1 || grade > 5 ? null : materialCaps[grade - 1];

const _raw = MaterialCategory.raw;

/// Materials the catalogue knows by their journal name (lower case). Only the
/// raw materials are listed; manufactured and encoded ones take the name the
/// journal gives them (`Name_Localised`) and have no known grade. The grades
/// are from memory and not checked, see `TASKS.md`.
const Map<String, MaterialInfo> materialCatalogue = {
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
