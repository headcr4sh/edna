import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

/// What a bookmark points at.
enum BookmarkKind { system, station, surface }

/// A place the player wants to find again.
class Bookmark {
  const Bookmark({
    required this.id,
    required this.name,
    required this.systemAddress,
    this.station,
    this.body,
    this.latitude,
    this.longitude,
    this.planetRadius,
    this.note,
  });

  final String id;
  final String name;
  final String systemAddress;
  final String? station;
  final String? body;

  /// Surface bookmarks: the position on [body], in degrees.
  final double? latitude;
  final double? longitude;

  /// Meters, to measure distances on the surface.
  final double? planetRadius;
  final String? note;

  BookmarkKind get kind => latitude != null && longitude != null
      ? BookmarkKind.surface
      : station != null
      ? BookmarkKind.station
      : BookmarkKind.system;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'systemAddress': systemAddress,
    'station': ?station,
    'body': ?body,
    'lat': ?latitude,
    'lon': ?longitude,
    'radius': ?planetRadius,
    'note': ?note,
  };

  static Bookmark? tryFromJson(final Object? json) {
    if (json is! Map ||
        json['id'] is! String ||
        json['name'] is! String ||
        json.containsKey('system') ||
        json.containsKey('pos') ||
        json['systemAddress'] is! String ||
        !bookmarkAddressPattern.hasMatch(json['systemAddress'] as String)) {
      return null;
    }
    return Bookmark(
      id: json['id'] as String,
      name: json['name'] as String,
      systemAddress: json['systemAddress'] as String,
      station: json['station'] as String?,
      body: json['body'] as String?,
      latitude: (json['lat'] as num?)?.toDouble(),
      longitude: (json['lon'] as num?)?.toDouble(),
      planetRadius: (json['radius'] as num?)?.toDouble(),
      note: json['note'] as String?,
    );
  }

  static List<Bookmark> listFromJson(final Object? json) => [
    if (json is List)
      for (final j in json) ?tryFromJson(j),
  ];
}

final bookmarkAddressPattern = RegExp(r'^(0|[1-9][0-9]{0,18})$');

/// The distance in meters between two points of a sphere of [radius] meters,
/// along its surface.
double greatCircleMeters(
  final double lat1,
  final double lon1,
  final double lat2,
  final double lon2,
  final double radius,
) {
  double rad(final double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLon = rad(lon2 - lon1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * radius * math.asin(math.min(1, math.sqrt(a)));
}

/// How close to a surface bookmark the player is called "near".
const double nearBookmarkMeters = 5000;

/// The surface bookmarks on [body] within [maxMeters] of the position, with
/// their distance, the nearest first.
List<(Bookmark, double)> nearBookmarks(
  final List<Bookmark> bookmarks, {
  final String? systemAddress,
  required final String? body,
  required final double? latitude,
  required final double? longitude,
  required final double? planetRadius,
  final double maxMeters = nearBookmarkMeters,
}) {
  if (body == null || latitude == null || longitude == null) return const [];
  final found = <(Bookmark, double)>[];
  for (final b in bookmarks) {
    if (b.kind != BookmarkKind.surface ||
        b.body != body ||
        (systemAddress != null && b.systemAddress != systemAddress)) {
      continue;
    }
    final radius = planetRadius ?? b.planetRadius;
    if (radius == null) continue;
    final d = greatCircleMeters(
      latitude,
      longitude,
      b.latitude!,
      b.longitude!,
      radius,
    );
    if (d <= maxMeters) found.add((b, d));
  }
  return found..sort((a, b) => a.$2.compareTo(b.$2));
}

/// The bookmarks of the player, kept in a JSON file.
class BookmarkStore {
  BookmarkStore([this.file]);

  /// Where the bookmarks are kept, `null` to keep them in memory only.
  final File? file;
  final List<Bookmark> _list = [];
  List<Bookmark> get bookmarks => List.unmodifiable(_list);

  Future<void> load() async {
    final f = file;
    if (f == null || !f.existsSync()) return;
    try {
      _list
        ..clear()
        ..addAll(Bookmark.listFromJson(jsonDecode(await f.readAsString())));
    } on FormatException {
      // A damaged file is not worth failing for: start empty.
    }
  }

  Future<void> _save(final List<Bookmark> next) async {
    final f = file;
    if (f != null) {
      await f.parent.create(recursive: true);
      // Written aside and moved, so that a crash leaves the old file whole.
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode([for (final b in next) b.toJson()]));
      await tmp.rename(f.path);
    }
    _list
      ..clear()
      ..addAll(next);
  }

  Future<void> add(final Bookmark bookmark) =>
      _save([..._list.where((b) => b.id != bookmark.id), bookmark]);

  Future<bool> remove(final String id) async {
    final next = _list.where((b) => b.id != id).toList();
    if (next.length == _list.length) return false;
    await _save(next);
    return true;
  }
}

/// A request to the server about the bookmarks.
enum BookmarkOp {
  /// Params: `name`, optional `note`, and either `here: true` or `systemAddress`.
  add,

  /// Param `id`.
  remove,
}
