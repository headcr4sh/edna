import 'dart:async' show unawaited;
import 'dart:convert' show base64Decode;
import 'dart:io';
import 'dart:math' show max;
import 'dart:typed_data';

import 'package:edna/widgets/edna_heading.dart';
import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/camera/gallery.dart';
import 'package:edna/camera/gallery_actions.dart';
import 'package:edna/data/remote_data.dart' show RemoteData;
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/numbers.dart' show formatDecimal;
import 'package:edna/l10n/tr.dart';
import 'package:edna/navigation.dart'
    show showSystemOnGalaxyMap, showSystemOnSystemMap;
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_loader.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart'
    show BrowserContextMenu, LogicalKeyboardKey;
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
                child: EdnaHeading(day.key),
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

  /// With what opens the value on its page, `null` if it has none.
  List<(String, String, VoidCallback?)> get captureDetails => [
    (tr('Date and time'), formatDateTime(at, seconds: true), null),
    if (commander case final name?) (tr('Commander'), name, null),
    if (system case final name?)
      (
        name == body ? "${tr('System')} / ${tr('Body')}" : tr('System'),
        name,
        () => showSystemOnSystemMap(
          name,
          address: systemAddress,
          body: name == body ? body : null,
        ),
      ),
    if (systemAddress case final address?)
      (tr('System address'), address, null),
    if (body case final name? when name != system)
      (
        tr('Body'),
        name,
        // Without a system, nothing tells where to look for the body.
        switch (system) {
          final system? => () => showSystemOnSystemMap(
            system,
            address: systemAddress,
            body: name,
          ),
          null => null,
        },
      ),
    if (originalFile case final name? when name != file)
      (tr('Original filename'), name, null),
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
      enableTapToDismiss: false,
      hoverDelay: const Duration(milliseconds: 350),
      dismissDelay: const Duration(milliseconds: 250),
      positionDelegate: (p) => positionDependentBox(
        size: p.overlaySize,
        childSize: p.tooltipSize,
        target: p.target,
        verticalOffset: p.targetSize.height / 2,
        preferBelow: true,
      ),
      tooltipBuilder: (context, animation) =>
          FadeTransition(opacity: animation, child: _PhotoTooltip(entry)),
      child: InkWell(
        key: ValueKey('photo-${entry.file}'),
        onTap: () {
          RawTooltip.dismissAllToolTips();
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (final context) =>
                  PhotoViewer(entry: entry, source: source, actions: actions),
            ),
          );
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Photo(entry: entry, source: source, width: 480),
            if (entry.highRes)
              Positioned(
                top: 5,
                right: 5,
                child: Semantics(
                  label: tr('High-resolution screenshot'),
                  excludeSemantics: true,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: EdnaTheme.panelBg,
                      border: EdnaTheme.frame(color: EdnaTheme.orange),
                    ),
                    child: Text(
                      tr('HI-RES'),
                      style: TextStyle(
                        color: EdnaTheme.orange,
                        fontSize: EdnaTheme.fontTiny,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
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
                  style: const TextStyle(fontSize: EdnaTheme.fontSmall),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PhotoTooltip extends StatefulWidget {
  const _PhotoTooltip(this.entry);

  final GalleryEntry entry;

  @override
  State<_PhotoTooltip> createState() => _PhotoTooltipState();
}

class _PhotoTooltipState extends State<_PhotoTooltip> {
  final _horizontalScroll = ScrollController();

  @override
  void dispose() {
    _horizontalScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final theme = Theme.of(context).textTheme;
    final details = entry.dimensionsAndSize;
    Text line(String value, TextStyle? style) =>
        Text(value, style: style, softWrap: false, maxLines: 1);
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Material(
        color: EdnaTheme.panelBg,
        shape: EdnaTheme.panelShape(color: EdnaTheme.orange, holo: false),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          primary: false,
          // Lay out all text at its natural width. Scroll when a line is
          // longer than the viewport, without wrapping or losing any data.
          child: Scrollbar(
            controller: _horizontalScroll,
            thumbVisibility: true,
            thickness: 4,
            child: SingleChildScrollView(
              controller: _horizontalScroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  line(entry.file, theme.titleSmall),
                  if (entry.highRes)
                    line(tr('High-resolution screenshot'), theme.labelMedium),
                  if (entry.hasCaptureDetails) ...[
                    if (details.isNotEmpty) line(details, theme.labelMedium),
                    Table(
                      defaultColumnWidth: const IntrinsicColumnWidth(),
                      children: [
                        for (final (label, value, _) in entry.captureDetails)
                          TableRow(
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(
                                  right: 14,
                                  top: 2,
                                ),
                                child: line(label, theme.bodySmall),
                              ),
                              line(value, theme.bodyMedium),
                            ],
                          ),
                      ],
                    ),
                  ] else
                    line(
                      formatDateTime(entry.modified ?? entry.at, seconds: true),
                      theme.bodyMedium,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _Action { copy, reveal, delete }

/// A secondary click or a long press on either the tile or the open photo.
class _PhotoMenu extends StatelessWidget {
  const _PhotoMenu({
    required this.entry,
    required this.source,
    required this.actions,
    required this.child,
    this.closeOnDelete = false,
    this.canDrag = true,
  });

  final GalleryEntry entry;
  final PhotoSource source;
  final GalleryActions actions;
  final Widget child;
  final bool closeOnDelete;
  final bool canDrag;

  @override
  Widget build(final BuildContext context) => CallbackShortcuts(
    // From the keyboard too, at the middle of the photo: the menu key or
    // Shift+F10, as elsewhere on the desktop.
    bindings: {
      const SingleActivator(LogicalKeyboardKey.contextMenu): () =>
          _openFromKeyboard(context),
      const SingleActivator(LogicalKeyboardKey.f10, shift: true): () =>
          _openFromKeyboard(context),
    },
    child: GestureDetector(
      supportedDevices: const {PointerDeviceKind.mouse},
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (details) => _open(context, details.globalPosition),
      onPanStart: canDrag && actions.canUseFiles ? (_) => _drag(context) : null,
      // Holding the mouse button before dragging must not open the touch menu.
      child: GestureDetector(
        supportedDevices: const {
          PointerDeviceKind.touch,
          PointerDeviceKind.stylus,
          PointerDeviceKind.invertedStylus,
        },
        behavior: HitTestBehavior.opaque,
        onLongPressStart: (details) => _open(context, details.globalPosition),
        child: child,
      ),
    ),
  );

  void _openFromKeyboard(final BuildContext context) {
    final box = context.findRenderObject()! as RenderBox;
    unawaited(_open(context, box.localToGlobal(box.size.center(Offset.zero))));
  }

  Future<void> _drag(BuildContext context) async {
    RawTooltip.dismissAllToolTips();
    try {
      await actions.drag(entry);
    } on Object {
      if (!context.mounted) return;
      _feedback(context, tr('Could not drag the screenshot.'));
    }
  }

  void _feedback(BuildContext context, String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _open(final BuildContext context, final Offset pointer) async {
    RawTooltip.dismissAllToolTips();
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
        if (actions.canUseFiles)
          PopupMenuItem(
            value: _Action.reveal,
            child: Row(
              spacing: 12,
              children: [
                const Icon(Icons.folder_open),
                Flexible(child: Text(tr('Open containing folder'))),
              ],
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

    try {
      if (action == _Action.copy) {
        final file = source.localFile(entry.file);
        await actions.copy(entry, file, () => source.thumbnail(entry, 1920));
        if (!context.mounted) return;
        _feedback(
          context,
          file == null
              ? tr('Preview copied to clipboard.')
              : tr('Image copied to clipboard.'),
        );
      } else if (action == _Action.reveal) {
        await actions.reveal(entry);
      } else {
        await actions.delete(entry);
        if (closeOnDelete &&
            context.mounted &&
            ModalRoute.of(context)?.isCurrent == true) {
          Navigator.pop(context);
        }
      }
    } on Object {
      if (!context.mounted) return;
      _feedback(context, switch (action) {
        _Action.copy => tr('Could not copy the image.'),
        _Action.reveal => tr('Could not open the containing folder.'),
        _Action.delete => tr('Could not delete the screenshot.'),
      });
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
        return const Center(child: EliteLoader());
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
class PhotoViewer extends StatefulWidget {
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
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  final _transform = TransformationController();

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  /// Closes the photo, which covers the pages, and goes to one of them.
  void _jump(final VoidCallback open) {
    unawaited(Navigator.of(context).maybePop());
    open();
  }

  @override
  Widget build(final BuildContext context) {
    final entry = widget.entry;
    final source = widget.source;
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
            child: InteractiveViewer(
              transformationController: _transform,
              child: ValueListenableBuilder(
                valueListenable: _transform,
                builder: (context, transform, child) => _PhotoMenu(
                  entry: entry,
                  source: source,
                  actions: widget.actions,
                  closeOnDelete: true,
                  // A zoomed photo still needs the drag gesture for panning.
                  canDrag: local && transform.getMaxScaleOnAxis() <= 1.000001,
                  child: child!,
                ),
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
              border: Border(top: EdnaTheme.frameSide()),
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
                  for (final (label, value, open) in entry.captureDetails)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: theme.labelSmall),
                        if (open == null)
                          Text(value, style: theme.bodyMedium)
                        else
                          InkWell(
                            onTap: () => _jump(open),
                            child: Text(
                              value,
                              style: theme.bodyMedium?.copyWith(
                                color: EdnaTheme.orange,
                                decoration: TextDecoration.underline,
                                decorationColor: EdnaTheme.orange,
                              ),
                            ),
                          ),
                      ],
                    ),
                  if (entry.system case final system?)
                    OutlinedButton.icon(
                      onPressed: () => _jump(
                        () => showSystemOnGalaxyMap(
                          system,
                          address: entry.systemAddress,
                        ),
                      ),
                      icon: const Icon(Icons.blur_circular, size: 18),
                      label: Text(tr('Show on the galaxy map')),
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
