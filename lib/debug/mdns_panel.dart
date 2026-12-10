import 'dart:async' show unawaited;

import 'package:edna/l10n/tr.dart';
import 'package:edna/network/device_os.dart'
    show operatingSystemIcon, operatingSystemName;
import 'package:edna/network/mdns_manager.dart';
import 'package:edna/network/trust.dart' show EdnaTrust;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_shapes.dart' show HudCutBorder;
import 'package:material_ui/material_ui.dart';

const TextStyle _mono = TextStyle(
  fontFamily: 'monospace',
  fontSize: 12,
  height: 1.35,
  color: EdnaTheme.textHighEmphasis,
);

/// The E.D.N.A. servers mDNS finds on the network, with what they announce.
class MdnsPanel extends StatelessWidget {
  const MdnsPanel({super.key, required this.mdns, this.ownId});

  final MdnsManager mdns;

  /// The server id of this instance, to mark its own announcement.
  final String? ownId;

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: mdns,
    builder: (final context, _) {
      final servers = [...mdns.services, ...mdns.pendingServices];
      return ListView(
        key: const ValueKey('mdns-list'),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
        children: [
          _Status(mdns: mdns, count: servers.length),
          if (servers.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                tr('No E.D.N.A. servers found on the network.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: EdnaTheme.label),
              ),
            ),
          for (final s in servers)
            _ServerTile(server: s, own: ownId != null && s.serverId == ownId),
        ],
      );
    },
  );
}

/// Whether discovery and the announcement run, the last error and a rescan.
class _Status extends StatelessWidget {
  const _Status({required this.mdns, required this.count});

  final MdnsManager mdns;
  final int count;

  @override
  Widget build(final BuildContext context) {
    final error = mdns.lastError;
    final port = mdns.announcedPort;
    return Container(
      key: const ValueKey('mdns-status'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: ShapeDecoration(
        color: EdnaTheme.orange.withValues(alpha: 0.05),
        shape: HudCutBorder(
          cut: 8,
          side: BorderSide(color: EdnaTheme.orange.withValues(alpha: 0.3)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _Lamp(
                      on: mdns.isDiscovering,
                      label: mdns.isDiscovering
                          ? tr('Searching')
                          : tr('Not searching'),
                    ),
                    _Lamp(
                      on: mdns.isAnnouncing,
                      label: mdns.isAnnouncing && port != null
                          ? tr('Announced on port {port}', {'port': '$port'})
                          : tr('Not announced'),
                    ),
                    Text(
                      '$ednaServiceType · ${tr('{n} found', {'n': '$count'})}',
                      style: _mono.copyWith(color: EdnaTheme.label),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                key: const ValueKey('mdns-rescan'),
                onPressed: () => unawaited(mdns.rescan()),
                icon: const Icon(Icons.refresh, size: 16),
                label: Text(tr('Search again')),
              ),
            ],
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                error,
                key: const ValueKey('mdns-error'),
                style: _mono.copyWith(color: EdnaTheme.danger),
              ),
            ),
        ],
      ),
    );
  }
}

/// A status light and what it means.
class _Lamp extends StatelessWidget {
  const _Lamp({required this.on, required this.label});

  final bool on;
  final String label;

  @override
  Widget build(final BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        on ? Icons.circle : Icons.circle_outlined,
        size: 10,
        color: on ? EdnaTheme.ok : EdnaTheme.label,
      ),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontSize: 13)),
    ],
  );
}

/// One server: its name and address, what it announces and the raw record.
class _ServerTile extends StatelessWidget {
  const _ServerTile({required this.server, required this.own});

  final MdnsService server;
  final bool own;

  @override
  Widget build(final BuildContext context) {
    final s = server;
    final accent = EdnaTheme.orange;
    final txt = s.attributes.entries.toList()
      ..sort((final a, final b) => a.key.compareTo(b.key));
    final game = s.attributes['game'];
    final rows = <(String, String?)>[
      (tr('Instance'), s.deviceName == null ? null : s.name),
      (tr('Host name'), s.hostname),
      (tr('Addresses'), s.addresses.isEmpty ? null : s.addresses.join('\n')),
      (
        tr('Operating system'),
        s.os == null ? null : operatingSystemName(s.os!),
      ),
      (tr('E.D.N.A. version'), s.version),
      (tr('Game version'), game == null || game.isEmpty ? null : game),
      (tr('Server id'), s.serverId),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        key: ValueKey('mdns-server-${s.name}'),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: ShapeDecoration(
          color: accent.withValues(alpha: 0.05),
          shape: HudCutBorder(
            cut: 8,
            side: BorderSide(color: accent.withValues(alpha: 0.45)),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(operatingSystemIcon(s.os), size: 22, color: accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.displayName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: EdnaTheme.textHighEmphasis,
                        ),
                      ),
                      SelectableText(
                        s.isConnectable ? s.endpoint : tr('No address yet'),
                        style: _mono.copyWith(color: accent),
                      ),
                    ],
                  ),
                ),
                if (own) _Badge(tr('This device'), accent),
                if (!s.resolved) ...[
                  const SizedBox(width: 6),
                  _Badge(tr('Unresolved'), EdnaTheme.warn),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Table(
              columnWidths: const {
                0: IntrinsicColumnWidth(),
                1: FlexColumnWidth(),
              },
              children: [
                for (final (label, value) in rows)
                  if (value != null)
                    TableRow(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 16, bottom: 3),
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 12,
                              color: EdnaTheme.label,
                            ),
                          ),
                        ),
                        SelectableText(value, style: _mono),
                      ],
                    ),
              ],
            ),
            if (txt.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                tr('TXT record').toUpperCase(),
                style: TextStyle(
                  fontFamily: EdnaTheme.fontFamily,
                  fontSize: 11,
                  letterSpacing: 1.2,
                  color: EdnaTheme.label,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                key: ValueKey('mdns-txt-${s.name}'),
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                color: Colors.black.withValues(alpha: 0.35),
                child: SelectableText.rich(
                  TextSpan(
                    style: _mono,
                    children: [
                      for (final (i, e) in txt.indexed) ...[
                        if (i > 0) const TextSpan(text: '\n'),
                        TextSpan(
                          text: e.key,
                          style: TextStyle(color: accent),
                        ),
                        TextSpan(
                          text: '=',
                          style: TextStyle(color: EdnaTheme.label),
                        ),
                        TextSpan(text: e.value),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(final BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(border: Border.all(color: color)),
    child: Text(text, style: TextStyle(fontSize: 12, color: color)),
  );
}

/// The server id of this instance, if it has one yet.
String? ownServerId() =>
    EdnaTrust().isInitialized ? EdnaTrust().identity.id : null;
