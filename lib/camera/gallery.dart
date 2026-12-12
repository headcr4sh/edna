import 'package:edna/host_environment.dart' show HostEnvironment;
import 'dart:convert' show base64Encode;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:path/path.dart' as path;

/// A photo of the game.
class GalleryEntry {
  const GalleryEntry({
    required this.file,
    required this.at,
    this.system,
    this.body,
  });

  /// The file name, without any directory.
  final String file;
  final DateTime at;

  /// Where it was taken, as far as the `Screenshot` event of the journal says.
  final String? system;
  final String? body;

  Map<String, Object?> toJson() => {
    'file': file,
    'at': at.toUtc().toIso8601String(),
    'system': ?system,
    'body': ?body,
  };

  static GalleryEntry? tryFromJson(final Object? json) {
    if (json is! Map || json['file'] is! String) return null;
    final at = DateTime.tryParse('${json['at']}');
    if (at == null) return null;
    return GalleryEntry(
      file: json['file'] as String,
      at: at,
      system: json['system'] as String?,
      body: json['body'] as String?,
    );
  }

  static List<GalleryEntry> listFromJson(final Object? json) => [
    if (json is List)
      for (final j in json) ?tryFromJson(j),
  ];
}

const _extensions = {'.png', '.jpg', '.jpeg', '.bmp'};

/// Where the game keeps its photos: `Pictures/Frontier Developments/Elite
/// Dangerous` of the same user whose `Saved Games` hold the journal.
Directory? picturesDirectory([final Directory? journal]) {
  final dir = journal ?? PlayerJournal.journalDirectory();
  if (dir == null) return null;
  final parts = path.split(dir.absolute.path);
  final i = parts.lastIndexOf('Saved Games');
  if (i > 0) {
    return Directory(
      path.joinAll([
        ...parts.take(i),
        'Pictures',
        'Frontier Developments',
        'Elite Dangerous',
      ]),
    );
  }
  final home =
      HostEnvironment.variables()['HOME'] ??
      HostEnvironment.variables()['USERPROFILE'];
  return home == null
      ? null
      : Directory(
          path.join(
            home,
            'Pictures',
            'Frontier Developments',
            'Elite Dangerous',
          ),
        );
}

/// What `Screenshot` events told about the photos, by file name without
/// extension, lower case: the game names the file of the event `.bmp` and
/// converts it to the format the player chose.
class GalleryNotes {
  final Map<String, ({String? system, String? body})> _notes = {};

  static String _stem(final String file) {
    final name = file.split(RegExp(r'[\\/]')).last;
    final dot = name.lastIndexOf('.');
    return (dot > 0 ? name.substring(0, dot) : name).toLowerCase();
  }

  /// Takes the journal event [json] into account, returns whether it was a
  /// photo.
  bool apply(final Map<String, dynamic> json) {
    if (json['event'] != 'Screenshot' || json['Filename'] is! String) {
      return false;
    }
    _notes[_stem(json['Filename'] as String)] = (
      system: json['System'] as String?,
      body: json['Body'] as String?,
    );
    return true;
  }

  void clear() => _notes.clear();

  ({String? system, String? body})? of(final String file) =>
      _notes[_stem(file)];
}

/// The photos in [dir], the newest first, at most [limit].
Future<List<GalleryEntry>> scanGallery(
  final Directory? dir,
  final GalleryNotes notes, {
  final int limit = 200,
}) async {
  if (dir == null || !dir.existsSync()) return const [];
  final found = <String, GalleryEntry>{};
  for (final d in [dir, Directory(path.join(dir.path, 'ED_Pictures'))]) {
    if (!d.existsSync()) continue;
    await for (final e in d.list(followLinks: false)) {
      if (e is! File ||
          !_extensions.contains(path.extension(e.path).toLowerCase())) {
        continue;
      }
      final name = path.basename(e.path);
      final note = notes.of(name);
      final stem = GalleryNotes._stem(name);
      final entry = GalleryEntry(
        file: name,
        at: (await e.lastModified()).toUtc(),
        system: note?.system,
        body: note?.body,
      );
      // The converted photo wins over the bmp it came from.
      final old = found[stem];
      if (old == null || path.extension(name).toLowerCase() != '.bmp') {
        found[stem] = entry;
      }
    }
  }
  final list = found.values.toList()..sort((a, b) => b.at.compareTo(a.at));
  return list.length > limit ? list.sublist(0, limit) : list;
}

/// The file [name] of [dir] if it is a photo directly in it (or in its
/// `ED_Pictures`), else `null`: names with directories in them are refused.
File? galleryFile(final Directory? dir, final String name) {
  if (dir == null ||
      name != path.basename(name) ||
      name.isEmpty ||
      name.startsWith('.') ||
      !_extensions.contains(path.extension(name).toLowerCase())) {
    return null;
  }
  for (final d in [dir, Directory(path.join(dir.path, 'ED_Pictures'))]) {
    final f = File(path.join(d.path, name));
    if (f.existsSync()) return f;
  }
  return null;
}

/// Answers `DataKind.screenshot`: a thumbnail (PNG, [width] pixels wide) of
/// the photo `params['file']`, as `{'png': base64}`.
Future<Object?> readThumbnail(
  final Map<String, Object?> params, {
  final Directory? directory,
}) async {
  final file = galleryFile(
    directory ?? picturesDirectory(),
    '${params['file']}',
  );
  if (file == null) throw StateError('No such photo.');
  final width = ((params['width'] as num?)?.toInt() ?? 480).clamp(64, 1920);
  final bytes = await file.readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes, targetWidth: width);
  final frame = await codec.getNextFrame();
  final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
  frame.image.dispose();
  codec.dispose();
  if (png == null) throw StateError('The photo could not be read.');
  return {'png': base64Encode(png.buffer.asUint8List())};
}
