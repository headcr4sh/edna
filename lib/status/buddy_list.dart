import 'package:edna/hostile/hostile_commands.dart';
import 'package:edna/hostile/hostile_model.dart';
import 'package:edna/l10n/dates.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/hostile_panel.dart' show hostileReasonText;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:material_ui/material_ui.dart';

/// The friends of the player, see [Friend], and the commanders noticed in the
/// current system, see [NearbyCommander]: the hostile ones in red. Tapping a
/// commander opens their details with [open].
class BuddyList extends StatelessWidget {
  const BuddyList({super.key, required this.report, required this.open});

  final HostileReport report;
  final void Function(String name) open;

  @override
  Widget build(final BuildContext context) {
    final small = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: EdnaTheme.textMediumEmphasis);
    Widget heading(final String title, final IconData icon, final int count) =>
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: EdnaHeading(
            title,
            icon: icon,
            trailing: count == 0
                ? null
                : Text(
                    '$count',
                    style: EdnaTheme.numbers(color: EdnaTheme.orange),
                  ),
          ),
        );
    Widget note(final String text, final Key key) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Text(text, key: key, style: small),
    );
    final online = report.friends
        .where((f) => f.status == FriendStatus.online)
        .length;
    return ListView(
      key: const PageStorageKey('buddy-list'),
      padding: const EdgeInsets.only(bottom: 8),
      children: [
        heading(tr('Friends'), Icons.people_outline, online),
        if (report.friends.isEmpty)
          note(
            tr(
              'No friend reported yet. The game tells which friends are '
              'online when you log in, and when they come and go.',
            ),
            const ValueKey('friends-empty'),
          )
        else
          for (final f in report.friends) _friend(f),
        heading(
          tr('Nearby commanders'),
          Icons.radar,
          report.nearby.length,
        ),
        if (report.nearby.isEmpty)
          note(
            tr(
              'No commander noticed in this system yet. Commanders are '
              'listed when you target them or they write in the local '
              'chat, interdict or attack you.',
            ),
            const ValueKey('nearby-empty'),
          )
        else
          for (final n in report.nearby) _nearby(n, report.hostile(n.name)),
      ],
    );
  }

  Widget _friend(final Friend f) {
    final time = formatClock(f.at);
    final (color, status) = switch (f.status) {
      FriendStatus.online => (
        EdnaTheme.ok,
        tr('online since {time}', {'time': time}),
      ),
      FriendStatus.offline => (
        EdnaTheme.textDisabled,
        tr('offline since {time}', {'time': time}),
      ),
      FriendStatus.requested => (EdnaTheme.orange, tr('friend request')),
      FriendStatus.unknown => (EdnaTheme.textDisabled, tr('status unknown')),
    };
    return ListTile(
      key: ValueKey('friend-${commanderKey(f.name)}'),
      dense: true,
      leading: Icon(Icons.circle, size: 12, color: color),
      minLeadingWidth: 12,
      title: Text(
        tr('CMDR {name}', {'name': f.name}),
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(status),
      onTap: () => open(f.name),
      trailing: IconButton(
        key: ValueKey('friend-forget-${commanderKey(f.name)}'),
        tooltip: tr('Remove from this list'),
        icon: const Icon(Icons.person_remove_outlined, size: 18),
        onPressed: () => HostileCommands.instance.forgetFriend(f.name),
      ),
    );
  }

  Widget _nearby(final NearbyCommander n, final HostileCommander? hostile) {
    final tile = ListTile(
      key: ValueKey('nearby-${commanderKey(n.name)}'),
      dense: true,
      leading: Icon(
        hostile == null ? Icons.person_outline : Icons.gpp_maybe,
        color: hostile == null ? EdnaTheme.orange : EdnaTheme.danger,
      ),
      title: Text(
        tr('CMDR {name}', {'name': n.name}),
        overflow: TextOverflow.ellipsis,
        style: hostile == null
            ? null
            : TextStyle(color: EdnaTheme.danger, fontWeight: FontWeight.bold),
      ),
      subtitle: Text(
        [
          if (hostile != null) tr('Hostile commander'),
          ?n.ship,
          ?n.rank,
          tr('noticed {time}', {'time': formatClock(n.seen)}),
        ].join(' · '),
      ),
      onTap: () => open(n.name),
    );
    return hostile == null
        ? tile
        : Tooltip(message: hostileReasonText(hostile.reason), child: tile);
  }
}
