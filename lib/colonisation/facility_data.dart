/// Facility and layout names from Raven Colonial, njthomson.
/// https://github.com/njthomson/RavenColonialWeb/blob/main/src/site-data.ts
/// Keys are journal station types. An empty subtype denotes a direct layout.
const facilityLayouts = <String, Map<String, List<String>>>{
  'Coriolis': {
    '': ['No Truss', 'Dual Truss', 'Quad Truss'],
  },
  'Orbis': {
    '': ['Apollo', 'Artemis'],
  },
  'Ocellus': {
    '': ['Ocellus'],
  },
  'Dodec': {
    '': ['Dodec', 'Quint Truss', 'Dec Truss'],
  },
  'AsteroidBase': {
    '': ['Asteroid'],
  },
  'Outpost': {
    'Commercial': ['Plutus'],
    'Industrial': ['Vulcan'],
    'Pirate': ['Dysnomia'],
    'Civilian': ['Vesta'],
    'Scientific': ['Prometheus'],
    'Military': ['Nemesis'],
  },
  'Installation': {
    'Satellite': ['Angelia', 'Eirene', 'Hermes'],
    'Communication': ['Aletheia', 'Pistis', 'Soter'],
    'Space Farm': ['Demeter'],
    'Pirate Base': ['Apate', 'Laverna'],
    'Mining/Industrial': ['Euthenia', 'Phorcys'],
    'Relay': ['Enodia', 'Ichnaea'],
    'Military': ['Alastor', 'Vacuna'],
    'Security': ['Dicaeosyne', 'Eunomia', 'Nomos', 'Poena'],
    'Government': ['Harmonia'],
    'Medical': ['Asclepius', 'Eupraxia'],
    'Research': ['Astraeus', 'Coeus', 'Dione', 'Dodona'],
    'Tourist': ['Hedone', 'Opora', 'Pasithea'],
    'Space Bar': ['Bacchus', 'Dionysus'],
  },
  'CraterPort': {
    '': ['Aphrodite', 'Hera', 'Poseidon', 'Zeus'],
  },
  'CraterOutpost': {
    'Civilian': ['Atropos', 'Clotho', 'Decima', 'Hestia', 'Lachesis', 'Nona'],
    'Industrial': ['Bia', 'Hephaestus', 'Mefitis', 'Opis', 'Ponos', 'Tethys'],
    'Scientific': [
      'Ananke',
      'Antevorta',
      'Fauna',
      'Necessitas',
      'Porrima',
      'Providentia',
    ],
  },
  'OnFootSettlement': {
    'Agriculture • Small': ['Consus'],
    'Agriculture • Medium': ['Annona', 'Picumnus'],
    'Agriculture • Large': ['Ceres', 'Fornax'],
    'Mining • Small': ['Ourea'],
    'Mining • Medium': ['Mantus', 'Orcus'],
    'Mining • Large': ['Aerecura', 'Erebus'],
    'Industrial • Small': ['Fontus'],
    'Industrial • Medium': ['Meteope', 'Minthe', 'Palici'],
    'Industrial • Large': ['Gaea'],
    'Military • Small': ['Ioke'],
    'Military • Medium': ['Bellona', 'Enyo', 'Polemos'],
    'Military • Large': ['Minerva'],
    'Bio • Small': ['Pheobe'],
    'Bio • Medium': ['Asteria', 'Caerus'],
    'Bio • Large': ['Chronos'],
    'Tourist • Small': ['Aergia'],
    'Tourist • Medium': ['Comus', 'Gelos'],
    'Tourist • Large': ['Fufluns'],
  },
  'Hub': {
    'Extraction': ['Tartarus'],
    'Civilian': ['Aegle'],
    'Exploration': ['Tellus E'],
    'Outpost': ['Io'],
    'Scientific': ['Athena', 'Caelus'],
    'Military': ['Alala', 'Ares'],
    'Refinery': ['Silenus'],
    'High Tech': ['Janus'],
    'Industrial': ['Eunostus', 'Molae', 'Tellus I'],
  },
};

String? facilityType(String? type) => switch (type) {
  'Bernal' || 'StationBernalSphere' => 'Ocellus',
  _ => type,
};

bool isSurfaceFacility(String? type) => const {
  'CraterPort',
  'CraterOutpost',
  'OnFootSettlement',
  'Hub',
}.contains(type);

int? portTier(String? type) => switch (facilityType(type)) {
  'Outpost' || 'CraterOutpost' => 1,
  'Coriolis' || 'AsteroidBase' => 2,
  'Orbis' || 'Ocellus' || 'Dodec' || 'CraterPort' => 3,
  _ => null,
};

/// Construction tier, including facilities that cannot receive port links.
int? facilityTier(String? type, String? subtype) => switch (type) {
  'Hub' => 2,
  'Installation' => switch (subtype) {
    'Satellite' ||
    'Communication' ||
    'Space Farm' ||
    'Pirate Base' ||
    'Mining/Industrial' ||
    'Relay' => 1,
    'Military' ||
    'Security' ||
    'Government' ||
    'Medical' ||
    'Research' ||
    'Tourist' ||
    'Space Bar' => 2,
    _ => null,
  },
  'OnFootSettlement' when facilityLayouts[type]!.containsKey(subtype) =>
    subtype!.endsWith(' • Large') ||
            subtype.startsWith('Bio • ') ||
            subtype.startsWith('Tourist • ')
        ? 2
        : 1,
  _ => portTier(type),
};

bool canBePrimary(String? type) =>
    portTier(type) != null && !isSurfaceFacility(type);

/// Optional planning data. A journal observation of the parent or type
/// takes precedence when a plan becomes a station.
final class FacilityData {
  const FacilityData({this.type, this.subtype, this.layout, this.parentId});
  final String? type, subtype, layout;
  final int? parentId;

  FacilityData withParent(int parent) => FacilityData(
    type: type,
    subtype: subtype,
    layout: layout,
    parentId: parent,
  );

  Map<String, Object?> toJson() => {
    'type': ?type,
    'subtype': ?subtype,
    'layout': ?layout,
    'parentId': ?parentId,
  };

  factory FacilityData.fromJson(Map<Object?, Object?> data) => FacilityData(
    type: data['type'] as String?,
    subtype: data['subtype'] as String?,
    layout: data['layout'] as String?,
    parentId: data['parentId'] as int?,
  );

  bool get valid {
    final variants = facilityLayouts[facilityType(type)];
    if (parentId != null && parentId! < 0) return false;
    if (subtype != null && (subtype!.isEmpty || variants?[subtype] == null)) {
      return false;
    }
    return layout == null || variants?[subtype ?? '']?.contains(layout) == true;
  }
}
