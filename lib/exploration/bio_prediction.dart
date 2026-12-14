import 'package:edna/exploration/bio_catalogue.dart';
import 'package:edna/system_map/system_body.dart';

/// Species whose habitat conditions match a planet's scan or EDSM data.
/// Read the result as candidates for the signal count reported by the game.
List<String> predictBioSpecies(final SystemBody body) {
  final atmosphere = _key(body.atmosphere)
      .replaceFirst(RegExp(r'^(?:hot)?thin'), '')
      .replaceFirst(RegExp(r'atmosphere$'), '');
  if (body.landable != true || atmosphere.isEmpty || atmosphere == 'no') {
    return const [];
  }
  final planet = switch (_key(body.subType)) {
    'highmetalcontentworld' => 'highmetalcontentbody',
    'rockyiceworld' => 'rockyicebody',
    final type => type,
  };
  final volcanism = _key(body.volcanism);
  final temperature = body.temperatureK;
  final gravity = body.gravityG;

  final names = {
    for (final habitat in _habitats)
      if ((habitat.atmospheres.isEmpty ||
              habitat.atmospheres.contains(atmosphere)) &&
          (habitat.planets.isEmpty || habitat.planets.contains(planet)) &&
          (habitat.volcanism.isEmpty ||
              habitat.volcanism.any(volcanism.contains)) &&
          (habitat.maxGravity == null ||
              (gravity != null && gravity < habitat.maxGravity!)) &&
          (habitat.minTemp == null ||
              (temperature != null && temperature >= habitat.minTemp!)) &&
          (habitat.maxTemp == null ||
              (temperature != null && temperature <= habitat.maxTemp!)) &&
          (habitat.minDistance == null ||
              (body.distanceLs != null &&
                  body.distanceLs! > habitat.minDistance!)))
        ...habitat.species,
  };
  return names.where(bioSpeciesByName.containsKey).toList()..sort();
}

String _key(final String? name) =>
    (name ?? '').toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');

class _Habitat {
  const _Habitat(
    this.species, {
    this.atmospheres = const [],
    this.planets = const [],
    this.volcanism = const [],
    this.maxGravity,
    this.minTemp,
    this.maxTemp,
    this.minDistance,
  });

  final List<String> species;
  final List<String> atmospheres;
  final List<String> planets;
  final List<String> volcanism;
  final double? maxGravity;
  final double? minTemp;
  final double? maxTemp;
  final double? minDistance;
}

const _lowG = 0.27;
const _tubusG = 0.15;
const _rock = ['rockybody'];
const _metal = ['highmetalcontentbody'];
const _rockMetal = [..._rock, ..._metal];
const _ice = ['icybody', 'rockyicebody'];
const _water = ['water', 'waterrich'];
const _ammonia = ['ammonia'];
const _argon = ['argon', 'argonrich'];
const _neon = ['neon', 'neonrich'];
const _methane = ['methane', 'methanerich'];
const _sulfur = ['sulphurdioxide', 'sulfurdioxide'];
const _carbon = ['carbondioxide', 'carbondioxiderich'];
const _carbonSulfur = [..._carbon, ..._sulfur];
const _waterVolcanism = ['water'];
const _carbonVolcanism = ['carbon', 'methane'];
const _nitrogenVolcanism = ['nitrogen', 'ammonia'];
const _rockVolcanism = ['silicate', 'iron', 'rocky'];

// Habitat observations from Deep Space Network, see doc/deep-space-network.md.
// Each rule combines planet properties available in the local journal.
const _habitats = [
  _Habitat(['Fumerola Aquatis'], volcanism: _waterVolcanism, maxGravity: _lowG),
  _Habitat(
    ['Fumerola Carbosis'],
    volcanism: _carbonVolcanism,
    maxGravity: _lowG,
  ),
  _Habitat(['Fumerola Extremus'], volcanism: _rockVolcanism, maxGravity: _lowG),
  _Habitat(
    ['Fumerola Nitris'],
    volcanism: _nitrogenVolcanism,
    maxGravity: _lowG,
  ),
  _Habitat(
    ['Bacterium Tela'],
    volcanism: ['helium', 'iron', 'silicate', 'ammonia'],
  ),
  _Habitat(['Bacterium Nebulus'], atmospheres: ['helium']),
  _Habitat(['Fonticulua Segmentatus'], atmospheres: _neon, maxGravity: _lowG),
  _Habitat(['Bacterium Acies'], atmospheres: _neon),
  _Habitat(
    ['Bacterium Verrata'],
    atmospheres: _neon,
    volcanism: _waterVolcanism,
  ),
  _Habitat(
    ['Bacterium Omentum'],
    atmospheres: _neon,
    volcanism: _nitrogenVolcanism,
  ),
  _Habitat(
    ['Bacterium Scopulum'],
    atmospheres: _neon,
    volcanism: _carbonVolcanism,
  ),
  _Habitat(['Bacterium Vesicula'], atmospheres: _argon),
  _Habitat(
    ['Fonticulua Campestris'],
    atmospheres: ['argon'],
    planets: _ice,
    maxGravity: _lowG,
  ),
  _Habitat(
    ['Fonticulua Upupam'],
    atmospheres: ['argonrich'],
    planets: _ice,
    maxGravity: _lowG,
  ),
  _Habitat(['Fungoida Bullarum'], atmospheres: _argon, maxGravity: _lowG),
  _Habitat(
    ['Osseus Pumice'],
    atmospheres: [..._argon, ..._methane],
    maxGravity: _lowG,
  ),
  _Habitat(
    ['Tussock Capillum'],
    atmospheres: [..._argon, ..._methane],
    planets: _rock,
    maxGravity: _lowG,
  ),
  _Habitat(['Bacterium Bullaris'], atmospheres: _methane),
  _Habitat(
    ['Fonticulua Digitos'],
    atmospheres: _methane,
    planets: _ice,
    maxGravity: _lowG,
  ),
  _Habitat(['Fungoida Setisis'], atmospheres: _methane, maxGravity: _lowG),
  _Habitat(['Bacterium Informem'], atmospheres: ['nitrogen']),
  _Habitat(['Concha Biconcavis'], atmospheres: ['nitrogen'], maxGravity: _lowG),
  _Habitat(
    ['Fonticulua Lapida'],
    atmospheres: ['nitrogen'],
    planets: _ice,
    maxGravity: _lowG,
  ),
  _Habitat(['Bacterium Volu'], atmospheres: ['oxygen']),
  _Habitat(
    ['Fonticulua Fluctus'],
    atmospheres: ['oxygen'],
    planets: _ice,
    maxGravity: _lowG,
  ),
  _Habitat(
    ['Stratum Tectonicas'],
    atmospheres: ['oxygen', ..._ammonia, ..._carbon, ..._water, ..._sulfur],
    planets: _metal,
    minTemp: 165,
  ),
  _Habitat(['Bacterium Alcyoneum'], atmospheres: _ammonia, planets: _rockMetal),
  _Habitat(
    [
      'Aleoida Laminiae',
      'Aleoida Spica',
      'Cactoida Lapis',
      'Cactoida Peperatis',
      'Concha Aureolas',
      'Fungoida Setisis',
      'Osseus Spiralis',
    ],
    atmospheres: _ammonia,
    planets: _rockMetal,
    maxGravity: _lowG,
  ),
  _Habitat(
    [
      'Frutexa Flabellum',
      'Frutexa Flammasis',
      'Tussock Catena',
      'Tussock Cultro',
      'Tussock Divisa',
    ],
    atmospheres: _ammonia,
    planets: _rock,
    maxGravity: _lowG,
  ),
  _Habitat(
    ['Frutexa Metallicum'],
    atmospheres: [..._ammonia, ..._carbon],
    planets: _metal,
    maxGravity: _lowG,
  ),
  _Habitat(
    ['Tubus Rosarium'],
    atmospheres: _ammonia,
    planets: _rock,
    maxGravity: _tubusG,
  ),
  _Habitat(
    ['Tubus Sororibus'],
    atmospheres: _ammonia,
    planets: _metal,
    maxGravity: _tubusG,
  ),
  _Habitat(
    ['Stratum Laminamus'],
    atmospheres: _ammonia,
    planets: _rock,
    minTemp: 165,
  ),
  _Habitat(
    ['Stratum Paleas'],
    atmospheres: [..._ammonia, ..._carbon, ..._water],
    planets: _rock,
    minTemp: 165,
  ),
  _Habitat(['Bacterium Aurasus'], atmospheres: _carbon, planets: _rockMetal),
  _Habitat(
    [
      'Concha Labiata',
      'Frutexa Acus',
      'Frutexa Fera',
      'Tussock Propagito',
      'Tussock Pennatis',
    ],
    atmospheres: _carbon,
    planets: _rock,
    maxGravity: _lowG,
  ),
  _Habitat(
    ['Concha Labiata'],
    atmospheres: _carbon,
    planets: _metal,
    maxGravity: _lowG,
    maxTemp: 190,
  ),
  _Habitat(
    ['Tussock Pennata'],
    atmospheres: _carbon,
    planets: _rock,
    maxGravity: _lowG,
    minTemp: 145,
    maxTemp: 155,
  ),
  _Habitat(
    ['Tussock Ventusa'],
    atmospheres: _carbon,
    planets: _rock,
    maxGravity: _lowG,
    minTemp: 155,
    maxTemp: 160,
  ),
  _Habitat(
    ['Tussock Ignis'],
    atmospheres: _carbon,
    planets: _rock,
    maxGravity: _lowG,
    minTemp: 160,
    maxTemp: 170,
  ),
  _Habitat(
    ['Tussock Serrati'],
    atmospheres: _carbon,
    planets: _rock,
    maxGravity: _lowG,
    minTemp: 170,
    maxTemp: 175,
  ),
  _Habitat(
    ['Tussock Albata'],
    atmospheres: _carbon,
    planets: _rock,
    maxGravity: _lowG,
    minTemp: 175,
    maxTemp: 180,
  ),
  _Habitat(
    ['Aleoida Arcus'],
    atmospheres: _carbon,
    planets: _rockMetal,
    maxGravity: _lowG,
    minTemp: 175,
    maxTemp: 180,
  ),
  _Habitat(
    ['Aleoida Coronamus', 'Osseus Fractus'],
    atmospheres: _carbon,
    planets: _rockMetal,
    maxGravity: _lowG,
    minTemp: 180,
    maxTemp: 190,
  ),
  _Habitat(
    ['Tussock Caputus'],
    atmospheres: _carbon,
    planets: _rock,
    maxGravity: _lowG,
    minTemp: 180,
    maxTemp: 190,
  ),
  _Habitat(
    [
      'Cactoida Cortexum',
      'Cactoida Pullulanta',
      'Concha Renibus',
      'Fungoida Gelata',
      'Fungoida Stabitis',
      'Osseus Cornibus',
    ],
    atmospheres: _carbon,
    planets: _rockMetal,
    maxGravity: _lowG,
    minTemp: 180,
    maxTemp: 195,
  ),
  _Habitat(
    ['Aleoida Gravis', 'Osseus Pellebantus'],
    atmospheres: _carbon,
    planets: _rockMetal,
    maxGravity: _lowG,
    minTemp: 190,
    maxTemp: 195,
  ),
  _Habitat(
    ['Tussock Triticum'],
    atmospheres: _carbon,
    planets: _rock,
    maxGravity: _lowG,
    minTemp: 190,
    maxTemp: 195,
  ),
  _Habitat(
    ['Tubus Cavas', 'Tubus Compagibus', 'Tubus Conifer'],
    atmospheres: _carbon,
    planets: _rock,
    maxGravity: _tubusG,
    minTemp: 160,
    maxTemp: 190,
  ),
  _Habitat(
    ['Tubus Sororibus'],
    atmospheres: _carbon,
    planets: _metal,
    maxGravity: _tubusG,
    minTemp: 160,
    maxTemp: 190,
  ),
  _Habitat(
    ['Clypeus Lacrimam', 'Clypeus Margaritus'],
    atmospheres: _carbon,
    planets: _rockMetal,
    maxGravity: _lowG,
    minTemp: 190,
  ),
  _Habitat(
    ['Clypeus Speculumi'],
    atmospheres: _carbon,
    planets: _rockMetal,
    maxGravity: _lowG,
    minTemp: 190,
    minDistance: 2500,
  ),
  _Habitat(
    ['Stratum Excutitus', 'Stratum Limaxus'],
    atmospheres: _carbonSulfur,
    planets: _rock,
    minTemp: 165,
    maxTemp: 190,
  ),
  _Habitat(
    ['Stratum Frigus', 'Stratum Cucumisis'],
    atmospheres: _carbonSulfur,
    planets: _rock,
    minTemp: 190,
  ),
  _Habitat(['Bacterium Cerbrus'], atmospheres: [..._water, ..._sulfur]),
  _Habitat(
    [
      'Cactoida Vermis',
      'Clypeus Lacrimam',
      'Clypeus Margaritus',
      'Concha Renibus',
      'Fungoida Gelata',
      'Fungoida Stabitis',
      'Osseus Discus',
    ],
    atmospheres: _water,
    planets: _rockMetal,
    maxGravity: _lowG,
  ),
  _Habitat(
    ['Clypeus Speculumi'],
    atmospheres: _water,
    planets: _rockMetal,
    maxGravity: _lowG,
    minDistance: 2500,
  ),
  _Habitat(
    ['Frutexa Sponsae', 'Tussock Virgam'],
    atmospheres: _water,
    planets: _rock,
    maxGravity: _lowG,
  ),
  _Habitat(
    ['Recepta Umbrux'],
    atmospheres: _sulfur,
    planets: [..._ice, ..._rockMetal],
    maxGravity: _lowG,
  ),
  _Habitat(
    ['Recepta Conditivus'],
    atmospheres: _sulfur,
    planets: _ice,
    maxGravity: _lowG,
  ),
  _Habitat(
    ['Recepta Deltahedronix'],
    atmospheres: _sulfur,
    planets: _rockMetal,
    maxGravity: _lowG,
  ),
  _Habitat(
    ['Frutexa Collum', 'Tussock Stigmasis'],
    atmospheres: _sulfur,
    planets: _rock,
    maxGravity: _lowG,
  ),
  _Habitat(
    ['Stratum Araneamus'],
    atmospheres: _sulfur,
    planets: _rock,
    minTemp: 165,
  ),
];
