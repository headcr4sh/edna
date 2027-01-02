import 'dart:async' show unawaited;
import 'dart:io' show File, FileSystemException;

import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/camera/gallery.dart'
    show GalleryEntry, GalleryWatcher, picturesDirectory, scanGallery;
import 'package:edna/camera/screenshot_converter.dart';
import 'package:edna/camera/screenshot_metadata.dart' show describeScreenshot;
import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/network/shared_block.dart' show SharedBlock;
import 'package:edna/network/state_sections.dart' show StateSection;
import 'package:edna/status/session/session_part.dart';
import 'package:flutter/foundation.dart';

/// The photos of the game: found in the pictures directory of this machine,
/// and from the server on clients.
class GalleryPart extends SessionPart {
  GalleryPart(super.host);

  late final screenshots = ScreenshotConverter(refresh: refresh);
  GalleryWatcher? _watcher;
  int _scan = 0;

  void _stop() {
    _scan++;
    _watcher?.dispose();
    _watcher = null;
  }

  /// The photos, the newest first. The clients are told of the last hundred.
  List<GalleryEntry> get gallery => _block.value;
  @visibleForTesting
  set gallery(final List<GalleryEntry> value) => _block.value = value;
  final _block = SharedBlock<List<GalleryEntry>>(
    'gallery',
    const [],
    (v) => [for (final e in v) e.toJson()],
    GalleryEntry.listFromJson,
  );

  @override
  late final sections = [
    StateSection(
      name: _block.name,
      produce: () => gallery.isEmpty
          ? null
          : [for (final e in gallery.take(100)) e.toJson()],
      apply: _block.section.apply,
    ),
  ];

  @override
  Object? toCheckpoint() => screenshots.contextToJson();

  @override
  void resume(final Object? json) => screenshots.restoreContext(json);

  @override
  void clear() {
    screenshots.clearContext();
    _stop();
    _block.clear();
  }

  /// Looks after the pictures directory, whose photos paired clients need
  /// even if the journal read now tells of none.
  void watch() {
    if (picturesDirectory() case final directory?) {
      _watcher = GalleryWatcher(directory, refresh);
    }
    host.publish(this, () => unawaited(refresh()));
  }

  @override
  void dispose() => _stop();

  /// Looks into the pictures directory again. Clients have none of their own:
  /// the server tells.
  Future<void> refresh() async {
    if (EdnaAppSettings().mode == EdnaAppMode.client) return;
    final scan = ++_scan;
    try {
      final found = await scanGallery(picturesDirectory(), previous: gallery);
      if (scan != _scan || EdnaAppSettings().mode == EdnaAppMode.client) {
        return;
      }
      // Local file identities can change even if the public metadata is
      // identical. scanGallery reuses the entries of unchanged files.
      if (listEquals(gallery, found)) return;
      _block.value = found;
    } on FileSystemException catch (error) {
      app.log(
        'Could not refresh the gallery',
        name: 'Camera',
        level: 900,
        error: error,
      );
      return;
    }
    host.notifyListeners();
  }

  /// Resolve the selected gallery entry again on the game PC. A delayed
  /// confirmation must never change a different photo using the same name.
  (GalleryEntry, File)? _selectedPhoto(final Map<String, Object?> selection) {
    if (EdnaAppSettings().mode != EdnaAppMode.server) return null;
    final selected = gallery
        .where(
          (entry) =>
              entry.file == selection['file'] &&
              entry.modified?.microsecondsSinceEpoch == selection['version'] &&
              entry.bytes == selection['bytes'],
        )
        .firstOrNull;
    final file = selected?.currentFile(picturesDirectory());
    return file == null ? null : (selected!, file);
  }

  Future<bool> delete(Map<String, Object?> selection) async {
    final file = _selectedPhoto(selection)?.$2;
    if (file == null) return false;
    file.deleteSync();
    await refresh();
    return true;
  }

  /// Writes `change['description']` into the photo selected.
  Future<bool> describe(final Map<String, Object?> change) async {
    final text = change['description'];
    if (text is! String) return false;
    if (_selectedPhoto(change) case (final photo, final file)?
        when photo.describable) {
      await compute(describeScreenshot, (
        file: file.path,
        before: file.statSync(),
        text: text.trim(),
        width: photo.width ?? 0,
        height: photo.height ?? 0,
      ));
      await refresh();
      return true;
    }
    return false;
  }
}
