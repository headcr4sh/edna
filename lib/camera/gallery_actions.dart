import 'dart:io';
import 'dart:typed_data';

import 'package:edna/app_mode.dart';
import 'package:edna/app_settings.dart';
import 'package:edna/camera/gallery.dart';
import 'package:edna/camera/image_clipboard.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show MethodChannel;

/// File, clipboard and deletion actions shared by the grid and viewer.
class GalleryActions {
  const GalleryActions();

  static const _window = MethodChannel('edna/window');

  bool get _local => EdnaAppSettings().mode == EdnaAppMode.server;
  bool get canChange => _local || RemoteData.instance.remote != null;

  /// Only the game PC has the actual files. Never export a client's preview.
  bool get canUseFiles => !kIsWeb && currentPlatformIsDesktop() && _local;

  Future<void> drag(GalleryEntry entry) => _useFile('dragFile', entry);
  Future<void> reveal(GalleryEntry entry) => _useFile('revealFile', entry);

  Future<void> _useFile(String method, GalleryEntry entry) async {
    final file = canUseFiles ? entry.currentFile(picturesDirectory()) : null;
    if (file == null) throw StateError('The selected photo is unavailable');
    await _window.invokeMethod<void>(method, file.absolute.path);
  }

  Future<void> copy(
    GalleryEntry entry,
    File? localFile,
    Future<Uint8List> Function() thumbnail,
  ) => copyImageToClipboard(
    localFile == null ? thumbnail() : photoPng(localFile),
  );

  Map<String, Object?> _selection(GalleryEntry entry) => {
    'file': entry.file,
    'version': entry.modified?.microsecondsSinceEpoch,
    'bytes': entry.bytes,
  };

  /// Writes [text] into the photo as its description, an empty one removes it.
  Future<void> describe(GalleryEntry entry, String text) async {
    final change = {..._selection(entry), 'description': text};
    final saved = _local
        ? await SessionStorage().galleryPart.describe(change)
        : await RemoteData.instance.get(DataKind.describeScreenshot, change);
    if (saved != true) throw StateError('The selected photo has changed');
  }

  Future<void> delete(GalleryEntry entry) async {
    final selection = _selection(entry);
    final removed = _local
        ? await SessionStorage().galleryPart.delete(selection)
        : await RemoteData.instance.get(DataKind.deleteScreenshot, selection);
    if (removed != true) throw StateError('The selected photo has changed');
  }
}
