import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/version.dart' show ednaVersion;
import 'package:material_ui/material_ui.dart';

/// Where newer versions of E.D.N.A. are found.
final Uri _releases = Uri.https('github.com', '/headcr4sh/edna/releases');

/// All a version of E.D.N.A. which its developers switched off shows, see
/// `ClientVersions`: that it is, and where a newer one is.
class EdnaBlockedApp extends StatelessWidget {
  const EdnaBlockedApp({super.key});

  @override
  Widget build(final BuildContext context) => MaterialApp(
    title: 'E.D.N.A.',
    darkTheme: EdnaTheme.darkTheme,
    theme: EdnaTheme.darkTheme,
    themeMode: ThemeMode.dark,
    builder: (context, child) =>
        EdnaTheme.backdrop(child ?? const SizedBox.shrink()),
    // Below the MaterialApp, so that the theme is the one of E.D.N.A.
    home: Builder(
      builder: (final context) => Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.block,
                  size: 48,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: 16),
                Text(
                  tr('E.D.N.A. {version} has been switched off.', {
                    'version': ednaVersion,
                  }),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  tr(
                    'Its developers found a fault in this version and switched '
                    'it off. It sends nothing to any service any more. Please '
                    'install a newer version.',
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: () => openLink(_releases),
                  icon: const Icon(Icons.open_in_new),
                  label: Text(tr('Download E.D.N.A.')),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
