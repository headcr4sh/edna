import 'package:edna/network/network.dart' show MdnsManager, MdnsService;

/// An mDNS manager which finds what a test tells it to and announces
/// nothing: no test talks to the mDNS responder of the machine it runs on.
class FakeMdns extends MdnsManager {
  Set<MdnsService> found = {};
  Set<MdnsService> pending = {};
  int rescans = 0;

  void update() => notifyListeners();

  @override
  Set<MdnsService> get services => found;
  @override
  Set<MdnsService> get pendingServices => pending;
  @override
  bool get isDiscovering => true;
  @override
  bool get isAnnouncing => true;
  @override
  int? get announcedPort => 7500;
  @override
  String? get lastError => null;
  @override
  Future<void> startDiscovery() async {}
  @override
  Future<void> stopDiscovery() async {}
  @override
  Future<void> rescan() async => rescans++;
  @override
  Future<void> startAnnouncing(int port, {bool force = false}) async {}
  @override
  Future<void> stopAnnouncing() async {}
  @override
  Future<void> stop() async {}
}
