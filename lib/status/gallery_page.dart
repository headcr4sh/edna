import 'dart:convert' show base64Decode;
import 'dart:io';
import 'dart:math' show max;
import 'dart:typed_data';

import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/camera/gallery.dart';
import 'package:edna/camera/gallery_actions.dart';
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart' show formatDecimal;
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show BrowserContextMenu;
import 'package:material_ui/material_ui.dart';

/// The photos taken in the game, the newest first. Where the game runs they
/// are read from disk; clients get thumbnails from their server.
class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key});

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> {
  final _restoreMenu = kIsWeb && BrowserContextMenu.enabled;

  @override
  void initState() {
    super.initState();
    if (_restoreMenu) BrowserContextMenu.disableContextMenu();
    SessionStorage().refreshGallery();
  }

  @override
  void dispose() {
    if (_restoreMenu) BrowserContextMenu.enableContextMenu();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    // Other game events should not keep fetching the same thumbnails.
    GalleryView? gallery;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) {
          if (session.isLoading) return const EliteSpinner(size: 80);
          if (gallery?.entries != session.gallery) {
            gallery = GalleryView(entries: session.gallery);
          }
          return gallery!;
        },
      ),
    );
  }
}

/// Where the image of a photo comes from.
abstract interface class PhotoSource {
  /// The file of the photo on this machine, `null` if there is none.
  File? localFile(String name);

  /// A thumbnail from the server.
  Future<Uint8List> thumbnail(GalleryEntry entry, int width);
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
  Future<Uint8List> thumbnail(final GalleryEntry entry, final int width) async {
    final data = await _data.get(DataKind.screenshot, {
      'file': entry.file,
      'width': width,
      // The game can reuse the same numbered filename after archiving.
      'version': ?entry.modified?.microsecondsSinceEpoch,
    });
    return base64Decode('${(data! as Map)['png']}');
  }
}

/// A separate grid for each day, in the time zone used by the photo viewer.
class GalleryView extends StatelessWidget {
  GalleryView({
    super.key,
    required this.entries,
    final PhotoSource? source,
    this.actions = const GalleryActions(),
  }) : source = source ?? DefaultPhotoSource();

  final List<GalleryEntry> entries;
  final PhotoSource source;
  final GalleryActions actions;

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
    final days = <String, List<GalleryEntry>>{};
    for (final entry in entries) {
      (days[formatDate(entry.at)] ??= []).add(entry);
    }
    // A single lazy list prevents loading the first photo of every day,
    // including days far outside the viewport.
    return LayoutBuilder(
      builder: (context, constraints) {
        const padding = 12.0, gap = 10.0, maxWidth = 240.0;
        final width = constraints.maxWidth - 2 * padding;
        final columns = max(1, ((width + gap) / (maxWidth + gap)).ceil());
        return ListView(
          key: const PageStorageKey('gallery'),
          padding: const EdgeInsets.all(padding),
          children: [
            for (final day in days.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 10),
                child: Row(
                  spacing: 12,
                  children: [
                    Text(
                      day.key,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),
              ),
              for (var i = 0; i < day.value.length; i += columns)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    spacing: gap,
                    children: [
                      for (var j = 0; j < columns; j++)
                        Expanded(
                          child: AspectRatio(
                            aspectRatio: 1.3,
                            child: i + j < day.value.length
                                ? _Tile(day.value[i + j], source, actions)
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

extension _PhotoDetails on GalleryEntry {
  String _size(final int bytes) {
    if (bytes < 1000) return tr('{n} B', {'n': bytes});
    if (bytes < 1000000) {
      return tr('{n} kB', {'n': formatDecimal(bytes / 1000)});
    }
    return tr('{n} MB', {'n': formatDecimal(bytes / 1000000)});
  }

  String get dimensionsAndSize => [
    if (width != null && height != null)
      tr('{w} × {h} px', {'w': width, 'h': height}),
    if (bytes case final bytes?) _size(bytes),
  ].join(' · ');

  List<(String, String)> get captureDetails => [
    (tr('Date and time'), formatDateTime(at, seconds: true)),
    if (commander case final name?) (tr('Commander'), name),
    if (system case final name?)
      (name == body ? "${tr('System')} / ${tr('Body')}" : tr('System'), name),
    if (systemAddress case final address?) (tr('System address'), address),
    if (body case final name? when name != system) (tr('Body'), name),
    if (originalFile case final name? when name != file)
      (tr('Original filename'), name),
  ];
}

class _Tile extends StatelessWidget {
  const _Tile(this.entry, this.source, this.actions);

  final GalleryEntry entry;
  final PhotoSource source;
  final GalleryActions actions;

  @override
  Widget build(final BuildContext context) => _PhotoMenu(
    entry: entry,
    source: source,
    actions: actions,
    child: RawTooltip(
      semanticsTooltip: null,
      triggerMode: TooltipTriggerMode.manual,
      hoverDelay: const Duration(milliseconds: 350),
      ignorePointer: true,
      positionDelegate: (p) => positionDependentBox(
        size: p.overlaySize,
        childSize: p.tooltipSize,
        target: p.target,
        verticalOffset: p.targetSize.height / 2 + 6,
        preferBelow: true,
      ),
      tooltipBuilder: (context, animation) =>
          FadeTransition(opacity: animation, child: _PhotoTooltip(entry)),
      child: InkWell(
        key: ValueKey('photo-${entry.file}'),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (final context) =>
                PhotoViewer(entry: entry, source: source, actions: actions),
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
                  entry.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PhotoTooltip extends StatelessWidget {
  const _PhotoTooltip(this.entry);

  final GalleryEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final details = entry.dimensionsAndSize;
    return Material(
      color: EdnaTheme.panelBg,
      shape: EdnaTheme.panelShape(cut: 6, color: EdnaTheme.orange, holo: false),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(entry.file, style: theme.titleSmall),
              if (entry.hasCaptureDetails) ...[
                if (details.isNotEmpty) Text(details, style: theme.labelMedium),
                Table(
                  defaultColumnWidth: const IntrinsicColumnWidth(),
                  children: [
                    for (final (label, value) in entry.captureDetails)
                      TableRow(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 14, top: 2),
                            child: Text(label, style: theme.bodySmall),
                          ),
                          Text(value, style: theme.bodyMedium),
                        ],
                      ),
                  ],
                ),
              ] else
                Text(formatDateTime(entry.modified ?? entry.at, seconds: true)),
            ],
          ),
        ),
      ),
    );
  }
}

enum _Action { copy, delete }

/// A secondary click or a long press on either the tile or the open photo.
class _PhotoMenu extends StatelessWidget {
  const _PhotoMenu({
    required this.entry,
    required this.source,
    required this.actions,
    required this.child,
    this.closeOnDelete = false,
  });

  final GalleryEntry entry;
  final PhotoSource source;
  final GalleryActions actions;
  final Widget child;
  final bool closeOnDelete;

  @override
  Widget build(final BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onSecondaryTapUp: (details) => _open(context, details.globalPosition),
    onLongPressStart: (details) => _open(context, details.globalPosition),
    child: child,
  );

  Future<void> _open(final BuildContext context, final Offset pointer) async {
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final action = await showMenu<_Action>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(pointer) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem(
          value: _Action.copy,
          child: Row(
            spacing: 12,
            children: [const Icon(Icons.copy), Text(tr('Copy'))],
          ),
        ),
        if (actions.canDelete)
          PopupMenuItem(
            value: _Action.delete,
            child: Row(
              spacing: 12,
              children: [
                Icon(Icons.delete_outline, color: EdnaTheme.danger),
                Text(tr('Delete')),
              ],
            ),
          ),
      ],
    );
    if (action == null || !context.mounted) return;
    if (action == _Action.delete) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(tr('Delete screenshot?')),
          content: Text(
            tr('This permanently deletes {file} from the game PC.', {
              'file': entry.file,
            }),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('Cancel')),
            ),
            TextButton(
              key: const ValueKey('gallery-confirm-delete'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr('Delete')),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }

    void feedback(final String message) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    }

    try {
      if (action == _Action.copy) {
        final file = source.localFile(entry.file);
        await actions.copy(entry, file, () => source.thumbnail(entry, 1920));
        feedback(
          file == null
              ? tr('Preview copied to clipboard.')
              : tr('Image copied to clipboard.'),
        );
      } else {
        await actions.delete(entry);
        if (closeOnDelete &&
            context.mounted &&
            ModalRoute.of(context)?.isCurrent == true) {
          Navigator.pop(context);
        }
      }
    } on Object {
      feedback(
        action == _Action.copy
            ? tr('Could not copy the image.')
            : tr('Could not delete the screenshot.'),
      );
    }
  }
}

/// FileImage normally keys the cache on just the path and scale. The game
/// can reuse a screenshot number for a different picture.
class _PhotoFile extends FileImage {
  const _PhotoFile(super.file, this.modified);

  final DateTime? modified;

  @override
  bool operator ==(Object other) =>
      other is _PhotoFile && super == other && other.modified == modified;

  @override
  int get hashCode => Object.hash(super.hashCode, modified);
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
      return Image(
        image: ResizeImage(_PhotoFile(file, entry.modified), width: width),
        fit: fit,
        errorBuilder: (_, _, _) => _broken(),
      );
    }
    return FutureBuilder<Uint8List>(
      future: source.thumbnail(entry, width),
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
  const PhotoViewer({
    super.key,
    required this.entry,
    required this.source,
    this.actions = const GalleryActions(),
  });

  final GalleryEntry entry;
  final PhotoSource source;
  final GalleryActions actions;

  @override
  Widget build(final BuildContext context) {
    final local = source.localFile(entry.file) != null;
    final theme = Theme.of(context).textTheme;
    final details = entry.dimensionsAndSize;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(entry.file, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (details.isNotEmpty) Text(details, style: theme.labelMedium),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _PhotoMenu(
              entry: entry,
              source: source,
              actions: actions,
              closeOnDelete: true,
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
          ),
          Container(
            width: double.infinity,
            // Keep the photo in view when several fields wrap on a phone.
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.4,
            ),
            decoration: BoxDecoration(
              color: EdnaTheme.panelBg,
              border: Border(top: BorderSide(color: EdnaTheme.panelBorder)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SingleChildScrollView(
              primary: false,
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 24,
                runSpacing: 6,
                children: [
                  for (final (label, value) in entry.captureDetails)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: theme.labelSmall),
                        Text(value, style: theme.bodyMedium),
                      ],
                    ),
                  if (!local)
                    Text(
                      tr('reduced size, the original is on the server'),
                      style: theme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
