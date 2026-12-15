import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/l10n/tr.dart';
import 'package:edna/frontier/frontier_auth.dart' show FrontierAuth;
import 'package:edna/network/protocol.dart' show FrontierAuthStatus;
import 'package:material_ui/material_ui.dart';

/// Where the player logs into and out of Frontier. Only shown by the E.D.N.A.
/// server, which performs the login; other instances just show its state in
/// the status and information dialog.
class FrontierAccountTile extends StatelessWidget {
  const FrontierAccountTile({super.key});

  @override
  Widget build(final BuildContext context) {
    final auth = FrontierAuth();
    return ListenableBuilder(
      // The client id the player enters decides whether they can log in.
      listenable: Listenable.merge([auth, EdnaAppSettings()]),
      builder: (final context, _) {
        final state = auth.state;
        // Without a client id a login cannot even start.
        final login = auth.hasClientId ? auth.login : null;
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
            tr(
              'Open this address in a browser on the machine the E.D.N.A. '
              'server runs on:\n{url}\n'
              'The login is performed by the server, so this device '
              'never sees your Frontier password. The browser will warn '
              'about the self-signed certificate of the server: accept '
              'it to continue.',
              {'url': state.loginUrl ?? '<none>'},
            ),
            [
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
              Wrap(spacing: 8, children: actions),
            ],
          ),
        );
      },
    );
  }
}
