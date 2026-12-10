import 'package:edna/emergency/emergency_services.dart' show EmergencyServiceId;
import 'package:edna/l10n/tr.dart';

/// An IRC server of a rescue group: where an IRC client of E.D.N.A. would
/// talk to them. Always TLS on 6697; logging in is SASL with the account of
/// their website, see [RescueNetwork].
final class RescueIrcServer {
  const RescueIrcServer(this.host, this.region);

  final String host;

  /// Where it stands, in English, translated with [tr].
  final String region;

  int get port => 6697;
  bool get tls => true;
}

/// How a commander is known to a rescue group, from the group's own docs:
///
/// * The Fuel Rats: an account at fuelrats.com, logged in by email. Nicknames
///   are registered there (Profile > Overview, after claiming a CMDR), never
///   with NickServ; IRC logs in by SASL with the nickname and the password of
///   the website, or by a client certificate (SASL EXTERNAL). See
///   <https://confluence.fuelrats.com/display/FRKB/IRC+FAQ>.
/// * The Hull Seals: an account at hullseals.space, whose IRC names are
///   registered at CMDR Management > IRC names; IRC logs in by SASL with the
///   name and password of the website. See
///   <https://hullseals.space/knowledge/books/irc>.
///
/// E.D.N.A. keeps the nickname and the server, never the password: the Hull
/// Seals ask never to hand it to anyone, and the settings E.D.N.A. keeps are
/// not encrypted. An IRC client asks for it when it connects.
final class RescueNetwork {
  const RescueNetwork({
    required this.service,
    required this.servers,
    required this.channel,
    required this.nicknamePage,
  });

  final EmergencyServiceId service;

  /// The first one is the default.
  final List<RescueIrcServer> servers;

  /// Where cases are worked.
  final String channel;

  /// Where the nicknames of the account are registered.
  final String nicknamePage;

  RescueIrcServer server(final String? host) =>
      servers.firstWhere((s) => s.host == host, orElse: () => servers.first);
}

const fuelRatsNetwork = RescueNetwork(
  service: EmergencyServiceId.fuelRats,
  servers: [
    RescueIrcServer('irc.fuelrats.com', 'Nearest'),
    RescueIrcServer('irc.eu.fuelrats.com', 'Europe'),
    RescueIrcServer('irc.us.fuelrats.com', 'North America'),
  ],
  channel: '#fuelrats',
  nicknamePage: 'https://fuelrats.com/profile/overview',
);

const hullSealsNetwork = RescueNetwork(
  service: EmergencyServiceId.hullSeals,
  servers: [RescueIrcServer('irc.hullseals.space', 'Worldwide')],
  channel: '#Repair-Requests',
  nicknamePage: 'https://hullseals.space/cmdr-management/irc-names/',
);

/// The most characters of a nickname: the Fuel Rats take nicknames shorter
/// than 30 characters (Account and Login FAQ of their knowledge base).
const maxNicknameLength = 29;

/// The nickname the Fuel Rats derive from a commander name: without a
/// leading "CMDR", spaces as `_`, nothing but letters, digits and
/// `|{}[]()_`, not starting with a digit, at most [maxNicknameLength]
/// characters. `null` if nothing is left of [cmdr].
String? fuelRatsNickname(final String cmdr) {
  var name = cmdr.trim().replaceFirst(
    RegExp(r'^cmdr\s+', caseSensitive: false),
    '',
  );
  name = _plain(name).replaceAll(RegExp(r'\s+'), '_');
  name = name.replaceAll(RegExp(r'[^A-Za-z0-9|{}\[\]()_]'), '');
  if (name.isEmpty) return null;
  if (RegExp('^[0-9]').hasMatch(name)) name = 'c_$name';
  return name.length > maxNicknameLength
      ? name.substring(0, maxNicknameLength)
      : name;
}

/// What is wrong with [nick] as a nickname at [network]; `null` if nothing.
String? nicknameProblem(final RescueNetwork network, final String nick) {
  if (nick.isEmpty) return null;
  if (nick.length > maxNicknameLength) return tr('At most 29 characters');
  final allowed = network.service == EmergencyServiceId.fuelRats
      ? RegExp(r'^[A-Za-z0-9|{}\[\]()_]+$')
      // The characters IRC allows in a nickname.
      : RegExp(r'^[A-Za-z\[\]\\`_^{|}][A-Za-z0-9\[\]\\`_^{|}-]*$');
  if (!allowed.hasMatch(nick)) {
    return network.service == EmergencyServiceId.fuelRats
        ? tr('Only letters, digits and | { } [ ] ( ) _')
        : tr('Only letters, digits and [ ] ` _ ^ { | } -, not first a digit');
  }
  return null;
}

/// [text] without accents: what IRC takes of a name.
String _plain(final String text) {
  const from = 'ÀÁÂÃÄÅàáâãäåÈÉÊËèéêëÌÍÎÏìíîïÒÓÔÕÖØòóôõöøÙÚÛÜùúûüÝýÿÑñÇç';
  const to = 'AAAAAAaaaaaaEEEEeeeeIIIIiiiiOOOOOOooooooUUUUuuuuYyyNnCc';
  final out = StringBuffer();
  for (final rune in text.runes) {
    final c = String.fromCharCode(rune);
    final i = from.indexOf(c);
    out.write(i < 0 ? c : to[i]);
  }
  return out.toString().replaceAll('ß', 'ss').replaceAll('.', '');
}
