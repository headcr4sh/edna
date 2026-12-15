import 'dart:async';
import 'dart:io'
    show
        Directory,
        HttpClient,
        HttpOverrides,
        InternetAddress,
        IOOverrides,
        SecurityContext,
        pid;

import 'package:edna/edsm/edsm_api.dart' show EdsmCache;
import 'package:edna/edsm/edsm_client.dart' show edsmLimiter, edsmNearbyLimiter;
import 'package:edna/host_environment.dart' show HostEnvironment;
import 'package:edna/inara/inara_api.dart' show inaraLimiter;
import 'package:edna/network/mdns_manager.dart' show MdnsManager;
import 'package:edna/network/response_cache.dart' show mobileDataDirectory;
import 'package:edna/network/web_client.dart' show WebClientAssets;
import 'package:edna/network/websocket_server.dart' show WebsocketServer;
import 'package:edna/secrets/secrets.dart' show Secrets;
import 'package:edna/theme/hud_fx.dart' show HudFx;
import 'package:flutter_test/flutter_test.dart' show setUp, tearDownAll;

import 'mock_preferences.dart' show mockPreferences;
import 'network/fake_mdns.dart' show FakeMdns;
import 'secrets/memory_secret_store.dart' show MemorySecretStore;

/// Runs before the tests of every file and keeps them to the project folder:
/// no test reads or writes anything of the machine it runs on - not the
/// journal of the game, not the files of E.D.N.A., not the credential store,
/// the name, the addresses or the mDNS responder of the machine - and none
/// talks to anything on the network but itself.
///
/// * Temporary files go to `.dart_tool/test_tmp/`, see [_ProjectTemp].
/// * The machine is one of the test run's, see `HostEnvironment`: its home
///   directory is an empty temporary one, so there is no journal and no
///   installation of the game to be found; it has no network interfaces.
/// * Preferences and secrets are kept in memory, see `mockPreferences`.
/// * Servers listen at a free port of the loop-back interface alone; requests to anything
///   else fail, see [_LoopbackOnly].
Future<void> testExecutable(final FutureOr<void> Function() testMain) async {
  final temp = Directory('.dart_tool/test_tmp/$pid')
    ..createSync(recursive: true);
  IOOverrides.global = _ProjectTemp(temp.absolute);
  HttpOverrides.global = _LoopbackOnly();
  final dir = Directory.systemTemp.createTempSync('edna_test_data');
  mobileDataDirectory = dir.path;
  final home = Directory.systemTemp.createTempSync('edna_test_home').path;
  HostEnvironment.variables = () => {'HOME': home, 'USERPROFILE': home};
  HostEnvironment.hostname = () => 'edna-test-host';
  HostEnvironment.networkInterfaces = (_) async => const [];
  MdnsManager.instance = FakeMdns();
  WebsocketServer.bindAddress = InternetAddress.loopbackIPv4;
  // Not port 7500, which an E.D.N.A. running on the machine holds: each
  // server of a test takes a free one.
  WebsocketServer.listenPort = 0;
  WebClientAssets.places = () => const [];
  // Tests talk to fakes of EDSM: no pause between requests, and no 429 of
  // one test holds up the next.
  edsmLimiter.minGap = Duration.zero;
  edsmNearbyLimiter.minGap = Duration.zero;
  // The HUD breathes forever: tests waiting for the screen to settle would
  // wait for ever.
  HudFx.still = true;
  setUp(edsmLimiter.reset);
  setUp(edsmNearbyLimiter.reset);
  // What EDSM said in one test - whose a key is, a refusal - is no answer
  // in the next.
  setUp(() => EdsmCache().clear());
  // Likewise for Inara: no gap, and no pause one test leaves for the next.
  inaraLimiter.minGap = Duration.zero;
  setUp(inaraLimiter.reset);
  // Never the credential store of the player: each test has one of its own,
  // empty, in memory.
  Secrets.instance = Secrets(store: MemorySecretStore());
  setUp(() => Secrets.instance = Secrets(store: MemorySecretStore()));
  // Nor the preferences of the player: each test has its own, in memory.
  mockPreferences();
  setUp(mockPreferences);
  // The tests run after [testMain] declared them.
  tearDownAll(() {
    try {
      temp.deleteSync(recursive: true);
    } on Object {
      // Still open somewhere; `flutter clean` takes it.
    }
  });
  await testMain();
}

/// Puts the temporary directory into the project folder.
final class _ProjectTemp extends IOOverrides {
  _ProjectTemp(this.temp);

  final Directory temp;

  @override
  Directory getSystemTempDirectory() => temp;
}

/// Lets requests reach the loop-back interface alone: anything else is sent
/// to a port of it nothing listens at, and fails.
class _LoopbackOnly extends HttpOverrides {
  @override
  HttpClient createHttpClient(final SecurityContext? context) =>
      super.createHttpClient(context)
        ..findProxy = (final url) =>
            _isLoopback(url.host) ? 'DIRECT' : 'PROXY 127.0.0.1:9';

  static bool _isLoopback(final String host) =>
      host == 'localhost' ||
      (InternetAddress.tryParse(host)?.isLoopback ?? false);
}
