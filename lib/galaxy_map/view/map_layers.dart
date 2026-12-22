import 'dart:math' as math;

import 'package:edna/camera/gallery.dart' show GalleryEntry;
import 'package:edna/carrier/carrier_tracker.dart' show CarrierJumpPlan;
import 'package:edna/galaxy_map/fleet_locations.dart';
import 'package:edna/galaxy_map/galaxy_cells.dart';
import 'package:edna/galaxy_map/galaxy_model.dart';
import 'package:edna/galaxy_map/galaxy_stars.dart';
import 'package:edna/galaxy_map/landmarks.dart';
import 'package:edna/galaxy_map/service_search.dart';
import 'package:edna/galaxy_map/view/camera.dart' show GalaxyPoint;
import 'package:edna/galaxy_map/view/map_pin.dart';
import 'package:edna/galaxy_map/view/nebulae.dart';
import 'package:edna/galaxy_map/view/regions.dart';
import 'package:edna/l10n/dates.dart' show formatDateTime;
import 'package:edna/l10n/numbers.dart';
import 'package:edna/l10n/tr.dart';
import 'package:material_ui/material_ui.dart';

/// Colours are part of the map legend, independent of the HUD palette.
enum MapLayer {
  route(Icons.route_outlined, 0xffffac54),
  history(Icons.history, 0xffffffff),
  screenshots(Icons.photo_library_outlined, 0xffff6fd8),
  regions(Icons.public, 0xfff3dfb6),
  volumes(Icons.blur_on, 0xffc7a6fa),
  nebulae(Icons.cloud_outlined, 0xffe6a3ff),
  carrier(null, mapPinOrange),
  ships(Icons.navigation_outlined, 0xff9edbff),
  ruins(Icons.change_history, 0xff5fe6ff),
  structures(Icons.details, 0xff729fff),
  beacons(Icons.cell_tower, 0xffab9bff),
  thargoids(Icons.filter_vintage_outlined, 0xffb6f558),
  giants(Icons.language, 0xff60efad),
  phenomena(Icons.auto_awesome_outlined, 0xffffcf86),
  outposts(Icons.hub_outlined, 0xffffb398),
  stellar(Icons.light_mode_outlined, 0xffffedaa),
  planetary(Icons.public, 0xff7ddedf),
  sights(Icons.camera_alt_outlined, 0xfffba6bf),
  colonies(Icons.flag_outlined, 0xffff7a7a);

  const MapLayer(this.glyph, this._rgb);
  final IconData? glyph;
  final int _rgb;
  Color get color => Color(_rgb);

  Widget icon({double? size, bool destination = false}) => this == carrier
      ? CustomPaint(
          size: Size.square(size ?? 18),
          painter: FleetCarrierGlyph(destination: destination),
        )
      : Icon(glyph, color: color, size: size);

  bool get fleet => this == ships || this == carrier;
  bool get hasPlaces => this != route && this != history && this != regions;
  bool get community =>
      hasPlaces &&
      !fleet &&
      this != volumes &&
      this != colonies &&
      this != screenshots;

  String get label => switch (this) {
    route => tr('Nav Route'),
    history => tr('Flight history'),
    screenshots => tr('Screenshots'),
    regions => tr('Codex regions'),
    ships => tr('Stored ships'),
    carrier => tr('Fleet Carrier'),
    ruins => tr('Guardian ruins'),
    structures => tr('Guardian structures'),
    beacons => tr('Guardian beacons'),
    thargoids => tr('Thargoid structures'),
    volumes => tr('3D nebulae'),
    nebulae => tr('Nebula markers'),
    giants => tr('Green gas giants'),
    phenomena => tr('Notable stellar phenomena'),
    outposts => tr('Deep space outposts'),
    sights => tr('Sights and scenery'),
    stellar => tr('Stellar features'),
    planetary => tr('Planetary features'),
    colonies => tr('Colonies'),
  };
}

typedef MapPlace = ({
  MapLayer layer,
  String title,
  String system,
  GalaxySystem? star,
  int? gecId,
  DateTime? departure,
  int? screenshots,
});

/// A single pick target even for multiple sites or ships at the same star.
final class MapMarker {
  MapMarker(this.star);
  final GalaxySystem star;
  final List<MapPlace> places = [];
  MapLayer get layer => places.first.layer;
  bool get isDestination => places.first.departure != null;

  /// The screenshots taken here, while their layer is shown.
  MapPlace? get screenshots =>
      places.where((p) => p.layer == MapLayer.screenshots).firstOrNull;

  String caption({required bool selected, String? countdown}) {
    if (layer.fleet && !selected) {
      final count = places.length;
      return count == 1
          ? places.first.title
          : '${places.first.title}  +${count - 1}';
    }
    return [
      for (final p in places) ...[
        if (p.layer.fleet || p.layer == MapLayer.nebulae || p.gecId != null)
          p.title
        else
          '${p.layer.label}  ${p.title}',
        if (p.departure != null) ?countdown,
      ],
    ].join(layer.fleet ? '\n' : ' · ');
  }
}

/// Holds resolved addresses for this map. Camera movement never queries them.
final class MapLayers {
  MapLayers([this._search]);

  /// How many colonies one question to Spansh asks for.
  static const colonyCount = 100;

  Set<MapLayer> enabled = {
    MapLayer.route,
    MapLayer.volumes,
    MapLayer.ships,
    MapLayer.carrier,
  };
  GalaxyRegions? _regions;
  GalaxyRegions? get regions =>
      enabled.contains(MapLayer.regions) ? _regions : null;
  NebulaAtlas? _atlas;
  bool get _showVolumes => enabled.contains(MapLayer.volumes);
  bool get _needsCatalogue => _showVolumes || enabled.any((l) => l.community);
  NebulaAtlas? get atlas => _showVolumes ? _atlas : null;
  Map<String, Nebula> nebulae = const {};
  List<Landmark>? _catalogue;
  final _stars = <String, GalaxySystem>{};
  final _cells = <int, Set<String>>{};
  final _dirty = <String>{};
  final _unlocated = <String>{};
  String? _destinationName;
  GalaxySystem? _namedDestination;
  bool _lookupDestination = false;
  Map<String, MapMarker> markers = const {};

  /// What selecting a system lists: its [markers], and the player's ships
  /// and carrier there also while their layers are not drawn - the layers
  /// only decide what the map shows.
  Map<String, MapMarker> selectable = const {};
  Map<MapLayer, List<MapPlace>> listings = const {};
  DateTime? get carrierDeparture =>
      listings[MapLayer.carrier]?.map((p) => p.departure).nonNulls.firstOrNull;
  bool failed = false;

  /// Where the colonies are wanted: around the commander and where the
  /// camera rests. See [lookForColonies].
  GalaxyPoint? commander;

  /// Whether the player lets the server ask Spansh for colonies, see
  /// `EdnaAppSettings.spanshColonies`. Without, the layer is not offered.
  bool coloniesAllowed = false;
  bool get showColonies =>
      coloniesAllowed && enabled.contains(MapLayer.colonies);
  GalaxyPoint? _looking;
  final ServiceSearch? _search;

  /// The answers of Spansh, the latest last. Each knows every colony within
  /// [radius] of [at], so points well inside need no new question.
  final List<({GalaxyPoint at, double radius, List<ServiceResult> colonies})>
  _colonyAnswers = [];

  /// How many answers are kept, the oldest are forgotten.
  static const colonyAnswers = 8;

  /// When Spansh was last asked for colonies, see [colonyInterval].
  DateTime? coloniesAskedAt;

  /// The camera asks no more often than this: in the bubble, the 100 nearest
  /// colonies reach only some 30 ly.
  static const colonyInterval = Duration(seconds: 10);

  /// Look for colonies around [at], where the camera came to rest.
  void lookForColonies(final GalaxyPoint at) => _looking = at;

  /// Why the last question for colonies found no answer, neither from
  /// Spansh nor from the cache; `null` once one was answered.
  Object? coloniesError;

  /// The points asked about in vain, and when: not asked again for
  /// [colonyRetry], so that the other points and layers still load.
  final Map<GalaxyPoint, DateTime> _colonyMisses = {};
  static const colonyRetry = Duration(minutes: 1);

  /// Rounded, so that coming back finds the cached answer.
  static GalaxyPoint _grid(final GalaxyPoint p) => (
    x: (p.x / 10).round() * 10.0,
    y: (p.y / 10).round() * 10.0,
    z: (p.z / 10).round() * 10.0,
  );

  Iterable<GalaxyPoint> get _uncoveredColonies sync* {
    if (!showColonies) return;
    final now = DateTime.now();
    _colonyMisses.removeWhere((_, at) => now.difference(at) >= colonyRetry);
    for (final point in [?commander, ?_looking]) {
      final at = _grid(point);
      if (_colonyMisses.containsKey(at)) continue;
      // Within half the radius, at least the nearest half is known.
      if (!_colonyAnswers.any((a) => _distance(a.at, at) <= a.radius / 2)) {
        yield at;
      }
    }
  }

  static double _distance(final GalaxyPoint a, final GalaxyPoint b) {
    final (dx, dy, dz) = (a.x - b.x, a.y - b.y, a.z - b.z);
    return math.sqrt(dx * dx + dy * dy + dz * dz);
  }

  bool get needsLoad =>
      (enabled.contains(MapLayer.regions) && _regions == null) ||
      (_showVolumes && _atlas == null) ||
      (_needsCatalogue && _catalogue == null) ||
      _uncoveredColonies.isNotEmpty ||
      // The fleet is listed for a selected system whatever is drawn.
      _dirty.isNotEmpty ||
      _lookupDestination;

  /// How many screenshots do not say in which system they were taken.
  int unplacedScreenshots = 0;

  void invalidate(final Set<int> cells) {
    for (final id in cells) {
      final addresses = _cells[id];
      if (addresses != null) _dirty.addAll(addresses);
    }
    // A ship's system can acquire coordinates after StoredShips arrived.
    _dirty.addAll(_unlocated);
    if (_destinationName != null) {
      final star = _namedDestination;
      _lookupDestination |=
          star == null || cells.contains(galaxyCell(star.x, star.y, star.z));
    }
  }

  Future<void> load(final GalaxyStars db) async {
    failed = false;
    if (enabled.contains(MapLayer.regions)) {
      _regions ??= await GalaxyRegions.load();
    }
    if (_needsCatalogue && _catalogue == null) {
      final entries = await loadLandmarks();
      final stars = await db.landmarks();
      _catalogue = entries;
      for (final star in stars) {
        _stars[star.addressKey!] = star;
      }
    }
    if (_showVolumes) _atlas ??= await NebulaAtlas.load();
    if (_lookupDestination) {
      final name = _destinationName!;
      _lookupDestination = false;
      try {
        final star = await db.byName(name, unique: true);
        if (_destinationName == name) _namedDestination = star;
      } catch (_) {
        if (_destinationName == name) _lookupDestination = true;
        rethrow;
      }
    }
    if (_dirty.isNotEmpty) {
      final addresses = _dirty.toList();
      _dirty.clear();
      final List<GalaxySystem> stars;
      try {
        stars = await db.byAddresses(addresses);
      } catch (_) {
        _dirty.addAll(addresses);
        rethrow;
      }
      for (final address in addresses) {
        _stars.remove(address);
      }
      for (final star in stars) {
        _stars[star.addressKey!] = star;
      }
    }
    _cells.clear();
    void track(GalaxySystem star) {
      final cell = galaxyCell(star.x, star.y, star.z);
      if (cell != null) (_cells[cell] ??= {}).add(star.addressKey!);
    }

    for (final star in _stars.values) {
      track(star);
    }
    // For incomplete rows, watch the cell that should receive a position.
    for (final entry in _catalogue ?? const <Landmark>[]) {
      if (!_stars.containsKey(entry.reference.addressKey)) {
        track(entry.reference);
      }
    }
    // Last, so that Spansh failing leaves the other layers loaded.
    // One at a time: an answer for the commander may cover the camera too.
    // A failure is shown with the layer, not as a failure of all layers.
    for (
      var at = _uncoveredColonies.firstOrNull;
      at != null;
      at = _uncoveredColonies.firstOrNull
    ) {
      coloniesAskedAt = DateTime.now();
      final List<ServiceResult> colonies;
      try {
        // An outdated answer is taken when Spansh cannot be reached, see
        // `RemoteData.get`; this fails only when there is none either.
        colonies = await (_search ?? ServiceSearch()).find(
          ServiceQuery.around(ServiceKind.colony, at, size: colonyCount),
        );
      } on Object catch (error) {
        _colonyMisses[at] = DateTime.now();
        coloniesError = error;
        continue;
      }
      coloniesError = null;
      _colonyAnswers.add((
        at: at,
        radius: colonies.length < colonyCount
            ? double.infinity
            : colonies.last.distanceLy,
        colonies: colonies,
      ));
      if (_colonyAnswers.length > colonyAnswers) _colonyAnswers.removeAt(0);
    }
  }

  /// Rebuild only on changes to the enabled layers, fleet or data.
  void rebuild(
    final List<FleetLocation> fleet, {
    bool refreshFleet = false,
    CarrierJumpPlan? carrierJump,
    List<GalleryEntry> screenshots = const [],
  }) {
    final grouped = <MapLayer, List<MapPlace>>{};
    final visible = <String, MapMarker>{};
    final hidden = <String, MapMarker>{};
    final clouds = <String, Nebula>{};
    _unlocated.clear();
    final jump = enabled.contains(MapLayer.carrier) ? carrierJump : null;
    final name = jump?.address == null ? jump?.system : null;
    if (name != _destinationName) {
      _destinationName = name;
      _namedDestination = null;
      _lookupDestination = name != null;
    }

    void add(
      MapLayer layer,
      String title,
      String name,
      String? address, {
      int? gecId,
      DateTime? departure,
      GalaxySystem? at,
      int? screenshots,
      bool shown = true,
    }) {
      final star =
          at ??
          (departure != null && address == null
              ? _namedDestination
              : _stars[address]);
      final place = (
        layer: layer,
        title: title,
        system: star?.name ?? name,
        star: star,
        gecId: gecId,
        departure: departure,
        screenshots: screenshots,
      );
      if (!shown) {
        if (star != null) {
          (hidden[star.addressKey!] ??= MapMarker(star)).places.add(place);
        } else if (address != null) {
          _unlocated.add(address);
        }
        return;
      }
      (grouped[layer] ??= []).add(place);
      if (layer == MapLayer.volumes) {
        if (star != null) {
          final cloud = atlas?.resolve(star, title);
          if (cloud != null) clouds[address!] = cloud;
        }
      } else if (star != null) {
        final places = (visible[star.addressKey!] ??= MapMarker(star)).places;
        // A pending intra-system jump takes precedence over the carrier
        // itself, which in turn takes precedence over any ships on board.
        if (layer == MapLayer.carrier &&
            (places.isEmpty || places.first.departure == null)) {
          places.insert(0, place);
        } else {
          places.add(place);
        }
      } else if ((layer.fleet || layer == MapLayer.screenshots) &&
          address != null) {
        _unlocated.add(address);
      }
    }

    for (final item in fleet) {
      final layer = item.carrier ? MapLayer.carrier : MapLayer.ships;
      if (refreshFleet &&
          item.address != null &&
          !_stars.containsKey(item.address)) {
        _dirty.add(item.address!);
      }
      add(
        layer,
        [item.label, ?item.station].join(' · '),
        item.system,
        item.address,
        shown: enabled.contains(layer),
      );
    }
    if (jump != null) {
      final address = jump.address;
      if (refreshFleet && address != null && !_stars.containsKey(address)) {
        _dirty.add(address);
      }
      add(
        MapLayer.carrier,
        tr('Fleet Carrier Destination'),
        jump.system,
        address,
        departure: jump.departure,
      );
    }
    if (_catalogue != null && _needsCatalogue) {
      for (final entry in _catalogue!) {
        final layer = MapLayer.values.byName(entry.category);
        final system = entry.reference;
        if (layer == MapLayer.nebulae && atlas != null) {
          add(
            MapLayer.volumes,
            entry.title,
            system.name,
            system.addressKey,
            gecId: entry.gecId,
          );
        }
        if (!enabled.contains(layer)) continue;
        add(
          layer,
          entry.title,
          system.name,
          system.addressKey,
          gecId: entry.gecId,
        );
      }
    }
    if (showColonies) {
      final colonies = {
        for (final answer in _colonyAnswers)
          for (final colony in answer.colonies) colony.system: colony,
      };
      for (final colony in colonies.values) {
        final at = colony.location;
        add(
          MapLayer.colonies,
          [
            ?colony.faction,
            if (colony.population != null)
              tr('{count} inhabitants', {
                'count': formatNumber(colony.population!),
              }),
          ].join(' · '),
          colony.system,
          at?.addressKey,
          at: at,
        );
      }
    }
    if (enabled.contains(MapLayer.screenshots)) {
      final systems = <String, List<GalleryEntry>>{};
      unplacedScreenshots = 0;
      for (final shot in screenshots) {
        final address = shot.systemAddress;
        if (address == null) {
          unplacedScreenshots++;
        } else {
          (systems[address] ??= []).add(shot);
        }
      }
      for (final MapEntry(key: address, value: shots) in systems.entries) {
        if (refreshFleet && !_stars.containsKey(address)) _dirty.add(address);
        final latest = shots
            .map((s) => s.at)
            .reduce((a, b) => a.isAfter(b) ? a : b);
        final time = formatDateTime(latest);
        add(
          MapLayer.screenshots,
          shots.length == 1
              ? time
              : tr('{count}, latest {time}', {
                  'count': shots.length,
                  'time': time,
                }),
          shots.first.system ?? address,
          address,
          screenshots: shots.length,
        );
      }
    }
    nebulae = clouds.isEmpty ? const {} : clouds;
    markers = visible;
    selectable = hidden.isEmpty
        ? visible
        : {
            ...visible,
            for (final MapEntry(key: address, value: marker) in hidden.entries)
              address: MapMarker(marker.star)
                ..places.addAll([
                  ...?visible[address]?.places,
                  ...marker.places,
                ]),
          };
    listings = grouped;
  }
}
