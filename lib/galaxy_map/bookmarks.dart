import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:edna/network/response_cache.dart' show ednaDataFile;
import 'package:flutter/foundation.dart' show kIsWeb;

/// What a bookmark points at.
enum BookmarkKind {
  system,

  /// A planet, moon or star: [Bookmark.body] and [Bookmark.bodyId].
  body,

  /// A ring or belt of a body, by its name in [Bookmark.body].
  ring,

  /// A station, outpost or planetary port, by [Bookmark.marketId].
  station,

  /// A settlement of Odyssey, by [Bookmark.marketId].
  settlement,

  /// A colonisation construction site, by [Bookmark.marketId]: it keeps it
  /// when it is finished and renamed.
  constructionSite,

  /// A position on the surface of [Bookmark.body].
  surface,

  /// A species, [Bookmark.detail], on [Bookmark.body]; where it was found
  /// if bookmarked there.
  organic,

  /// An entry of the codex, [Bookmark.detail], where it was logged.
  codex;

  /// Kept by the market id, as stations are renamed.
  bool get isStation =>
      this == station || this == settlement || this == constructionSite;
}

/// How many categories bookmarks are sorted into: fixed, the player may
/// only rename them, see [BookmarkStore.categories].
const int bookmarkCategoryCount = 8;

/// A place the player wants to find again: where it is, an optional
/// [comment] of the player and one of the [bookmarkCategoryCount]
/// categories.
class Bookmark {
  const Bookmark({
    required this.id,
    required this.systemAddress,
    this.type,
    this.system,
    this.station,
    this.marketId,
    this.body,
    this.bodyId,
    this.detail,
    this.latitude,
    this.longitude,
    this.planetRadius,
    this.customName,
    this.comment,
    this.category = 0,
  });

  final String id;
  final String systemAddress;

  /// The name of the system, `null` for an old bookmark whose system was
  /// not found again, see [BookmarkStore.systemName].
  final String? system;
  final String? station;

  /// The `MarketID` of a station, settlement or construction site.
  final int? marketId;
  final String? body;

  /// The `BodyID` of [body] within its system.
  final int? bodyId;

  /// The species of an organic find, the name of a codex entry.
  final String? detail;

  /// Surface bookmarks: the position on [body], in degrees.
  final double? latitude;
  final double? longitude;

  /// Meters, to measure distances on the surface.
  final double? planetRadius;

  /// A title chosen by the player, independent of the destination.
  final String? customName;
  final String? comment;

  /// 0 to [bookmarkCategoryCount] - 1.
  final int category;

  /// What it points at, as stored; see [kind].
  final BookmarkKind? type;

  /// [type], or for bookmarks of before kinds what they hold tells.
  BookmarkKind get kind =>
      type ??
      (hasPosition
          ? BookmarkKind.surface
          : station != null
          ? BookmarkKind.station
          : BookmarkKind.system);

  /// Whether it is a spot on a surface, see [nearBookmarks].
  bool get hasPosition => latitude != null && longitude != null;

  /// Match the object even if the bookmark or the facility was renamed.
  bool sameDestination(Bookmark other) {
    if (kind.isStation) {
      return other.kind.isStation &&
          marketId != null &&
          marketId == other.marketId;
    }
    if (kind != other.kind || systemAddress != other.systemAddress) {
      return false;
    }
    if (kind == BookmarkKind.system) return true;
    if (detail != other.detail) return false;
    if (kind == BookmarkKind.codex) return bodyId == other.bodyId;
    if (bodyId != null && other.bodyId != null
        ? bodyId != other.bodyId
        : body != other.body) {
      return false;
    }
    // A species on a body and a sample at a particular spot are distinct.
    if (kind == BookmarkKind.surface || kind == BookmarkKind.organic) {
      return latitude == other.latitude && longitude == other.longitude;
    }
    return true;
  }

  Bookmark copyWith({
    final String? system,
    final String? customName,
    final String? comment,
    final bool clearComment = false,
    final int? category,
  }) => Bookmark(
    id: id,
    type: type,
    systemAddress: systemAddress,
    system: system ?? this.system,
    station: station,
    marketId: marketId,
    body: body,
    bodyId: bodyId,
    detail: detail,
    latitude: latitude,
    longitude: longitude,
    planetRadius: planetRadius,
    customName: _text(customName) ?? this.customName,
    comment: clearComment ? null : comment ?? this.comment,
    category: category ?? this.category,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'type': ?type?.name,
    'systemAddress': systemAddress,
    'systemName': ?system,
    'station': ?station,
    'marketId': ?marketId,
    'body': ?body,
    'bodyId': ?bodyId,
    'detail': ?detail,
    'lat': ?latitude,
    'lon': ?longitude,
    'radius': ?planetRadius,
    'customName': ?customName,
    'comment': ?comment,
    if (category != 0) 'category': category,
  };

  /// Reads a bookmark; one of before comments and categories had a `name`:
  /// the system's for one made on the galaxy map, else what the player
  /// typed or the system's - kept as the comment until [BookmarkStore.systemName]
  /// tells them apart.
  static Bookmark? tryFromJson(final Object? json) {
    if (json is! Map ||
        json['id'] is! String ||
        json['type'] == 'carrier' ||
        json.containsKey('system') ||
        json.containsKey('pos') ||
        json['systemAddress'] is! String ||
        !bookmarkAddressPattern.hasMatch(json['systemAddress'] as String)) {
      return null;
    }
    final id = json['id'] as String;
    final name = _text(json['name']);
    final fromMap = id.startsWith('system:');
    final category = json['category'];
    return Bookmark(
      id: id,
      type: BookmarkKind.values.asNameMap()[json['type']],
      systemAddress: json['systemAddress'] as String,
      system: _text(json['systemName']) ?? (fromMap ? name : null),
      station: json['station'] as String?,
      marketId: (json['marketId'] as num?)?.toInt(),
      body: json['body'] as String?,
      bodyId: (json['bodyId'] as num?)?.toInt(),
      detail: _text(json['detail']),
      latitude: (json['lat'] as num?)?.toDouble(),
      longitude: (json['lon'] as num?)?.toDouble(),
      planetRadius: (json['radius'] as num?)?.toDouble(),
      customName: _text(json['customName']),
      comment:
          _text(json['comment']) ??
          _text(json['note']) ??
          (fromMap || json.containsKey('systemName') ? null : name),
      category:
          category is int && category >= 0 && category < bookmarkCategoryCount
          ? category
          : 0,
    );
  }

  static List<Bookmark> listFromJson(final Object? json) => [
    if (json is List)
      for (final j in json) ?tryFromJson(j),
  ];
}

String? _text(final Object? value) {
  final text = value is String ? value.trim() : '';
  return text.isEmpty ? null : text;
}

/// The names the player gave the categories, `null` where they kept the
/// default one ("Category #1", ...): always [bookmarkCategoryCount] long.
List<String?> bookmarkCategoriesFromJson(final Object? json) => [
  for (var i = 0; i < bookmarkCategoryCount; i++)
    json is List && i < json.length ? _text(json[i]) : null,
];

/// What a station the player docked at is, by the `StationType` and the
/// name the journal gives.
BookmarkKind? stationBookmarkKind(final String? type, final String? name) =>
    switch (type) {
      'FleetCarrier' || 'SquadronCarrier' => null,
      'OnFootSettlement' => BookmarkKind.settlement,
      _
          when (type ?? '').contains('Construction') ||
              (name ?? '').contains('Construction Site') =>
        BookmarkKind.constructionSite,
      _ => BookmarkKind.station,
    };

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
    if (!b.hasPosition ||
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

/// The bookmarks of the player and the names of their categories, kept in
/// a JSON file: `{"bookmarks": [...], "categories": [...]}`, or a list of
/// bookmarks as before there were categories.
///
/// The only place which reads or writes that file, on the instance which has
/// it. The app has one, [instance], used by `SessionStorage` alone: pages and
/// clients ask it through `BookmarkCommands`. What is asked for goes one after
/// the other, each time over what the file says then.
class BookmarkStore {
  BookmarkStore([this._file]);

  static final BookmarkStore instance = BookmarkStore(
    kIsWeb ? null : ednaDataFile('bookmarks.json'),
  );

  /// Where the bookmarks are kept, `null` to keep them in memory only.
  final File? _file;

  /// The name of a system by its address, for bookmarks of before they kept
  /// it: they get it where it is known; their old name stays as the comment
  /// unless it was just that. Set where `galaxy.db` is.
  Future<String?> Function(String address)? systemName;

  final List<Bookmark> _list = [];
  List<String?> _categories = bookmarkCategoriesFromJson(null);
  Future<void> _last = Future.value();

  List<Bookmark> get bookmarks => List.unmodifiable(_list);

  /// See [bookmarkCategoriesFromJson].
  List<String?> get categories => List.unmodifiable(_categories);

  Future<T> _queued<T>(final Future<T> Function() change) {
    final result = _last.then((_) async {
      await _read();
      return change();
    });
    // One which failed does not stop the next.
    _last = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Reads the file.
  Future<void> load() => _queued(() async {});

  Future<void> _read() async {
    final f = _file;
    if (f == null || !f.existsSync()) return;
    try {
      final json = jsonDecode(await f.readAsString());
      _list
        ..clear()
        ..addAll(Bookmark.listFromJson(json is Map ? json['bookmarks'] : json));
      _categories = bookmarkCategoriesFromJson(
        json is Map ? json['categories'] : null,
      );
    } on FormatException {
      // A damaged file is not worth failing for: start empty.
      return;
    }
    final nameOf = systemName;
    if (nameOf == null) return;
    var changed = false;
    for (final (i, b) in _list.indexed) {
      if (b.system != null) continue;
      final name = await nameOf(b.systemAddress);
      if (name == null) continue;
      _list[i] = b.copyWith(
        system: name,
        clearComment: b.comment?.toLowerCase() == name.toLowerCase(),
      );
      changed = true;
    }
    if (changed) await _save(List.of(_list));
  }

  Future<void> _save(
    final List<Bookmark> next, [
    final List<String?>? categories,
  ]) async {
    final f = _file;
    final names = categories ?? _categories;
    if (f != null) {
      await f.parent.create(recursive: true);
      // Written aside and moved, so that a crash leaves the old file whole.
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(
        jsonEncode({
          'bookmarks': [for (final b in next) b.toJson()],
          'categories': names,
        }),
      );
      await tmp.rename(f.path);
    }
    _list
      ..clear()
      ..addAll(next);
    _categories = names;
  }

  /// Adds [bookmark], or replaces the one of its id.
  Future<void> add(final Bookmark bookmark) => _queued(() {
    final next = List.of(_list);
    final at = next.indexWhere((b) => b.id == bookmark.id);
    if (at < 0) {
      next.add(bookmark);
    } else {
      next[at] = bookmark;
    }
    return _save(next);
  });

  /// Replaces the bookmark [id] by what [change] makes of it; returns whether
  /// there is one.
  Future<bool> update(
    final String id,
    final Bookmark Function(Bookmark old) change,
  ) => _queued(() async {
    final at = _list.indexWhere((b) => b.id == id);
    if (at < 0) return false;
    await _save(List.of(_list)..[at] = change(_list[at]));
    return true;
  });

  Future<bool> remove(final String id) => _queued(() async {
    final next = _list.where((b) => b.id != id).toList();
    if (next.length == _list.length) return false;
    await _save(next);
    return true;
  });

  /// Renames the categories, see [bookmarkCategoriesFromJson]: an empty
  /// name is the default one again.
  Future<void> renameCategories(final List<Object?> names) =>
      _queued(() => _save(List.of(_list), bookmarkCategoriesFromJson(names)));
}

/// A request to the server about the bookmarks.
enum BookmarkOp {
  /// Params: optional `comment`, `category` and `kind` (a [BookmarkKind]),
  /// and either `here: true` - with `detail` for a species - or what a page
  /// shows, see `SessionStorage._bookmarkOf`.
  add,

  /// Params: `id`, `comment` (empty for none) and `category`.
  update,

  /// Param `id`.
  remove,

  /// Param `names`: the [bookmarkCategoryCount] names of the categories,
  /// empty for the default.
  categories,
}
