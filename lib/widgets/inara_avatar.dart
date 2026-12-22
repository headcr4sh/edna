import 'package:edna/chat/commander_info.dart' show CommanderDirectory;
import 'package:edna/inara/inara_commander.dart' show InaraCommander;
import 'package:edna/l10n/tr.dart';
import 'package:edna/network/remote_image_provider.dart'
    show remoteImageProvider;
import 'package:material_ui/material_ui.dart';

/// The profile picture of the commander [name] at Inara; [fallback] while
/// there is none (Inara knows them not, they have none, or it is not here
/// yet).
class InaraAvatar extends StatefulWidget {
  const InaraAvatar({
    super.key,
    required this.name,
    required this.directory,
    required this.size,
    required this.borderRadius,
    this.padding = EdgeInsets.zero,
    this.fallback = const SizedBox.shrink(),
  });

  final String name;
  final CommanderDirectory directory;
  final double size;
  final BorderRadius borderRadius;

  /// Around the picture, not around the [fallback].
  final EdgeInsets padding;
  final Widget fallback;

  @override
  State<InaraAvatar> createState() => _InaraAvatarState();
}

class _InaraAvatarState extends State<InaraAvatar> {
  late Future<InaraCommander?> _commander = widget.directory.inara(widget.name);

  @override
  void didUpdateWidget(final InaraAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.name != widget.name) {
      _commander = widget.directory.inara(widget.name);
    }
  }

  @override
  Widget build(final BuildContext context) => FutureBuilder(
    // Never the picture of the commander before.
    key: ValueKey(widget.name),
    future: _commander,
    builder: (final context, final found) {
      final image = found.data?.avatarImage;
      if (image == null) return widget.fallback;
      final ratio = MediaQuery.devicePixelRatioOf(context);
      return Image(
        image: remoteImageProvider(image, width: (widget.size * ratio).ceil()),
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        frameBuilder: (_, final picture, final frame, final sync) =>
            frame == null && !sync
            ? widget.fallback
            : Padding(
                padding: widget.padding,
                child: Tooltip(
                  message: tr('Profile picture at Inara'),
                  child: ClipRRect(
                    borderRadius: widget.borderRadius,
                    child: picture,
                  ),
                ),
              ),
        errorBuilder: (_, _, _) => widget.fallback,
      );
    },
  );
}
