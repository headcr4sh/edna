import 'package:edna/host_environment.dart' show HostEnvironment;
import 'dart:async';
import 'dart:io' show InternetAddressType, Platform, SocketException;

import 'package:bonsoir/bonsoir.dart';
import 'package:dbus/dbus.dart';
import 'package:edna/network/device_os.dart'
    show ednaOperatingSystem, normalizeOperatingSystem;
import 'package:edna/network/trust.dart' show EdnaTrust;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/version.dart' show ednaVersion;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel;

/// The mDNS service type advertised by E.D.N.A. server instances.
const String ednaServiceType = '_edna._tcp';

/// The TCP port that E.D.N.A. server instances try to bind first.
///
/// A well-known port makes it possible to connect manually (see
/// `Settings ▸ E.D.N.A. Server Selection ▸ Connect manually…`) in networks
/// where mDNS multicast is blocked, e.g. by guest-WLAN access point
/// isolation or by a VLAN between the gaming PC and the phone.
const int ednaPreferredPort = 7500;

/// The last port a server instance tries when the ones before it are taken,
/// e.g. by another E.D.N.A.: the redirect URI of the Frontier login is
/// registered for each of [ednaPreferredPort] to this one, see
/// `FrontierAuth.redirectUri`.
const int ednaLastPort = 7510;

/// The instance name that E.D.N.A. advertises via mDNS.
// Not the host name: that would tell everybody on the network who plays.
String ednaAdvertisedServiceName() => 'Elite Dangerous Navigation Assistant';

void _log(final String message) {
  if (kDebugMode) {
    debugPrint('[mdns] $message');
  }
}

/// Android 13+ only grants the Wi-Fi multicast lock that bonsoir acquires on
/// every discovery/broadcast start if the NEARBY_WIFI_DEVICES *runtime*
/// permission has been granted; without it, starting fails and discovery
/// finds nothing. Ask for it (no-op on other platforms / older Androids).
Future<void> _ensureNearbyWifiPermission() async {
  if (!Platform.isAndroid) {
    return;
  }
  try {
    final granted = await const MethodChannel(
      'com.cathive.edna/permissions',
    ).invokeMethod<bool>('requestNearbyWifiPermission');
    if (granted != true) {
      _log('Nearby-devices permission denied; mDNS may find nothing.');
    }
  } catch (e) {
    _log('Could not request the nearby-devices permission: $e');
  }
}

bool _looksLikeIpv4(final String host) =>
    host.contains('.') && !host.contains(':');

bool _isUnroutableIpv4(final String host) =>
    host.startsWith('127.') || host.startsWith('169.254.');

bool _isUnroutableIpv6(final String host) {
  final value = host.toLowerCase();
  return value == '::' ||
      value == '::1' ||
      value.startsWith('fe80') ||
      value.startsWith('0:0:0:0:0:');
}

/// Picks the most useful address out of the addresses a service has been seen
/// with.
///
/// Prefers a routable IPv4 address over IPv6: the E.D.N.A. WebSocket server
/// only listens on IPv4, and mDNS records frequently carry a temporary
/// global IPv6 address (or a link-local `fe80::` one) first, which the client
/// would then fail to connect to.
String? _bestHostFrom(
  final Iterable<String> addresses, {
  final String? hostname,
}) {
  final candidates = addresses.where((final a) => a.trim().isNotEmpty).toList();

  final routableV4 = candidates.where(
    (final a) => _looksLikeIpv4(a) && !_isUnroutableIpv4(a),
  );
  if (routableV4.isNotEmpty) {
    return routableV4.first;
  }

  final routableV6 = candidates.where(
    (final a) => !_looksLikeIpv4(a) && !_isUnroutableIpv6(a),
  );
  if (routableV6.isNotEmpty) {
    return routableV6.first;
  }

  if (candidates.isNotEmpty) {
    // Loop-back entries are still useful when server and client share a host.
    return candidates.first;
  }

  // Fall back to the mDNS host name (e.g. `battlebook.local`).
  final name = hostname?.trim();
  if (name == null || name.isEmpty) {
    return null;
  }
  return name.endsWith('.') ? name.substring(0, name.length - 1) : name;
}

/// The IPv4 and IPv6 addresses Avahi knows for the mDNS [hostname].
///
/// bonsoir resolves a service on Linux for one protocol only, so a server
/// would show either its IPv4 or its IPv6 address, depending on which record
/// came in first. Ask Avahi for the host's address of each family instead.
Future<List<String>> _avahiHostAddresses(final String hostname) async {
  final bus = DBusClient.system();
  try {
    final server = DBusRemoteObject(
      bus,
      name: 'org.freedesktop.Avahi',
      path: DBusObjectPath('/'),
    );
    final addresses = <String>[];
    for (final protocol in const [0, 1]) {
      // AVAHI_PROTO_INET, AVAHI_PROTO_INET6
      try {
        final reply = await server.callMethod(
          'org.freedesktop.Avahi.Server',
          'ResolveHostName',
          [
            const DBusInt32(-1), // any interface
            const DBusInt32(-1), // over any protocol
            DBusString(hostname),
            DBusInt32(protocol),
            const DBusUint32(0),
          ],
          replySignature: DBusSignature('iisisu'),
        );
        addresses.add((reply.returnValues[4] as DBusString).value);
      } on DBusMethodResponseException catch (e) {
        // No address of this family (Avahi times out), or no Avahi.
        _log('No ${protocol == 0 ? 'IPv4' : 'IPv6'} address for $hostname: $e');
      }
    }
    return addresses;
  } finally {
    await bus.close();
  }
}

/// A known E.D.N.A. server endpoint.
class MdnsService {
  /// The advertised instance name.
  final String name;

  /// The host to connect to: an IP address if one could be determined,
  /// otherwise the mDNS host name. Empty if the endpoint is not connectable.
  final String host;

  /// The TCP port of the E.D.N.A. WebSocket server.
  final int port;

  /// The mDNS (`*.local`) host name of the service, if the platform provided one.
  final String? hostname;

  /// All raw host addresses the platform reported for this service.
  final List<String> addresses;

  /// Whether the service record has been fully resolved.
  final bool resolved;

  /// The E.D.N.A. version the server announced, `null` for servers which do
  /// not announce one.
  final String? version;

  /// The application id of the server, `null` for servers which do not
  /// announce one.
  final String? serverId;

  /// The operating system the server announced (`os` in the TXT record),
  /// `null` for servers which do not announce one.
  final String? os;

  /// The name the player gave the server (`name` in the TXT record), `null`
  /// for servers which do not announce one.
  final String? deviceName;

  /// The TXT record as the server broadcasts it, e.g. `version`, `os`, `game`.
  final Map<String, String> attributes;

  /// How the server is shown: by its device name, else its instance name.
  String get displayName => deviceName ?? name;

  const MdnsService({
    required this.name,
    required this.host,
    required this.port,
    this.hostname,
    this.addresses = const <String>[],
    this.resolved = false,
    this.version,
    this.serverId,
    this.os,
    this.deviceName,
    this.attributes = const <String, String>{},
  });

  /// Whether [host] can actually be used to open a connection.
  bool get isConnectable => host.isNotEmpty;

  /// Every address the server may be reached at, the most useful first, see
  /// [_bestHostFrom]: a server with several network adapters (VPN, virtual
  /// machines, ...) announces addresses a client cannot reach. Link-local
  /// IPv6 addresses are left out, they need the client's interface.
  List<String> get connectableHosts {
    final all = {
      if (host.isNotEmpty) host,
      for (final a in addresses)
        if (a.trim().isNotEmpty && !a.toLowerCase().startsWith('fe80')) a,
    };
    int rank(final String a) => _looksLikeIpv4(a)
        ? (_isUnroutableIpv4(a) ? 3 : 0)
        : (_looksLikeIpv6(a) ? (_isUnroutableIpv6(a) ? 3 : 1) : 2);
    return all.toList()..sort((a, b) => rank(a).compareTo(rank(b)));
  }

  /// `host:port` representation, with IPv6 literals properly bracketed.
  String get endpoint {
    final h = _looksLikeIpv6(host) ? '[$host]' : host;
    return '$h:$port';
  }

  bool _looksLikeIpv6(final String value) => value.contains(':');

  MdnsService copyWith({
    final String? host,
    final String? hostname,
    final int? port,
    final List<String>? addresses,
    final bool? resolved,
    final String? version,
    final String? serverId,
    final String? os,
    final String? deviceName,
    final Map<String, String>? attributes,
  }) => MdnsService(
    name: name,
    host: host ?? this.host,
    port: port ?? this.port,
    hostname: hostname ?? this.hostname,
    addresses: addresses ?? this.addresses,
    resolved: resolved ?? this.resolved,
    version: version ?? this.version,
    serverId: serverId ?? this.serverId,
    os: os ?? this.os,
    deviceName: deviceName ?? this.deviceName,
    attributes: attributes ?? this.attributes,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MdnsService &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          host == other.host &&
          port == other.port &&
          hostname == other.hostname &&
          listEquals(addresses, other.addresses) &&
          resolved == other.resolved &&
          version == other.version &&
          serverId == other.serverId &&
          os == other.os &&
          deviceName == other.deviceName &&
          mapEquals(attributes, other.attributes);

  @override
  int get hashCode =>
      name.hashCode ^ host.hashCode ^ port.hashCode ^ hostname.hashCode;

  @override
  String toString() => 'MdnsService($name @ $endpoint)';
}

/// Discovers E.D.N.A. server instances on the local network and announces
/// this instance as a server, if applicable.
///
/// Announcing and discovering have *separate* lifecycles: stopping the local
/// WebSocket server must not tear down the ability to discover remote servers.
abstract class MdnsManager extends ChangeNotifier {
  static MdnsManager? _instance;

  static MdnsManager get instance => _instance ??= _BonsoirMdnsManager();

  /// Puts [value] in place of the manager of the system's mDNS responder.
  @visibleForTesting
  static set instance(final MdnsManager value) => _instance = value;

  static Future<void> initialize() async {
    await instance.startDiscovery();
  }

  static Future<MdnsManager> get({final int? port}) async {
    final manager = instance;
    await manager.startDiscovery();
    if (port != null) {
      await manager.startAnnouncing(port);
    }
    return manager;
  }

  /// All discovered endpoints that can be connected to.
  Set<MdnsService> get services;

  /// Discovered endpoints that have been announced but not resolved (yet).
  Set<MdnsService> get pendingServices;

  bool get isDiscovering;

  bool get isAnnouncing;

  int? get announcedPort;

  /// The last error encountered while discovering or announcing, if any.
  String? get lastError;

  Future<void> startDiscovery();

  Future<void> stopDiscovery();

  /// Drops all known endpoints and runs a fresh discovery round.
  Future<void> rescan();

  Future<void> startAnnouncing(final int port, {final bool force = false});

  Future<void> stopAnnouncing();

  /// Stops everything but keeps this manager usable.
  Future<void> stop();

  /// The IPv6 addresses of this host which other devices can reach it at:
  /// neither loop-back nor link-local (those need a zone to be usable).
  static Future<List<String>> localHostIpv6Addresses() async {
    try {
      final interfaces = await HostEnvironment.networkInterfaces(
        InternetAddressType.IPv6,
      );
      return <String>[
        for (final interface in interfaces)
          for (final address in interface.addresses)
            if (!_isUnroutableIpv6(address.address) &&
                !address.isLinkLocal &&
                !address.isLoopback)
              address.address.split('%').first,
      ];
    } on Object catch (e) {
      _log('Could not enumerate local IPv6 addresses: $e');
      return const <String>[];
    }
  }

  /// All routable, non-loop-back IPv4 addresses of this host.
  static Future<List<String>> localHostAddresses() async {
    try {
      final interfaces = await HostEnvironment.networkInterfaces(
        InternetAddressType.IPv4,
      );
      return <String>[
        for (final interface in interfaces)
          for (final address in interface.addresses)
            if (!_isUnroutableIpv4(address.address)) address.address,
      ];
    } on SocketException catch (e) {
      _log('Could not enumerate local interfaces: $e');
      return const <String>[];
    } catch (e) {
      _log('Could not enumerate local interfaces: $e');
      return const <String>[];
    }
  }
}

class _BonsoirMdnsManager extends MdnsManager {
  final Map<String, MdnsService> _entries = <String, MdnsService>{};
  final Set<String> _resolveAttempts = <String>{};

  /// Entries whose service was reported lost, until a resolve confirms them.
  final Map<String, Timer> _lost = <String, Timer>{};

  /// How long a lost service has to answer a new resolve before it goes.
  static const Duration _lostGrace = Duration(seconds: 10);

  BonsoirDiscovery? _discovery;
  StreamSubscription<BonsoirDiscoveryEvent>? _discoverySubscription;
  bool _discovering = false;

  BonsoirBroadcast? _broadcast;
  int? _announcedPort;
  Timer? _announcementWatchdog;
  DateTime _lastSeenOwnAnnouncement = DateTime.now();

  String? _lastError;
  bool _notified = false;

  _BonsoirMdnsManager();

  @override
  Set<MdnsService> get services => _entries.values
      .where((final s) => s.isConnectable)
      .toList()
      .sortedByName()
      .toSet();

  @override
  Set<MdnsService> get pendingServices => _entries.values
      .where((final s) => !s.isConnectable)
      .toList()
      .sortedByName()
      .toSet();

  @override
  bool get isDiscovering => _discovering;

  @override
  bool get isAnnouncing => _broadcast != null;

  @override
  int? get announcedPort => _announcedPort;

  @override
  String? get lastError => _lastError;

  void _notify() {
    if (_notified) {
      return;
    }
    _notified = true;
    // Coalesce bursts of discovery events into a single rebuild.
    scheduleMicrotask(() {
      _notified = false;
      notifyListeners();
    });
  }

  // ---------------------------------------------------------------- discovery

  @override
  Future<void> startDiscovery() async {
    if (_discovering && _discovery != null) {
      return;
    }
    await _teardownDiscovery();
    await _ensureNearbyWifiPermission();

    final discovery = BonsoirDiscovery(type: ednaServiceType);
    try {
      await discovery.initialize();
      _discovery = discovery;
      _discoverySubscription = discovery.eventStream?.listen(
        _onDiscoveryEvent,
        onError: (final Object error, final StackTrace stack) {
          _lastError = 'mDNS discovery error: $error';
          _log(_lastError!);
          _notify();
        },
      );
      await discovery.start();
      _discovering = true;
      _lastError = null;
      _log('Started discovering `$ednaServiceType` services.');
    } catch (e) {
      _lastError = 'Could not start network discovery: $e';
      _log(_lastError!);
      await _teardownDiscovery();
    }
    _notify();
  }

  Future<void> _teardownDiscovery() async {
    _discovering = false;
    for (final timer in _lost.values) {
      timer.cancel();
    }
    _lost.clear();
    final subscription = _discoverySubscription;
    final discovery = _discovery;
    _discoverySubscription = null;
    _discovery = null;
    await subscription?.cancel();
    try {
      await discovery?.stop();
    } catch (e) {
      _log('Error while stopping discovery: $e');
    }
  }

  @override
  Future<void> stopDiscovery() async {
    await _teardownDiscovery();
    _notify();
  }

  @override
  Future<void> rescan() async {
    _entries.clear();
    _resolveAttempts.clear();
    _notify();
    await _teardownDiscovery();
    await startDiscovery();
  }

  void _onDiscoveryEvent(final BonsoirDiscoveryEvent event) {
    if (event is BonsoirDiscoveryServiceFoundEvent) {
      final service = event.service;
      _log('Found `${service.name}` (${service.type}).');
      _register(service, resolved: false);
      _resolve(service);
    } else if (event is BonsoirDiscoveryServiceResolvedEvent) {
      _log(
        'Resolved `${event.service.name}` '
        '${event.service.hostAddresses} ${event.service.hostname ?? ''}',
      );
      _register(event.service, resolved: true);
      _resolveAddresses(event.service);
    } else if (event is BonsoirDiscoveryServiceUpdatedEvent) {
      // Some platforms deliver addresses/TXT data *after* the initial
      // resolution through this event instead.
      _register(event.service, resolved: true);
    } else if (event is BonsoirDiscoveryServiceLostEvent) {
      _onLost(event.service);
    } else if (event is BonsoirDiscoveryServiceResolveFailedEvent) {
      _log(
        'Could not resolve `${event.service?.name ?? '?'}`; '
        'falling back to the advertised host name.',
      );
      final service = event.service;
      if (service != null) {
        _register(service, resolved: false);
      }
    } else if (event is BonsoirDiscoveryStoppedEvent) {
      _discovering = false;
      _notify();
    } else if (event is BonsoirDiscoveryStartedEvent) {
      _discovering = true;
      _notify();
    }
  }

  /// The responder withdraws a service once per interface and protocol:
  /// losing its IPv6 record says nothing about the IPv4 one. Forget the
  /// addresses and resolve again; whatever still answers keeps the entry,
  /// otherwise it goes after [_lostGrace].
  void _onLost(final BonsoirService service) {
    final name = service.name;
    final existing = _entries[name];
    if (existing == null) return;
    // Not notified: nothing to show until the resolve answers or times out.
    _entries[name] = existing.copyWith(addresses: const <String>[]);
    _lost[name]?.cancel();
    _lost[name] = Timer(_lostGrace, () {
      _lost.remove(name);
      if (_entries.remove(name) != null) {
        _resolveAttempts.remove(name);
        _log('Lost `$name`.');
        _notify();
      }
    });
    _resolveAttempts.remove(name);
    _resolve(service);
  }

  /// Adds the host addresses bonsoir leaves out (see [_avahiHostAddresses]).
  void _resolveAddresses(final BonsoirService service) {
    final hostname = service.hostname;
    if (!Platform.isLinux || hostname == null || hostname.isEmpty) return;
    unawaited(() async {
      try {
        final addresses = await _avahiHostAddresses(hostname);
        final known = _entries[service.name]?.addresses;
        if (known != null && addresses.any((final a) => !known.contains(a))) {
          _register(service.copyWith(hostAddresses: addresses), resolved: true);
        }
      } catch (e) {
        _log('Could not look up the addresses of $hostname: $e');
      }
    }());
  }

  void _resolve(final BonsoirService service) {
    if (!_resolveAttempts.add(service.name)) {
      return;
    }
    final resolver = _discovery?.serviceResolver;
    if (resolver == null) {
      return;
    }
    unawaited(() async {
      try {
        await service.resolve(resolver);
      } catch (e) {
        // Resolution is best-effort; the mDNS host name may still work.
        _log('Resolving `${service.name}` failed: $e');
      }
    }());
  }

  /// Whether [service] is this instance's own announcement: by its id, which
  /// survives the responder renaming it (`... #2`) when another server on the
  /// network announces under the same name; by name for announcements
  /// without id.
  bool _isOwn(final BonsoirService service) {
    return _isOwnAnnouncement(service.name, service.port, _idOf(service));
  }

  /// Whether the discovered [entry] is this instance's own announcement.
  bool _isOwnEntry(final MdnsService entry) =>
      _isOwnAnnouncement(entry.name, entry.port, entry.serverId);

  bool _isOwnAnnouncement(final String name, final int port, final String? id) {
    if (port != _announcedPort) return false;
    final own = EdnaTrust().isInitialized ? EdnaTrust().identity.id : null;
    if (own != null && id != null) return id == own;
    return name == ednaAdvertisedServiceName();
  }

  static String? _nameOf(final BonsoirService service) {
    final name = service.attributes['name']?.trim();
    return name == null || name.isEmpty ? null : name;
  }

  /// The device name for the TXT record: a TXT entry holds 255 bytes at most.
  static String _announcedName() {
    if (!EdnaTrust().isInitialized) return '';
    final name = EdnaTrust().deviceName;
    return name.length > 60 ? name.substring(0, 60) : name;
  }

  static String? _idOf(final BonsoirService service) {
    final id = service.attributes['id'];
    return id == null || id.isEmpty ? null : id;
  }

  bool _register(final BonsoirService service, {required final bool resolved}) {
    if (_isOwn(service)) _lastSeenOwnAnnouncement = DateTime.now();
    var existing = _entries[service.name];
    // Another server under a name one had before - it went without saying
    // goodbye - is another server: nothing of the old one carries over.
    final id = _idOf(service);
    if (existing != null &&
        id != null &&
        existing.serverId != null &&
        existing.serverId != id) {
      _entries.remove(service.name);
      existing = null;
    }
    // The responder reports one instance of a service per interface, and `lo`
    // is an interface: the same server is also seen with 127.0.0.1 only. Keep
    // every address seen for a name since it was last lost and advertise the
    // best of them, or a loop-back record overwrites the routable address and
    // a client on another host ends up connecting to itself.
    final addresses = <String>{
      ...?existing?.addresses,
      ...service.hostAddresses,
    }.toList();
    if (service.hostAddresses.isNotEmpty) _lost.remove(service.name)?.cancel();
    final host = _bestHostFrom(addresses, hostname: service.hostname);

    if (existing == null) {
      _entries[service.name] = MdnsService(
        name: service.name,
        host: host ?? '',
        port: service.port,
        hostname: service.hostname,
        addresses: List<String>.unmodifiable(addresses),
        resolved: resolved,
        version: service.attributes['version'],
        serverId: _idOf(service),
        os: normalizeOperatingSystem(service.attributes['os']),
        deviceName: _nameOf(service),
        attributes: Map<String, String>.unmodifiable(service.attributes),
      );
      _notify();
      return true;
    }

    final updated = existing.copyWith(
      host: host == null || host.isEmpty ? existing.host : host,
      hostname: service.hostname,
      port: service.port,
      addresses: List<String>.unmodifiable(addresses),
      resolved: resolved,
      version: service.attributes['version'],
      serverId: _idOf(service),
      os: normalizeOperatingSystem(service.attributes['os']),
      deviceName: _nameOf(service),
      // A record found but not resolved yet may come without its TXT data.
      attributes: service.attributes.isEmpty
          ? null
          : Map<String, String>.unmodifiable(service.attributes),
    );
    if (updated == existing) {
      return false;
    }
    _entries[service.name] = updated;
    _notify();
    return true;
  }

  // ----------------------------------------------------------------- announce

  @override
  Future<void> startAnnouncing(
    final int port, {
    final bool force = false,
  }) async {
    if (!force && _broadcast != null && _announcedPort == port) {
      return;
    }
    await stopAnnouncing();
    await _ensureNearbyWifiPermission();

    final service = BonsoirService(
      name: ednaAdvertisedServiceName(),
      type: ednaServiceType,
      port: port,
      // No hostAddresses on purpose: on Linux bonsoir puts the first entry
      // into Avahi's host (FQDN) field, which rejects IP literals.
      // An empty host lets the mDNS responder announce this machine itself.
      // Bonsoir requires a non-empty TXT record; some mDNS responders ignore
      // services without one.
      attributes: <String, String>{
        'lib': 'bonsoir',
        'app': 'edna',
        // The version of this server, see `ednaVersion`.
        'version': ednaVersion,
        // Which server this is, so that clients recognize the servers they
        // are paired with whatever address those have now.
        'id': EdnaTrust().isInitialized ? EdnaTrust().identity.id : '',
        // The operating system of this server, see `ednaOperatingSystem`.
        'os': ednaOperatingSystem(),
        // What the player calls this device: all servers announce the same
        // instance name, and this is how clients tell them apart.
        'name': _announcedName(),
        // The version of Elite Dangerous, only while the game is running.
        if (SessionStorage().gameVersion.value case final String game
            when game.isNotEmpty)
          'game': game,
      },
    );

    try {
      final broadcast = BonsoirBroadcast(service: service);
      await broadcast.initialize();
      await broadcast.start();
      _broadcast = broadcast;
      _announcedPort = port;
      _lastError = null;
      _log('Announcing `${service.name}` as `$ednaServiceType` on port $port.');
      _watchOwnAnnouncement();
      _watchGameVersion(port);
    } catch (e) {
      _lastError = 'Could not announce this instance on port $port: $e';
      _log(_lastError!);
    }
    _notify();
  }

  String? _announcedGame;

  /// The TXT record is fixed once announced, so announce again when the game
  /// starts, stops or changes its version, and when the device is renamed.
  void _watchGameVersion(final int port) {
    final notifier = SessionStorage().gameVersion;
    final trust = EdnaTrust();
    _announcedGame = notifier.value;
    final announcedName = _announcedName();
    void onChange() {
      if (_broadcast == null || _announcedPort != port) {
        notifier.removeListener(onChange);
        trust.removeListener(onChange);
        return;
      }
      if (notifier.value == _announcedGame &&
          _announcedName() == announcedName) {
        return;
      }
      notifier.removeListener(onChange);
      trust.removeListener(onChange);
      unawaited(startAnnouncing(port, force: true));
    }

    notifier.addListener(onChange);
    // And when the player renames this device.
    trust.addListener(onChange);
  }

  /// How long our own browser may stop seeing our own announcement before the
  /// announcement is considered gone.
  static const announcementGracePeriod = Duration(seconds: 30);

  /// The responder may drop our entry group at any time without telling us.
  /// Avahi does that every single time it restarts (it restarts whenever its
  /// configuration or the files in /etc/avahi/services change), and while the
  /// services it reads from those files come back on their own, ours does not.
  ///
  /// Our own browser sees our own announcement as long as both halves are
  /// alive, so use it as a canary and rebuild both halves once the canary has
  /// been quiet for [announcementGracePeriod].
  ///
  /// The canary is recognized by the id in its TXT record, so a server the
  /// responder renamed (`... #2`, because another one on the network
  /// announces under the same name) still finds its own.
  void _watchOwnAnnouncement() {
    _announcementWatchdog?.cancel();
    _lastSeenOwnAnnouncement = DateTime.now();
    _announcementWatchdog = Timer.periodic(const Duration(seconds: 10), (
      final _,
    ) {
      final port = _announcedPort;
      if (port == null || _broadcast == null) {
        return;
      }
      // A steady announcement sends no events: it is seen as long as the
      // browser still lists it.
      if (_entries.values.any(
        (final s) => _isOwnEntry(s) && !_lost.containsKey(s.name),
      )) {
        _lastSeenOwnAnnouncement = DateTime.now();
      }
      if (DateTime.now().difference(_lastSeenOwnAnnouncement) <
          announcementGracePeriod) {
        return;
      }
      _log('Own announcement went missing, announcing it again on port $port.');
      // Re-arm first, so that a responder which is not up yet is retried at
      // the same pace instead of on every tick.
      _lastSeenOwnAnnouncement = DateTime.now();
      unawaited(() async {
        // The entry group this broadcast points at may well be the thing
        // that is gone; stopping it then fails, which stopAnnouncing ignores.
        await startAnnouncing(port, force: true);
        // The browser may be the dead half, and a fresh one also re-announces
        // our presence to everybody on the network.
        await rescan();
      }());
    });
  }

  @override
  Future<void> stopAnnouncing() async {
    final broadcast = _broadcast;
    _broadcast = null;
    _announcedPort = null;
    _announcementWatchdog?.cancel();
    _announcementWatchdog = null;
    if (broadcast == null) {
      return;
    }
    try {
      await broadcast.stop();
      _log('Stopped announcing this instance.');
    } catch (e) {
      _log('Error while stopping announcement: $e');
    }
    _notify();
  }

  @override
  Future<void> stop() async {
    await stopAnnouncing();
    await stopDiscovery();
    _entries.clear();
    _resolveAttempts.clear();
    _notify();
  }
}

extension on List<MdnsService> {
  List<MdnsService> sortedByName() {
    final copy = <MdnsService>[...this]
      ..sort((final a, final b) {
        final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        return byName != 0 ? byName : a.endpoint.compareTo(b.endpoint);
      });
    return copy;
  }
}
