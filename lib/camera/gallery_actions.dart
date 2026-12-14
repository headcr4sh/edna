import 'dart:io';
import 'dart:typed_data';

import 'package:edna/app_mode.dart';
import 'package:edna/app_settings.dart';
import 'package:edna/camera/gallery.dart';
import 'package:edna/camera/image_clipboard.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/status/session_storage.dart';

/// Both the grid and viewer copy to the local clipboard and delete only
/// the selected file on the game PC.
class GalleryActions {
  const GalleryActions();

  bool get _local => EdnaAppSettings().mode == EdnaAppMode.server;
  bool get canDelete => _local || RemoteData.instance.remote != null;

  Future<void> copy(
    GalleryEntry entry,
    File? localFile,
    Future<Uint8List> Function() thumbnail,
  ) => copyImageToClipboard(
    localFile == null ? thumbnail() : photoPng(localFile),
  );

  Future<void> delete(GalleryEntry entry) async {
    final selection = {
      'file': entry.file,
      'version': entry.modified?.microsecondsSinceEpoch,
      'bytes': entry.bytes,
    };
    final removed = _local
        ? await SessionStorage().deletePhoto(selection)
        : await RemoteData.instance.get(DataKind.deleteScreenshot, selection);
    if (removed != true) throw StateError('The selected photo has changed');
  }
}
