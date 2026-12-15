import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/l10n/tr.dart';
import 'package:edna/frontier/frontier_auth.dart' show FrontierAuth;
import 'package:edna/network/protocol.dart' show FrontierAuthStatus;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

/// Where the player logs into and out of Frontier. Only shown by the E.D.N.A.
/// server, which performs the login; other instances just show its state in
/// the status and information dialog.
///
/// A login opens the page of Frontier in the browser of this machine - the
/// one Frontier sends back to, see `FrontierAuth.redirectUri`. Where none
/// opens, the address is there to be copied.
class FrontierAccountTile extends StatefulWidget {
  const FrontierAccountTile({super.key, this.open = openLink});

  /// Opens an address in the browser, returns whether it did; tests put
  /// theirs in place of [openLink].
  final Future<bool> Function(Uri url) open;

  @override
  State<FrontierAccountTile> createState() => _FrontierAccountTileState();
}

class _FrontierAccountTileState extends State<FrontierAccountTile> {
  /// Whether the browser did not open the last address it was asked to.
  bool _noBrowser = false;

  Future<void> _logIn() async {
    final auth = FrontierAuth();
    await auth.login();
    await _openBrowser();
  }

  Future<void> _openBrowser() async {
    final url = FrontierAuth().state.loginUrl;
    if (FrontierAuth().state.status != FrontierAuthStatus.awaitingLogin ||
        url == null) {
      return;
    }
    final opened = await widget.open(Uri.parse(url));
    if (mounted) setState(() => _noBrowser = !opened);
  }

  Future<void> _copy(final String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(tr('Address copied'))));
  }

  @override
  Widget build(final BuildContext context) {
    final auth = FrontierAuth();
    return ListenableBuilder(
      // The client id the player enters decides whether they can log in.
      listenable: Listenable.merge([auth, EdnaAppSettings()]),
      builder: (final context, _) {
        final state = auth.state;
        // Without a client id a login cannot even start.
        final login = auth.hasClientId ? _logIn : null;
        final url = state.loginUrl;
        final scheme = Theme.of(context).colorScheme;
        final (
          String title,
          String? detail,
          List<Widget> actions,
        ) = switch (state.status) {
          FrontierAuthStatus.loggedIn => (
            tr('Logged in as {user}', {'user': state.user ?? '<unknown>'}),
            null,
            [
              OutlinedButton.icon(
                key: const ValueKey('frontier-logout'),
                onPressed: auth.logout,
                icon: const Icon(Icons.logout),
                label: Text(tr('Log out')),
              ),
            ],
          ),
          FrontierAuthStatus.awaitingLogin => (
            tr('Waiting for the login at Frontier'),
            [
              if (_noBrowser)
                tr(
                  'No browser could be opened. Copy this address into a '
                  'browser on this machine:',
                )
              else
                tr(
                  'Log in on the page of Frontier in your browser. If it did '
                  'not open, copy this address into a browser on this '
                  'machine:',
                ),
              url ?? '<none>',
              tr(
                'E.D.N.A. never sees your Frontier password. The browser '
                'will warn about the self-signed certificate of E.D.N.A.: '
                'accept it to continue.',
              ),
            ].join('\n'),
            [
              if (url != null) ...[
                FilledButton.icon(
                  key: const ValueKey('frontier-copy-link'),
                  onPressed: () => _copy(url),
                  icon: const Icon(Icons.copy),
                  label: Text(tr('Copy address')),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('frontier-open-browser'),
                  onPressed: _openBrowser,
                  icon: const Icon(Icons.open_in_browser),
                  label: Text(tr('Open in browser')),
                ),
              ],
              TextButton(
                onPressed: auth.cancelLogin,
                child: Text(tr('Do it later')),
              ),
            ],
          ),
          FrontierAuthStatus.failed ||
          FrontierAuthStatus.loggedOut when login == null => (
            tr('No Frontier client id'),
            tr(
              'This build of E.D.N.A. has no client id of its own. Enter one '
              'under Frontier Login to log in.',
            ),
            [
              FilledButton.icon(
                key: const ValueKey('frontier-login'),
                onPressed: null,
                icon: const Icon(Icons.login),
                label: Text(tr('Log in with Frontier')),
              ),
            ],
          ),
          FrontierAuthStatus.failed => (
            tr('The login at Frontier did not work'),
            state.message,
            [
              FilledButton.icon(
                key: const ValueKey('frontier-login'),
                onPressed: login,
                icon: const Icon(Icons.login),
                label: Text(tr('Try again')),
              ),
            ],
          ),
          FrontierAuthStatus.loggedOut => (
            tr('Not logged in'),
            tr(
              'E.D.N.A. needs to know which player it is reading the '
              'journal of and may ask Frontier for information about the '
              'galaxy.',
            ),
            [
              FilledButton.icon(
                key: const ValueKey('frontier-login'),
                onPressed: login,
                icon: const Icon(Icons.login),
                label: Text(tr('Log in with Frontier')),
              ),
            ],
          ),
        };
        return ListTile(
          leading: Icon(
            state.status == FrontierAuthStatus.loggedIn
                ? Icons.account_circle
                : Icons.account_circle_outlined,
          ),
          title: Text(title),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (detail != null)
                SelectableText(
                  detail,
                  style: TextStyle(
                    color: state.status == FrontierAuthStatus.failed
                        ? scheme.error
                        : scheme.onSurfaceVariant,
                  ),
                ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ],
          ),
        );
      },
    );
  }
}
