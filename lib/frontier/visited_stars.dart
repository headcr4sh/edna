import 'dart:async' show Timer, unawaited;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show File;
import 'dart:typed_data' show ByteData, Endian, Uint8List;

import 'package:archive/archive.dart' show ZipDecoder;
import 'package:edna/frontier/capi.dart';
import 'package:edna/frontier/capi_service.dart' show CapiService;
import 'package:edna/galaxy_map/galaxy_service.dart' show GalaxyService;
import 'package:edna/galaxy_map/visited_systems.dart'
    show FrontierVisitImport, VisitedSystems;
import 'package:edna/network/response_cache.dart' show ednaCacheDirectory;
import 'package:flutter/foundation.dart'
    show ChangeNotifier, debugPrint, visibleForTesting;
import 'package:path/path.dart' show join;

/// The game's `VisitedStarsCache.dat` as read from the zip CAPI
/// `/visitedstars` hands out: the commander it belongs to (the FID, its
/// account number after an "F") and the addresses of the systems it lists.
typedef VisitedStars = ({String fid, List<int> addresses});

/// Reads the zip of `/visitedstars`, `null` if it holds no file of the
/// known layout (see `doc/frontier.md`): a 48 byte header starting with
/// "VisitedStars", the number of records at byte 24, the size of one at 28
/// and the account number at 32, then one record per system starting with
/// its address. The visit count and day of the records are not read: in
/// the copy Frontier keeps they were 1 and one day for every system.
VisitedStars? readVisitedStarsZip(final List<int> zip) {
  try {
    for (final file in ZipDecoder().decodeBytes(zip).files) {
      if (!file.isFile || !file.name.endsWith('VisitedStarsCache.dat')) {
        continue;
      }
      final bytes = file.readBytes();
      if (bytes != null) return readVisitedStars(bytes);
    }
  } on Object catch (error) {
    debugPrint('E.D.N.A. CAPI: the visited stars cannot be read: $error');
  }
  return null;
}

/// Reads a `VisitedStarsCache.dat`, see [readVisitedStarsZip].
VisitedStars? readVisitedStars(final Uint8List bytes) {
  const magic = 'VisitedStars';
  if (bytes.length < 48 ||
      String.fromCharCodes(bytes.sublist(0, magic.length)) != magic) {
    return null;
  }
  final data = ByteData.sublistView(bytes);
  int u32(final int at) => data.getUint32(at, Endian.little);
  final header = u32(20);
  final count = u32(24);
  final size = u32(28);
  final account = u32(32);
  if (header < 48 ||
      size < 8 ||
      account == 0 ||
      header + count * size > bytes.length) {
    return null;
  }
  return (
    fid: 'F$account',
    addresses: [
      for (var i = 0; i < count; i++)
        data.getInt64(header + i * size, Endian.little),
    ],
  );
}

/// Where [FrontierVisitedStars] notes when it asked Frontier for the list:
/// the cache directory, as nothing in it is lost but a request under way.
File Function() visitedStarsRequestFile = () =>
    File(join(ednaCacheDirectory('frontier').path, 'visited_stars.json'));

/// Imports the systems the game lists as visited, which the Frontier
/// Companion API hands out as a zip (`/visitedstars`), into `galaxy.db`
/// on top of what the journal tells, see
/// [VisitedSystems.storeFrontierVisits].
///
/// Frontier may first make the file: while it does, it is asked again
/// every [checkEvery], for at most [giveUpAfter], also after a restart. A
/// new import may start a day after the last one, see [nextImport].
class FrontierVisitedStars with ChangeNotifier {
  factory FrontierVisitedStars() => _instance;

  @visibleForTesting
  FrontierVisitedStars.forTest({
    required this.api,
    required this.store,
    this.now = DateTime.now,
  });

  FrontierVisitedStars._()
    // The one of `CapiService`: one pause for all of CAPI when asked for it.
    : api = CapiService.instance.api,
      store = VisitedSystems.instance,
      now = DateTime.now;

  static final FrontierVisitedStars _instance = FrontierVisitedStars._();

  static const Duration minInterval = Duration(days: 1);
  static const Duration checkEvery = Duration(minutes: 2);
  static const Duration giveUpAfter = Duration(hours: 1);

  final CompanionApi api;
  final VisitedSystems store;
  final DateTime Function() now;

  /// The newest import, `null` before the first one.
  FrontierVisitImport? last;

  /// When the list was asked for, while Frontier has not handed it out.
  DateTime? requestedAt;

  /// When Frontier was last asked whether the list is ready.
  DateTime? checkedAt;

  /// Why the last request came to nothing, untranslated, see [tr].
  String? problem;

  bool busy = false;
  Timer? _timer;
  bool _loaded = false;

  /// When the next import may start, `null` if right away.
  DateTime? get nextImport {
    final at = last?.at.add(minInterval);
    return at != null && at.isAfter(now()) ? at : null;
  }

  bool get canImport => !busy && requestedAt == null && nextImport == null;

  /// Reads the last import and a request under way, which it takes up again.
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    last = await store.lastFrontierVisits();
    try {
      final file = visitedStarsRequestFile();
      if (await file.exists()) {
        final json = jsonDecode(await file.readAsString());
        if (json is Map) {
          requestedAt = DateTime.tryParse('${json['requestedAt']}');
          checkedAt = DateTime.tryParse('${json['checkedAt']}');
        }
      }
    } on Object catch (error) {
      debugPrint('E.D.N.A. CAPI: the visited stars request is lost: $error');
    }
    notifyListeners();
    if (requestedAt != null) _schedule();
  }

  /// Asks Frontier for the list, if a day has passed since the last import.
  Future<void> start() async {
    await load();
    if (!canImport) return;
    requestedAt = now();
    problem = null;
    await _check();
  }

  void _schedule() {
    _timer?.cancel();
    final since = now().difference(checkedAt ?? requestedAt!);
    final wait = since >= checkEvery ? Duration.zero : checkEvery - since;
    _timer = Timer(wait, () => unawaited(_check()));
  }

  Future<void> _check() async {
    final requested = requestedAt;
    if (requested == null || busy) return;
    busy = true;
    notifyListeners();
    try {
      checkedAt = now();
      final answer = await api.download(CapiEndpoint.visitedStars);
      if (answer.outcome == CapiOutcome.ok) {
        final stars = readVisitedStarsZip(answer.bytes!);
        if (stars == null) {
          await _end('Frontier sent a list E.D.N.A. cannot read');
          return;
        }
        last = await store.storeFrontierVisits(
          stars.fid,
          stars.addresses,
          now(),
        );
        GalaxyService.instance.importNow();
        await _end(null);
        return;
      }
      switch (answer.outcome) {
        case CapiOutcome.notLoggedIn:
          await _end('Log in at Frontier first');
          return;
        case CapiOutcome.noGameAccount:
          await _end('The Frontier account has no Elite Dangerous');
          return;
        default:
      }
      if (now().difference(requested) >= giveUpAfter) {
        await _end('Frontier did not hand the list out within an hour');
        return;
      }
      await _save();
      _schedule();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _end(final String? problem) async {
    this.problem = problem;
    requestedAt = null;
    checkedAt = null;
    _timer?.cancel();
    await _save();
  }

  Future<void> _save() async {
    try {
      final file = visitedStarsRequestFile();
      if (requestedAt == null) {
        if (await file.exists()) await file.delete();
        return;
      }
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'requestedAt': requestedAt!.toIso8601String(),
          'checkedAt': checkedAt?.toIso8601String(),
        }),
      );
    } on Object catch (error) {
      debugPrint(
        'E.D.N.A. CAPI: the visited stars request is not kept: $error',
      );
    }
  }
}
