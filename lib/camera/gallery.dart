import 'dart:async';
import 'dart:convert' show base64Encode;
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:edna/camera/screenshot_journal.dart'
    show isHighResScreenshotFilename, screenshotTime;
import 'package:edna/camera/screenshot_metadata.dart';
import 'package:edna/host_environment.dart' show HostEnvironment;
import 'package:edna/player_journal/player_journal.dart' show PlayerJournal;
import 'package:path/path.dart' as path;

/// A photo of the game.
class GalleryEntry {
  const GalleryEntry({
    required this.file,
    required this.at,
    this.system,
    this.body,
    this.originalFile,
    this.commander,
    this.systemAddress,
    this.description,
    this._highRes,
    this.modified,
    this._source,
    this.width,
    this.height,
    this.bytes,
  });

  /// The file name, without any directory.
  final String file;
  final DateTime at;

  /// The file on the server. Its write time may differ from the capture time.
  final DateTime? modified;

  // Local cache identity only. Conversion intentionally preserves mtime.
  final (String, DateTime)? _source;
  final int? width, height, bytes;

  /// Read from the image's embedded XMP packet, including on a fresh start.
  final String? originalFile, system, body, commander, systemAddress;
  final bool? _highRes;

  /// What the player wrote about the photo, kept in the photo as well.
  final String? description;

  /// Bitmaps, as the game writes them, have no room for a description.
  bool get describable => !file.toLowerCase().endsWith('.bmp');

  String get caption => body ?? system ?? file;

  /// Older conversions still have their original BMP name in the XMP packet.
  bool get highRes =>
      _highRes ?? isHighResScreenshotFilename(originalFile ?? file);

  bool get hasCaptureDetails =>
      originalFile != null ||
      commander != null ||
      system != null ||
      systemAddress != null ||
      body != null;

  /// Resolve the file again before acting on an open photo. The game may
  /// already have reused the same name for a different screenshot.
  File? currentFile(Directory? directory) {
    if (modified == null || bytes == null) return null;
    final photo = galleryFile(directory, file);
    if (photo == null) return null;
    final stat = photo.statSync();
    if (stat.size != bytes ||
        stat.modified.toUtc() != modified ||
        (_source != null && _source != (photo.absolute.path, stat.changed))) {
      return null;
    }
    return photo;
  }

  Map<String, Object?> toJson() => {
    'file': file,
    'at': at.toUtc().toIso8601String(),
    'system': ?system,
    'body': ?body,
    'originalFile': ?originalFile,
    'commander': ?commander,
    'systemAddress': ?systemAddress,
    'description': ?description,
    'highRes': highRes,
    'modified': ?modified?.toUtc().toIso8601String(),
    'width': ?width,
    'height': ?height,
    'bytes': ?bytes,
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
      originalFile: json['originalFile'] as String?,
      commander: json['commander'] as String?,
      systemAddress: json['systemAddress'] as String?,
      description: json['description'] as String?,
      highRes: json['highRes'] as bool?,
      modified: DateTime.tryParse('${json['modified']}'),
      width: json['width'] as int?,
      height: json['height'] as int?,
      bytes: json['bytes'] as int?,
    );
  }

  static List<GalleryEntry> listFromJson(final Object? json) => [
    if (json is List)
      for (final j in json) ?tryFromJson(j),
  ];
}

const _extensions = {'.png', '.jpg', '.jpeg', '.bmp', '.webp'};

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

/// The gallery also includes photos previously stored in a real ED_Pictures
/// subfolder. New screenshots go directly into the game's pictures folder.
Iterable<Directory> galleryDirectories(Directory dir) sync* {
  yield dir;
  final sub = Directory(path.join(dir.path, 'ED_Pictures'));
  if (FileSystemEntity.typeSync(sub.path, followLinks: false) ==
      FileSystemEntityType.directory) {
    yield sub;
  }
}

bool _isPhoto(String name) =>
    !name.startsWith('.') &&
    _extensions.contains(path.extension(name).toLowerCase());

/// Watch the same directories that scanGallery reads. A single copy can
/// generate many writes, and a rename can report either or both names.
class GalleryWatcher {
  GalleryWatcher(this.directory, this.refresh) {
    _watch();
  }

  final Directory directory;
  final Future<void> Function() refresh;
  final _subscriptions = <String, StreamSubscription<FileSystemEvent>>{};
  Timer? _debounce, _retry;

  void _watch() {
    final paths = {
      if (directory.existsSync())
        for (final dir in galleryDirectories(directory)) dir.path,
    };
    for (final old in _subscriptions.keys.toSet().difference(paths)) {
      unawaited(_subscriptions.remove(old)?.cancel());
    }
    if (paths.isEmpty) _retryLater();
    for (final name in paths) {
      if (_subscriptions.containsKey(name)) continue;
      void lost() {
        _subscriptions.remove(name);
        _retryLater();
      }

      try {
        _subscriptions[name] = Directory(name).watch().listen(
          _changed,
          onError: (Object _) => lost(),
          cancelOnError: true,
          onDone: lost,
        );
      } on FileSystemException {
        _retryLater();
      }
    }
  }

  // The game may only create the pictures folder on the first capture.
  void _retryLater() {
    _retry ??= Timer(const Duration(seconds: 5), () {
      _retry = null;
      _watch();
      unawaited(refresh());
    });
  }

  void _changed(FileSystemEvent event) {
    bool relevant(String file) {
      final name = path.basename(file);
      return name == 'ED_Pictures' || _isPhoto(name);
    }

    final destination = event is FileSystemMoveEvent ? event.destination : null;
    if (!relevant(event.path) &&
        (destination == null || !relevant(destination))) {
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _watch();
      unawaited(refresh());
    });
  }

  void dispose() {
    _debounce?.cancel();
    _retry?.cancel();
    for (final subscription in _subscriptions.values) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
  }
}

/// Use just the files on disk. A matching name or a recent journal entry
/// cannot establish the location of a particular photo.
Future<List<GalleryEntry>> scanGallery(
  final Directory? dir, {
  final int limit = 200,
  final List<GalleryEntry> previous = const [],
}) async {
  if (dir == null || !dir.existsSync()) return const [];
  final found = <String, File>{};
  final converted = <String>{};
  for (final d in galleryDirectories(dir)) {
    await for (final e in d.list(followLinks: false)) {
      if (e is! File) continue;
      final name = path.basename(e.path);
      final ext = path.extension(name).toLowerCase();
      if (!_isPhoto(name)) continue;
      // Use the same directory precedence as galleryFile.
      found.putIfAbsent(name, () => e);
      if (ext != '.bmp') {
        converted.add(path.basenameWithoutExtension(name).toLowerCase());
      }
    }
  }
  final cached = {for (final entry in previous) entry.file: entry};
  final photos =
      <({String name, DateTime at, Future<GalleryEntry> Function() load})>[];
  for (final item in found.entries) {
    final name = item.key;
    // Keep converted photos in preference to a legacy BMP of the same name.
    if (name.toLowerCase().endsWith('.bmp') &&
        converted.contains(path.basenameWithoutExtension(name).toLowerCase())) {
      continue;
    }
    final file = item.value;
    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file) continue;
    final modified = stat.modified.toUtc();
    final source = (file.absolute.path, stat.changed);
    final old = cached[name];
    if (old != null &&
        old._source == source &&
        old.modified == modified &&
        old.bytes == stat.size) {
      photos.add((name: name, at: old.at, load: () async => old));
      continue;
    }
    final metadata = await readScreenshotMetadata(file);
    final at = metadata?.at ?? screenshotTime(name) ?? modified;
    // Only open image descriptors for the photos that make the display limit.
    photos.add((
      name: name,
      at: at,
      load: () async {
        final size = await _dimensions(file);
        return GalleryEntry(
          file: name,
          at: at,
          system: metadata?.system,
          body: metadata?.body,
          originalFile: metadata?.originalFile,
          commander: metadata?.commander,
          systemAddress: metadata?.systemAddress,
          description: metadata?.description,
          highRes: metadata?.highRes,
          source: source,
          modified: modified,
          bytes: stat.size,
          width: size.$1,
          height: size.$2,
        );
      },
    ));
  }
  photos.sort((a, b) {
    final byDate = b.at.compareTo(a.at);
    return byDate != 0 ? byDate : b.name.compareTo(a.name);
  });
  return [for (final photo in photos.take(limit)) await photo.load()];
}

/// Read the encoded image header without allocating a full-resolution frame.
Future<(int?, int?)> _dimensions(File file) async {
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  try {
    buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    return (descriptor.width, descriptor.height);
  } on Exception {
    // A broken or disappearing photo must not hide the rest of the gallery.
    return (null, null);
  } finally {
    descriptor?.dispose();
    buffer?.dispose();
  }
}

/// The file [name] of [dir] if it is a photo directly in it (or in its
/// `ED_Pictures`), else `null`: names with directories in them are refused.
File? galleryFile(final Directory? dir, final String name) {
  if (dir == null ||
      name != path.windows.basename(name) ||
      name.contains(':') ||
      name.contains('\x00') ||
      name.isEmpty ||
      name.startsWith('.') ||
      !_extensions.contains(path.extension(name).toLowerCase())) {
    return null;
  }
  for (final d in galleryDirectories(dir)) {
    final f = File(path.join(d.path, name));
    if (FileSystemEntity.typeSync(f.path, followLinks: false) ==
        FileSystemEntityType.file) {
      return f;
    }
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
  return {'png': base64Encode(await photoPng(file, width: width))};
}

/// Native clipboard writes use the full resolution. Only remote previews resize.
Future<Uint8List> photoPng(File file, {int? width}) async {
  final bytes = await file.readAsBytes();
  // Copy pixels only. The clipboard should not disclose the commander's name.
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: width,
    allowUpscaling: false,
  );
  ui.Image? image;
  try {
    image = (await codec.getNextFrame()).image;
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) throw StateError('The photo could not be read');
    return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
  } finally {
    image?.dispose();
    codec.dispose();
  }
}
