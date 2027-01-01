import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/galaxy_map/bookmarks.dart';
import 'package:edna/galaxy_map/galaxy_model.dart' show GalaxySystem;
import 'package:edna/network/protocol.dart' show BookmarkRequestMessage;
import 'package:edna/network/shared_block.dart' show SharedBlock;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:edna/player_state/place.dart' show Place;
import 'package:edna/status/session/session_part.dart';
import 'package:edna/system_map/system_body.dart' show SystemMap;
import 'package:flutter/foundation.dart' show visibleForTesting;

/// The bookmarks of the player. Kept in a file where the journal is read, see
/// [BookmarkStore]; from the server on clients.
class BookmarksPart extends SessionPart {
  BookmarksPart(super.host, {required this.here});

  /// Where the player is.
  final ({GalaxySystem? system, SystemMap? map, Place? place}) Function() here;

  List<Bookmark> get bookmarks => _block.value.bookmarks;
  @visibleForTesting
  set bookmarks(final List<Bookmark> value) =>
      _block.value = (bookmarks: value, categories: categories);

  /// The names of the categories, see `bookmarkCategoriesFromJson`.
  List<String?> get categories => _block.value.categories;

  final _block =
      SharedBlock<({List<Bookmark> bookmarks, List<String?> categories})>(
        'bookmarks',
        (bookmarks: const [], categories: bookmarkCategoriesFromJson(null)),
        (v) => {
          'bookmarks': [for (final b in v.bookmarks) b.toJson()],
          'categories': v.categories,
        },
        (json) => (
          bookmarks: Bookmark.listFromJson(
            json is Map ? json['bookmarks'] : json,
          ),
          categories: bookmarkCategoriesFromJson(
            json is Map ? json['categories'] : null,
          ),
        ),
        isEmpty: (v) =>
            v.bookmarks.isEmpty && v.categories.every((n) => n == null),
      );

  @override
  late final sections = [_block.section];

  /// Used instead of [BookmarkStore.instance] by tests.
  @visibleForTesting
  BookmarkStore? store;

  /// Reads the bookmark file; clients have none, the server tells.
  Future<void> load() {
    if (EdnaAppSettings().mode == EdnaAppMode.client) return Future.value();
    return _change((store) => store.load());
  }

  Future<void> _change(
    final Future<void> Function(BookmarkStore store) change,
  ) async {
    final store = this.store ?? BookmarkStore.instance;
    await change(store);
    if (_block.update((
      bookmarks: store.bookmarks,
      categories: store.categories,
    ))) {
      host.notifyListeners();
    }
  }

  /// Does what a request about the bookmarks asks, see `BookmarkCommands`.
  Future<void> handle(final BookmarkRequestMessage request) =>
      _change((store) async {
        final p = request.params;
        final name = p['customName'];
        if (name != null && (name is! String || name.trim().isEmpty)) return;
        switch (request.op) {
          case BookmarkOp.remove:
            await store.remove('${p['id']}');
          case BookmarkOp.categories:
            if (p['names'] case final List<Object?> names) {
              await store.renameCategories(names);
            }
          case BookmarkOp.update:
            final comment = '${p['comment'] ?? ''}'.trim();
            await store.update(
              '${p['id']}',
              (old) => old.copyWith(
                customName: name as String?,
                comment: comment,
                clearComment: comment.isEmpty,
                category: _bookmarkCategory(p['category']),
              ),
            );
          case BookmarkOp.add:
            final kind = BookmarkKind.values.asNameMap()['${p['kind']}'];
            if (p['kind'] != null && kind == null) return;
            final made = destination(kind, p);
            if (made == null) return;
            final title =
                (name as String?) ??
                made.detail ??
                made.station ??
                made.body ??
                made.system;
            if (title == null || title.trim().isEmpty) return;
            final comment = '${p['comment'] ?? ''}'.trim();
            await store.add(
              made.copyWith(
                customName: title,
                comment: comment,
                clearComment: comment.isEmpty,
                category: _bookmarkCategory(p['category']),
              ),
            );
        }
      });

  /// Resolve the same destination for the button and the add command.
  Bookmark? destination(BookmarkKind? kind, Map<String, Object?> params) =>
      params['here'] == true
      ? _bookmarkHere(kind, params)
      : _bookmarkOf(kind ?? BookmarkKind.system, params);

  /// A bookmark of where the player is, as [kind] asks: the system, the
  /// body they are near, the spot on its surface, a species there, or what
  /// they are docked at - station, settlement or construction
  /// site, as the journal tells. Without [kind], the spot if on a
  /// surface, else what they are docked at, else the system.
  Bookmark? _bookmarkHere(BookmarkKind? kind, final Map<String, Object?> p) {
    final (:system, :map, :place) = here();
    final address = system?.addressKey;
    if (address == null || !bookmarkAddressPattern.hasMatch(address)) {
      return null;
    }
    final status = PlayerJournal().status;
    final approached = map?.approachedBody;
    final body = status.bodyName ?? approached?.name;
    final bodyId = approached?.name == body ? approached?.id : null;
    final onSurface =
        status.hasLatLong &&
        status.latitude != null &&
        status.longitude != null;
    final (String?, String?, int?)? dockedAt = switch (place) {
      final place? when status.docked && place.docked => (
        place.station,
        place.stationType,
        place.marketId,
      ),
      _ => null,
    };
    kind ??= onSurface
        ? BookmarkKind.surface
        : dockedAt != null
        ? BookmarkKind.station
        : BookmarkKind.system;
    if (kind.isStation) {
      if (dockedAt == null) return null;
      kind = stationBookmarkKind(dockedAt.$2, dockedAt.$1);
      if (kind == null) return null;
    }
    final detail = '${p['detail'] ?? ''}'.trim();
    final spot = kind == BookmarkKind.surface || kind == BookmarkKind.organic;
    if ((kind == BookmarkKind.body && body == null) ||
        (spot && !onSurface) ||
        (kind == BookmarkKind.organic && detail.isEmpty) ||
        kind == BookmarkKind.ring ||
        kind == BookmarkKind.codex) {
      return null;
    }
    final placeOnly = kind == BookmarkKind.system || kind.isStation;
    return Bookmark(
      id: spot
          ? DateTime.now().microsecondsSinceEpoch.toString()
          : _bookmarkId(kind, address, dockedAt?.$3, bodyId, body, null),
      type: kind,
      systemAddress: address,
      system: system?.name,
      station: kind.isStation ? dockedAt?.$1 : null,
      marketId: kind.isStation ? dockedAt?.$3 : null,
      body: placeOnly ? null : body,
      bodyId: placeOnly ? null : bodyId,
      latitude: spot ? status.latitude : null,
      longitude: spot ? status.longitude : null,
      planetRadius: spot ? status.planetRadius : null,
      detail: kind == BookmarkKind.organic ? detail : null,
    );
  }

  /// A bookmark of what a page shows: params `systemAddress`, `systemName`,
  /// and as the kind needs `station`, `marketId`, `body`, `bodyId`,
  /// `detail`, `lat`, `lon`, `radius`.
  static Bookmark? _bookmarkOf(
    final BookmarkKind kind,
    final Map<String, Object?> p,
  ) {
    final address = p['systemAddress'];
    if (address is! String || !bookmarkAddressPattern.hasMatch(address)) {
      return null;
    }
    String? text(final String key) {
      final value = p[key] is String ? (p[key] as String).trim() : '';
      return value.isEmpty ? null : value;
    }

    int? integer(final String key) =>
        p[key] is num ? (p[key] as num).toInt() : null;
    double? decimal(final String key) =>
        p[key] is num ? (p[key] as num).toDouble() : null;
    final marketId = integer('marketId');
    final body = text('body');
    final bodyId = integer('bodyId');
    final detail = text('detail');
    final latitude = decimal('lat');
    final longitude = decimal('lon');
    if ((kind.isStation && marketId == null) ||
        ((kind == BookmarkKind.body || kind == BookmarkKind.ring) &&
            body == null) ||
        (kind == BookmarkKind.organic && (body == null || detail == null)) ||
        (kind == BookmarkKind.codex && detail == null) ||
        (kind == BookmarkKind.surface &&
            (body == null || latitude == null || longitude == null))) {
      return null;
    }
    return Bookmark(
      id: kind == BookmarkKind.surface
          ? DateTime.now().microsecondsSinceEpoch.toString()
          : _bookmarkId(kind, address, marketId, bodyId, body, detail),
      type: kind,
      systemAddress: address,
      system: text('systemName'),
      station: kind.isStation ? text('station') : null,
      marketId: kind.isStation ? marketId : null,
      body: kind.isStation ? null : body,
      bodyId: kind.isStation ? null : bodyId,
      detail: detail,
      latitude: latitude,
      longitude: longitude,
      planetRadius: decimal('radius'),
    );
  }

  /// One bookmark per thing: bookmarking it again replaces it.
  static String _bookmarkId(
    final BookmarkKind kind,
    final String address,
    final int? marketId,
    final int? bodyId,
    final String? body,
    final String? detail,
  ) => switch (kind) {
    BookmarkKind.system => 'system:$address',
    _ when kind.isStation => 'market:$marketId',
    _ => [kind.name, address, bodyId ?? body, ?detail].join(':'),
  };

  static int _bookmarkCategory(final Object? value) =>
      value is int && value >= 0 && value < bookmarkCategoryCount ? value : 0;
}
