import 'package:edna/l10n/dates.dart';
import 'dart:convert' show base64Decode;
import 'dart:io';
import 'dart:typed_data';

import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/camera/gallery.dart';
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

/// The photos taken in the game, the newest first. Where the game runs they
/// are read from disk; clients get thumbnails from their server.
class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key});

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> {
  @override
  void initState() {
    super.initState();
    SessionStorage().refreshGallery();
  }

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) => session.isLoading
            ? const EliteSpinner(size: 80)
            : GalleryView(entries: session.gallery),
      ),
    );
  }
}

/// Where the image of a photo comes from.
abstract interface class PhotoSource {
  /// The file of the photo on this machine, `null` if there is none.
  File? localFile(String name);

  /// A thumbnail from the server.
  Future<Uint8List> thumbnail(String name, int width);
}

class DefaultPhotoSource implements PhotoSource {
  DefaultPhotoSource({final RemoteData? data})
    : _data = data ?? RemoteData.instance;

  final RemoteData _data;

  @override
  File? localFile(final String name) {
    if (kIsWeb || EdnaAppSettings().mode == EdnaAppMode.client) return null;
    return galleryFile(picturesDirectory(), name);
  }

  @override
  Future<Uint8List> thumbnail(final String name, final int width) async {
    final data = await _data.get(DataKind.screenshot, {
      'file': name,
      'width': width,
    });
    return base64Decode('${(data! as Map)['png']}');
  }
}

/// [entries] as a grid of thumbnails.
class GalleryView extends StatelessWidget {
  GalleryView({super.key, required this.entries, final PhotoSource? source})
    : source = source ?? DefaultPhotoSource();

  final List<GalleryEntry> entries;
  final PhotoSource source;

  @override
  Widget build(final BuildContext context) {
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            tr('No photos found. Screenshots taken in the game show up here.'),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return GridView.builder(
      key: const PageStorageKey('gallery'),
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 240,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.3,
      ),
      itemCount: entries.length,
      itemBuilder: (final context, final i) => _Tile(entries[i], source),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.entry, this.source);

  final GalleryEntry entry;
  final PhotoSource source;

  @override
  Widget build(final BuildContext context) => InkWell(
    key: ValueKey('photo-${entry.file}'),
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (final context) => PhotoViewer(entry: entry, source: source),
      ),
    ),
    child: Stack(
      fit: StackFit.expand,
      children: [
        Photo(entry: entry, source: source, width: 480),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            color: Colors.black54,
            padding: const EdgeInsets.all(4),
            child: Text(
              [?entry.system, ?entry.body].isEmpty
                  ? entry.file
                  : [?entry.system, ?entry.body].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ),
      ],
    ),
  );
}

/// The image of [entry]: the file where there is one, else a thumbnail of the
/// server. [width] is the width wanted on screen.
class Photo extends StatelessWidget {
  const Photo({
    super.key,
    required this.entry,
    required this.source,
    required this.width,
    this.fit = BoxFit.cover,
  });

  final GalleryEntry entry;
  final PhotoSource source;
  final int width;
  final BoxFit fit;

  @override
  Widget build(final BuildContext context) {
    final file = source.localFile(entry.file);
    if (file != null) {
      return Image.file(
        file,
        cacheWidth: width,
        fit: fit,
        errorBuilder: (_, _, _) => _broken(),
      );
    }
    return FutureBuilder<Uint8List>(
      future: source.thumbnail(entry.file, width),
      builder: (final context, final snapshot) {
        if (snapshot.hasData) {
          return Image.memory(snapshot.data!, fit: fit, gaplessPlayback: true);
        }
        if (snapshot.hasError) return _broken();
        return const Center(child: CircularProgressIndicator());
      },
    );
  }

  Widget _broken() => ColoredBox(
    color: Colors.black26,
    child: Center(
      child: Icon(Icons.broken_image, color: EdnaTheme.textDisabled),
    ),
  );
}

/// One photo, large.
class PhotoViewer extends StatelessWidget {
  const PhotoViewer({super.key, required this.entry, required this.source});

  final GalleryEntry entry;
  final PhotoSource source;

  @override
  Widget build(final BuildContext context) {
    final local = source.localFile(entry.file) != null;
    return Scaffold(
      appBar: AppBar(title: Text(entry.file)),
      body: Column(
        children: [
          Expanded(
            child: InteractiveViewer(
              child: Center(
                child: Photo(
                  entry: entry,
                  source: source,
                  width: local ? 2048 : 1280,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              [
                ?entry.system,
                ?entry.body,
                formatDateTime(entry.at, seconds: true),
                if (!local) tr('reduced size, the original is on the server'),
              ].join(' · '),
            ),
          ),
        ],
      ),
    );
  }
}
