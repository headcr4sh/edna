import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/network/client_versions.dart' show ClientVersions;
import 'package:edna/version.dart' show ednaReleasesUrl;
import 'package:material_ui/material_ui.dart';

/// Tells the player that a newer stable version of E.D.N.A. is out, as the
/// list of the versions says (`latest`, see [ClientVersions.newer]).
/// Dismissed, it stays away while E.D.N.A. runs - unless a still newer
/// version comes out - and is back at the next start, so that no update is
/// missed.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key, this.versions});

  /// For tests; else [ClientVersions.instance].
  final ClientVersions? versions;

  @override
  Widget build(final BuildContext context) {
    final versions = this.versions ?? ClientVersions.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([versions.newer, versions.dismissed]),
      builder: (final context, _) {
        final newer = versions.newer.value;
        if (newer == null || newer == versions.dismissed.value) {
          return const SizedBox.shrink();
        }
        return MaterialBanner(
          key: const ValueKey('update-banner'),
          leading: const Icon(Icons.system_update_alt),
          content: Text(
            tr('E.D.N.A. {latest} is available; this is {version}.', {
              'latest': newer,
              'version': versions.version,
            }),
          ),
          actions: [
            TextButton(
              onPressed: () => openLink(ednaReleasesUrl),
              child: Text(tr('Download E.D.N.A.')),
            ),
            TextButton(
              key: const ValueKey('update-dismiss'),
              onPressed: () => versions.dismissed.value = newer,
              child: Text(tr('Dismiss')),
            ),
          ],
        );
      },
    );
  }
}
