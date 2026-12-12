import 'dart:io' show InternetAddressType, NetworkInterface, Platform;

/// What E.D.N.A. learns of the machine it runs on: its environment variables
/// (where the home directory is, overrides of the journal directory, ...), its
/// name and its network interfaces.
///
/// Everything asks here rather than `Platform`, so that the tests can put a
/// machine of their own in its place (see `test/flutter_test_config.dart`):
/// no test reads the journal, the settings, the name or the addresses of the
/// machine it runs on.
abstract final class HostEnvironment {
  /// The environment variables.
  static Map<String, String> Function() variables = () => Platform.environment;

  /// The name of the machine on the network.
  static String Function() hostname = () => Platform.localHostname;

  /// The network interfaces with addresses of [type], loop-back left out.
  static Future<List<NetworkInterface>> Function(InternetAddressType type)
  networkInterfaces = (final type) =>
      NetworkInterface.list(type: type, includeLoopback: false);

  /// The environment variable [name], `null` if it is not set.
  static String? variable(final String name) => variables()[name];
}
