import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/elite_spinner.dart';
import 'package:edna/wing/wing_model.dart';
import 'package:flutter/material.dart';
import 'package:edna/l10n/tr.dart';

/// The wing the player is in: who flies with them and what was said. Only
/// reachable while in a wing, see `_EdnaAppState._effectivePage`.
class WingPage extends StatelessWidget {
  const WingPage({super.key});

  @override
  Widget build(final BuildContext context) {
    final session = SessionStorage();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: session,
        builder: (final context, _) {
          if (session.isLoading) return const EliteSpinner(size: 80);
          final wing = session.wing;
          if (wing == null) {
            return Center(child: Text(tr('You are not in a wing.')));
          }
          return WingView(wing: wing);
        },
      ),
    );
  }
}

class WingView extends StatelessWidget {
  const WingView({super.key, required this.wing});

  final Wing wing;

  @override
  Widget build(final BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      key: const PageStorageKey('wing'),
      padding: const EdgeInsets.all(12),
      children: [
        _Section(
          title: tr('Wing members ({count})', {'count': wing.members.length}),
          children: [
            if (wing.members.isEmpty)
              Text(tr('Nobody else in the wing yet.'), style: text.bodySmall),
            for (final name in wing.members)
              ListTile(
                key: ValueKey('member-$name'),
                dense: true,
                leading: Icon(Icons.person, color: EdnaTheme.orange),
                title: Text(tr('CMDR {name}', {'name': name})),
              ),
          ],
        ),
        if (wing.invited.isNotEmpty)
          _Section(
            title: tr('Invited'),
            children: [
              for (final name in wing.invited)
                ListTile(
                  key: ValueKey('invited-$name'),
                  dense: true,
                  leading: const Icon(Icons.hourglass_empty),
                  title: Text(tr('CMDR {name}', {'name': name})),
                ),
            ],
          ),
        _Section(
          title: tr('Wing channel'),
          children: [
            if (wing.activity.isEmpty)
              Text(tr('Nothing happened yet.'), style: text.bodySmall),
            for (final e in wing.activity.reversed) _EntryTile(entry: e),
          ],
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(final BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: EdnaTheme.panelBg,
      border: Border.all(color: EdnaTheme.panelBorder),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: EdnaTheme.orange,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        ...children,
      ],
    ),
  );
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry});

  final WingEntry entry;

  @override
  Widget build(final BuildContext context) {
    final time = entry.at.toLocal().toString().substring(11, 16);
    final line = switch (entry.kind) {
      'joined' => tr('CMDR {name} joined the wing', {'name': entry.name}),
      'invited' => tr('CMDR {name} was invited', {'name': entry.name}),
      _ =>
        '${entry.name == 'You' ? tr('You') : entry.name}: ${entry.text ?? ''}',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text(
        '$time  $line',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          fontStyle: entry.kind == 'message' || entry.kind == 'sent'
              ? FontStyle.normal
              : FontStyle.italic,
        ),
      ),
    );
  }
}
