import 'package:edna/network/device_os.dart'
    show operatingSystemIcon, operatingSystemName;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'dart:async' show Timer;
import 'dart:io' show Platform;

import 'package:edna/nav_structure.dart';
import 'package:edna/network/client_display.dart';
import 'package:edna/network/mdns_manager.dart';
import 'package:edna/player_journal/status.dart' show PlayerLocation;
import 'package:edna/network/pairing.dart';
import 'package:edna/network/trust.dart';
import 'package:edna/network/web_client.dart' show isWebFingerprint;
import 'package:edna/network/websocket_server.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'
    show FilteringTextInputFormatter, LogicalKeyboardKey;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Whether this platform has a camera the QR code of a server can be scanned
/// with.
bool get canScanQrCodes =>
    Platform.isAndroid || Platform.isIOS || Platform.isMacOS;

/// The operating system of [client]: as it told, or - for browsers of older
/// versions, which did not tell - `web`.
String? _osOfClient(final PairedPeer client) =>
    client.os ?? (isWebFingerprint(client.fingerprint) ? 'web' : null);

/// The clients a server is paired with, listed in place: each can be unpaired,
/// and new ones can be paired.
class PairedClientsList extends StatelessWidget {
  const PairedClientsList({super.key});

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      EdnaTrust(),
      WebsocketServer().connectionChanges,
    ]),
    builder: (final context, _) {
      final server = WebsocketServer();
      final clients = EdnaTrust().clients;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (clients.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                tr(
                  'No device is paired yet. Only paired devices can connect to '
                  'this E.D.N.A. server.',
                ),
              ),
            ),
          for (final client in clients)
            ListTile(
              leading: Icon(operatingSystemIcon(_osOfClient(client))),
              title: Text(client.name),
              subtitle: Text(
                [
                  if (_osOfClient(client) case final os?)
                    operatingSystemName(os),
                  if (client.display.isPinned)
                    describePin(client.display)
                  else
                    client.id,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!server.isRunning)
                    LinkBadge(LinkBadgeState.idle, tr('Server stopped'))
                  else if (server.isClientConnected(client.fingerprint))
                    LinkBadge(LinkBadgeState.up, tr('Connected'))
                  else
                    LinkBadge(LinkBadgeState.idle, tr('Not connected')),
                  IconButton(
                    key: ValueKey('client-display-${client.id}'),
                    icon: const Icon(Icons.phonelink_setup),
                    tooltip: tr('What this device shows'),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (final context) =>
                          ClientDisplayDialog(clientId: client.id),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.link_off),
                    tooltip: tr('Unpair'),
                    onPressed: () => EdnaTrust().forgetClient(client.id),
                  ),
                ],
              ),
            ),
          if (server.startFailure case final failure?)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(failure, style: TextStyle(color: EdnaTheme.warn)),
            ),
          if (server.browsersConnecting > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: LinkBadge(
                LinkBadgeState.pending,
                tr('{count} browser(s) connecting…', {
                  'count': server.browsersConnecting,
                }),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FilledButton.icon(
              icon: const Icon(Icons.qr_code_2),
              label: Text(tr('Pair new device')),
              onPressed: () => showPairingModeDialog(context),
            ),
          ),
        ],
      );
    },
  );
}

/// The pages a client can be pinned to, in words: the section, or the
/// section and the page.
String describePin(final ClientDisplay display) {
  final section = display.pinnedSection;
  if (section == null) return tr('Whole app');
  final title = sectionTitle(section, PlayerLocation.unknown);
  final items = navItems[section]!;
  final page = display.page;
  if (page == null) return tr('{section}: all pages', {'section': title});
  if (items.length < 2) return title;
  final item = items.firstWhere((final i) => i.page == page);
  return '$title › ${tr(item.label)}';
}

/// Chooses what the paired client [clientId] shows, see [ClientDisplay]: the
/// whole app, one section or one page, and how its screen is held. Takes
/// effect at once, also on the client if it is connected.
class ClientDisplayDialog extends StatelessWidget {
  const ClientDisplayDialog({super.key, required this.clientId});

  final String clientId;

  /// Every choice of pages: the whole app, then per section the section -
  /// if it has more than one page - and each of its pages.
  static List<ClientDisplay> get _pins => [
    ClientDisplay.standard,
    for (final section in NavSection.values) ...[
      if (navItems[section]!.length > 1) ClientDisplay(section: section),
      for (final item in navItems[section]!) ClientDisplay(page: item.page),
    ],
  ];

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: EdnaTrust(),
    builder: (final context, _) {
      final client = EdnaTrust().clients
          .where((final c) => c.id == clientId)
          .firstOrNull;
      if (client == null) return const SizedBox.shrink();
      final display = client.display;
      void choose(final ClientDisplay chosen) =>
          EdnaTrust().setClientDisplay(clientId, chosen);
      final pin = ClientDisplay(section: display.section, page: display.page);
      return AlertDialog(
        title: Text(client.name),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Shows')),
              DropdownButton<ClientDisplay>(
                key: const ValueKey('client-pin'),
                isExpanded: true,
                value: pin,
                items: [
                  for (final option in _pins)
                    DropdownMenuItem(
                      value: option,
                      child: Text(
                        describePin(option),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (final chosen) {
                  if (chosen == null) return;
                  choose(
                    ClientDisplay(
                      section: chosen.section,
                      page: chosen.page,
                      orientation: display.orientation,
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  'Pinned to a section, the device shows only its pages; '
                  'pinned to a page, it shows no navigation at all. Its '
                  'preferences and its information stay reachable.',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              Text(tr('Screen orientation')),
              const SizedBox(height: 8),
              SegmentedButton<ClientOrientation>(
                key: const ValueKey('client-orientation'),
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: ClientOrientation.auto,
                    label: Text(tr('Device decides')),
                  ),
                  ButtonSegment(
                    value: ClientOrientation.portrait,
                    icon: const Icon(Icons.stay_current_portrait),
                    label: Text(tr('Portrait')),
                  ),
                  ButtonSegment(
                    value: ClientOrientation.landscape,
                    icon: const Icon(Icons.stay_current_landscape),
                    label: Text(tr('Landscape')),
                  ),
                ],
                selected: {display.orientation},
                onSelectionChanged: (final chosen) =>
                    choose(display.withOrientation(chosen.single)),
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  'Phones and tablets hold their screen this way; browsers '
                  'only in fullscreen, desktop windows not at all.',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Close')),
          ),
        ],
      );
    },
  );
}

/// Puts the server into pairing mode and shows the QR code and the six digit
/// code a client needs. Closes itself once a client got paired or the time ran
/// out.
Future<void> showPairingModeDialog(final BuildContext context) async {
  final server = WebsocketServer();
  if (!server.isRunning) {
    await showDialog<void>(
      context: context,
      builder: (final context) => AlertDialog(
        title: Text(tr('Server not running')),
        content: Text(
          server.startFailure ??
              tr(
                'Pairing needs the E.D.N.A. server, which only runs while the '
                'game does and E.D.N.A. is in server mode.',
              ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Close')),
          ),
        ],
      ),
    );
    return;
  }
  server.startPairing();
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (final context) => _PairingModeDialog(server: server),
  );
  server.stopPairing();
}

class _PairingModeDialog extends StatefulWidget {
  const _PairingModeDialog({required this.server});

  final WebsocketServer server;

  @override
  State<_PairingModeDialog> createState() => _PairingModeDialogState();
}

class _PairingModeDialogState extends State<_PairingModeDialog> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    widget.server.pairing.addListener(_onChange);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    widget.server.pairing.removeListener(_onChange);
    super.dispose();
  }

  /// The pairing mode ends with the first success, or after too many wrong
  /// codes, or when it timed out.
  void _onChange() {
    if (widget.server.pairing.value == null && mounted) {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(final BuildContext context) {
    final session = widget.server.pairing.value;
    final url = widget.server.pairingUrl;
    if (session == null || url == null) {
      return const SizedBox.shrink();
    }
    // The barrier does not dismiss this dialog - a mis-tap next to the QR code
    // must not end the pairing mode - and Flutter ties Escape to the barrier.
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Focus(autofocus: true, child: _dialog(context, url, session)),
    );
  }

  Widget _dialog(
    final BuildContext context,
    final PairingUrl url,
    final PairingSession session,
  ) {
    final remaining = session.expiresAt.difference(DateTime.now());
    final seconds = remaining.inSeconds.clamp(0, 1 << 30);
    final code = session.code;
    return AlertDialog(
      title: Text(tr('Pair a new device')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(
                'Scan this QR code with E.D.N.A. on the other device, or enter '
                'the code there.',
              ),
            ),
            const SizedBox(height: 16),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              // Not `QrImageView`: it is built on a `LayoutBuilder`, which an
              // `AlertDialog` cannot ask for its intrinsic size.
              child: SizedBox.square(
                dimension: 220,
                child: CustomPaint(
                  painter: QrPainter(
                    data: url.toString(),
                    version: QrVersions.auto,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: Colors.black,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SelectableText(
              '${code.substring(0, 3)} ${code.substring(3)}',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                letterSpacing: 4,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            ...[
              const SizedBox(height: 8),
              Text(
                tr('Valid for another {time} minutes.', {
                  'time':
                      '${seconds ~/ 60}:'
                      '${(seconds % 60).toString().padLeft(2, '0')}',
                }),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Text(tr('Or pair by address:')),
              for (final host in url.hosts)
                SelectableText(
                  host.contains(':')
                      ? '[$host]:${url.port}'
                      : '$host:${url.port}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              const SizedBox(height: 8),
              // Browsers need no app: the server delivers its web client, which
              // asks for the same code.
              Text(tr('Or open in a browser and enter the code:')),
              for (final host in url.hosts)
                SelectableText(
                  host.contains(':')
                      ? 'https://[$host]:${url.port}/'
                      : 'https://$host:${url.port}/',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
      ],
    );
  }
}

/// The servers a client is paired with, listed in place: tap one to use it,
/// forget it, pair with one found in the network, scan a QR code or enter an
/// address and code.
///
/// [onSelected] is called after the server in use changed.
class PairedServersList extends StatelessWidget {
  const PairedServersList({
    super.key,
    required this.selectedId,
    required this.onSelected,
  });

  final String? selectedId;
  final void Function(PairedPeer? server) onSelected;

  /// Where [server] was reached, and on which operating system it runs: as
  /// it told when pairing or connecting, else as it announces in the network.
  static String _serverLine(final PairedPeer server) {
    final os =
        server.os ??
        MdnsManager.instance.services
            .where((s) => s.serverId == server.id)
            .map((s) => s.os)
            .nonNulls
            .firstOrNull;
    return [
      '${server.host}:${server.port}',
      if (os != null) operatingSystemName(os),
    ].join(' · ');
  }

  Future<void> _paired(final Future<PairedPeer?> pairing) async {
    final paired = await pairing;
    if (paired != null) onSelected(paired);
  }

  /// What the connection to [server] is doing: only the server this device
  /// follows has one.
  Widget _serverBadge(
    final PairedPeer server, {
    required final bool announced,
  }) {
    if (server.id != selectedId) {
      return announced
          ? LinkBadge(LinkBadgeState.idle, tr('In network'))
          : LinkBadge(LinkBadgeState.idle, tr('Not selected'));
    }
    return switch (serverLinkState.value) {
      ServerLinkState.connected => LinkBadge(
        LinkBadgeState.up,
        tr('Connected'),
      ),
      ServerLinkState.connecting => LinkBadge(
        LinkBadgeState.pending,
        tr('Connecting…'),
      ),
      ServerLinkState.failed => LinkBadge(
        LinkBadgeState.down,
        tr('Connection failed'),
      ),
      null => LinkBadge(LinkBadgeState.idle, tr('Not connected')),
    };
  }

  @override
  Widget build(final BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      EdnaTrust(),
      MdnsManager.instance,
      serverLinkState,
      serverConnectionIssue,
    ]),
    builder: (final context, _) {
      final servers = EdnaTrust().servers;
      // Servers of the network this device is not paired with: recognized by
      // their id, or - for servers which announce none - by their address.
      final discovered = MdnsManager.instance.services
          .where(
            (final s) =>
                s.isConnectable &&
                !servers.any(
                  (p) => s.serverId != null
                      ? p.id == s.serverId
                      : p.host == s.host && p.port == s.port,
                ),
          )
          .toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (servers.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                tr(
                  'No server is paired yet. Put the server into pairing mode '
                  'in its preferences, then scan its QR code or enter its '
                  'address and code.',
                ),
              ),
            ),
          for (final server in servers)
            ListTile(
              key: ValueKey('paired-server-${server.id}'),
              leading: Icon(
                server.id == selectedId
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
              ),
              title: Text(server.name),
              subtitle: Text(
                server.id == selectedId &&
                        serverLinkState.value == ServerLinkState.failed &&
                        serverConnectionIssue.value != null
                    ? '${_serverLine(server)}\n'
                          '${serverConnectionIssue.value}'
                    : _serverLine(server),
              ),
              isThreeLine:
                  server.id == selectedId &&
                  serverLinkState.value == ServerLinkState.failed &&
                  serverConnectionIssue.value != null,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _serverBadge(
                    server,
                    announced: MdnsManager.instance.services.any(
                      (s) => s.serverId == server.id,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.link_off),
                    tooltip: tr('Forget this server'),
                    onPressed: () async {
                      await EdnaTrust().forgetServer(server.id);
                      if (server.id == selectedId) onSelected(null);
                    },
                  ),
                ],
              ),
              onTap: () => onSelected(server),
            ),
          if (discovered.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(
                tr(
                  'Found in your network, not paired yet. Tap one and enter '
                  'the code its server shows:',
                ),
              ),
            ),
            for (final svc in discovered)
              ListTile(
                leading: const Icon(Icons.dns_outlined),
                key: ValueKey('discovered-${svc.serverId ?? svc.name}'),
                title: Text(svc.displayName),
                subtitle: Text(
                  [
                    svc.endpoint,
                    if (svc.os != null) operatingSystemName(svc.os!),
                    if (svc.version != null) 'v${svc.version}',
                  ].join(' · '),
                ),
                onTap: () => _paired(
                  showPairManuallyDialog(
                    context,
                    host: svc.host,
                    port: svc.port,
                    serverName: svc.displayName,
                  ),
                ),
              ),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.pin_outlined),
                  label: Text(tr('Pair with code…')),
                  onPressed: () => _paired(showPairManuallyDialog(context)),
                ),
                if (canScanQrCodes)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.qr_code_scanner),
                    label: Text(tr('Scan QR code')),
                    onPressed: () => _paired(showQrScannerPage(context)),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// Pairs with a server by the address and the six digit code it displays.
/// Returns the server, or `null` if the player cancelled.
Future<PairedPeer?> showPairManuallyDialog(
  final BuildContext context, {
  final String? host,
  final int? port,
  final String? serverName,
  final EdnaTrust? trust,
}) => showDialog<PairedPeer>(
  context: context,
  builder: (final context) => _PairManuallyDialog(
    host: host,
    port: port,
    serverName: serverName,
    trust: trust ?? EdnaTrust(),
  ),
);

class _PairManuallyDialog extends StatefulWidget {
  const _PairManuallyDialog({
    this.host,
    this.port,
    this.serverName,
    required this.trust,
  });

  final EdnaTrust trust;

  final String? host;
  final int? port;

  /// Set for a server found in the network: its address is known then, only
  /// the code is missing.
  final String? serverName;

  @override
  State<_PairManuallyDialog> createState() => _PairManuallyDialogState();
}

class _PairManuallyDialogState extends State<_PairManuallyDialog> {
  late final TextEditingController _address = TextEditingController(
    text: widget.host == null
        ? ''
        : '${widget.host}:${widget.port ?? ednaPreferredPort}',
  );
  final TextEditingController _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _pair() async {
    final (host, port) = widget.host != null
        ? (widget.host!, widget.port ?? ednaPreferredPort)
        : _parseAddress(_address.text);
    final code = _code.text.replaceAll(RegExp(r'\s'), '');
    if (host.isEmpty || !RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = tr('Enter the address and the six digit code.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final server = await pairWithServer(
        trust: widget.trust,
        host: host,
        port: port,
        code: code,
      );
      if (mounted) Navigator.pop(context, server);
    } on PairingException catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.message;
        });
      }
    }
  }

  @override
  Widget build(final BuildContext context) => AlertDialog(
    title: Text(
      widget.serverName == null
          ? tr('Pair with a server')
          : tr('Pair with {server}', {'server': widget.serverName}),
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.host != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${tr('Enter the 6-digit code the server shows in its preferences '
              '(Paired Devices, Pair new device).')}\n'
              '${widget.host!.contains(':') ? '[${widget.host}]' : widget.host}'
              ':${widget.port ?? ednaPreferredPort}',
            ),
          )
        else
          TextField(
            controller: _address,
            enabled: !_busy,
            decoration: InputDecoration(
              labelText: tr('Server address'),
              hintText: tr('hostname, ip, hostname:port or [ipv6]:port'),
            ),
          ),
        TextField(
          controller: _code,
          enabled: !_busy,
          autofocus: widget.host != null,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: 6,
          onSubmitted: (_) => _busy ? null : _pair(),
          decoration: InputDecoration(labelText: tr('Pairing code')),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: Text(tr('Cancel')),
      ),
      FilledButton(onPressed: _busy ? null : _pair, child: Text(tr('Pair'))),
    ],
  );
}

(String, int) _parseAddress(final String input) {
  final value = input.trim();
  // `[2001:db8::1]:7500` or `[2001:db8::1]`
  final bracketed = RegExp(r'^\[([^\]]+)\](?::(\d+))?$').firstMatch(value);
  if (bracketed != null) {
    return (
      bracketed.group(1)!,
      int.tryParse(bracketed.group(2) ?? '') ?? ednaPreferredPort,
    );
  }
  final colon = value.lastIndexOf(':');
  final port = colon == -1 ? null : int.tryParse(value.substring(colon + 1));
  return port == null
      ? (value, ednaPreferredPort)
      : (value.substring(0, colon), port);
}

/// Scans the QR code of a server in pairing mode and pairs with it, returns the
/// server or `null` if the player went back.
Future<PairedPeer?> showQrScannerPage(final BuildContext context) =>
    Navigator.of(context).push<PairedPeer>(
      MaterialPageRoute(builder: (final context) => const _QrScannerPage()),
    );

class _QrScannerPage extends StatefulWidget {
  const _QrScannerPage();

  @override
  State<_QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<_QrScannerPage> {
  bool _busy = false;
  String? _error;

  Future<void> _onDetect(final BarcodeCapture capture) async {
    if (_busy) return;
    for (final barcode in capture.barcodes) {
      final url = PairingUrl.tryParse(barcode.rawValue ?? '');
      if (url == null) continue;
      setState(() {
        _busy = true;
        _error = null;
      });
      PairingException? failure;
      for (final host in url.hosts) {
        try {
          final server = await pairWithServer(
            trust: EdnaTrust(),
            host: host,
            port: url.port,
            code: url.code,
            expectedFingerprint: url.serverFingerprint,
          );
          if (mounted) Navigator.pop(context, server);
          return;
        } on PairingException catch (error) {
          failure = error;
        }
      }
      if (mounted) {
        setState(() {
          _busy = false;
          _error = failure?.message;
        });
      }
      return;
    }
  }

  @override
  Widget build(final BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('Scan the QR code of the server'))),
    body: Stack(
      children: [
        MobileScanner(onDetect: _onDetect),
        if (_busy) const Center(child: CircularProgressIndicator()),
        if (_error != null)
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              color: Theme.of(context).colorScheme.errorContainer,
              padding: const EdgeInsets.all(16),
              child: Text(_error!),
            ),
          ),
      ],
    ),
  );
}

enum LinkBadgeState { up, pending, down, idle }

/// A small coloured label telling how a connection to a counterpart is doing.
class LinkBadge extends StatelessWidget {
  const LinkBadge(this.state, this.label, {super.key});

  final LinkBadgeState state;
  final String label;

  @override
  Widget build(final BuildContext context) {
    final color = switch (state) {
      LinkBadgeState.up => EdnaTheme.ok,
      LinkBadgeState.pending => EdnaTheme.warn,
      LinkBadgeState.down => EdnaTheme.danger,
      LinkBadgeState.idle => Colors.grey,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (state == LinkBadgeState.pending)
          SizedBox(
            width: 10,
            height: 10,
            child: CircularProgressIndicator(strokeWidth: 2, color: color),
          )
        else
          Icon(Icons.circle, size: 10, color: color),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: color, fontSize: 12)),
      ],
    );
  }
}
