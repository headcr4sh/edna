import 'package:edna/codex/canonn_catalogue.dart';

/// A species from Canonn's Codex reference and its Vista Genomics base value.
typedef BioSpecies = ({String name, String genus, int value});

/// The part of a journal symbol that identifies an organism.
String bioSymbol(final String value) => value
    .toLowerCase()
    .replaceFirst(r'$codex_ent_', '')
    .replaceFirst(RegExp(r'_(?:genus_)?name;$'), '');

bool isSurfaceLife(final CanonnEntry entry) =>
    entry.value != null &&
    (entry.category == 'Thargoid' ||
        (entry.category == 'Biology' &&
            (entry.odyssey || _legacyGenus.containsKey(entry.kind))));

const _legacyGenus = {
  'Brain Tree': 'seed',
  'Bark Mounds': 'cone',
  'Anemone': 'sphere',
  'Tubers': 'tube',
  'Amphora Plant': 'vents',
  'Shards': 'ground_struct_ice',
};

BioSpecies _species(final CanonnEntry entry) => (
  name: entry.name.split(' - ').first,
  genus: switch (entry.kind) {
    'Radicoida' => 'ingensradices',
    _ when entry.category == 'Thargoid' => bioSymbol(entry.symbol),
    _ => _legacyGenus[entry.kind] ?? entry.kind.toLowerCase(),
  },
  value: entry.value!,
);

final _bySymbol = {
  for (final entry in canonnCodex.values)
    if (isSurfaceLife(entry)) bioSymbol(entry.symbol): entry,
};

/// Resolves a variant symbol when a Codex event does not supply an entry ID.
CanonnEntry? bioCodexEntry(final String symbol) => _bySymbol[bioSymbol(symbol)];

final _speciesBySymbol = <String, BioSpecies>{
  for (final e in _bySymbol.entries) ...{
    e.key: _species(e.value),
    // ScanOrganic uses, for example, Tubus_01 for the species and Tubus_01_A
    // for the variant. Legacy organisms use their full symbol as the species.
    if (e.value.name.contains(' - '))
      e.key.substring(0, e.key.lastIndexOf('_')): _species(e.value),
  },
};

/// Looks up a species or variant from its journal symbol.
BioSpecies? bioSpecies(final String? symbol) =>
    symbol == null ? null : _speciesBySymbol[bioSymbol(symbol)];

/// Finds the species by its English name in the habitat rules.
final bioSpeciesByName = Map<String, BioSpecies>.unmodifiable({
  for (final species in _speciesBySymbol.values) species.name: species,
});

/// All catalogued species of a journal genus, including legacy surface life.
Iterable<BioSpecies> speciesOfGenus(final String genus) =>
    bioSpeciesByName.values.where((final s) => s.genus == bioSymbol(genus));

/// The genus symbol corresponding to a Codex variant.
String bioGenusOf(final CanonnEntry entry) =>
    '\$Codex_Ent_${_species(entry).genus}_Genus_Name;';
