import 'package:edna/l10n/tr.dart';

/// Whether the account an API key belongs to (at EDSM, at Inara) is the
/// commander of the journal.
///
/// Nothing about the player is shared with a service unless this is [match]:
/// a key of another commander would mix two commanders up there.
enum CommanderMatch {
  /// No key is configured.
  notConfigured,

  /// The journal has not named the commander yet.
  noCommander,

  /// The service is being asked.
  checking,

  /// The key belongs to the commander of the journal.
  match,

  /// The key belongs to another commander, or to none at all.
  mismatch,

  /// The account of the key names no commander to compare with.
  unverifiable,

  /// The service cannot be reached; asked again later.
  unavailable;

  /// Whether data may be shared with the service.
  bool get allowsSharing => this == match;

  /// What the player is told about this state; [service] names the service,
  /// [journal] the commander of the journal and [account] the one of the key.
  String describe(
    final String service, {
    final String? journal,
    final String? account,
  }) => switch (this) {
    notConfigured => tr('No API key configured.'),
    noCommander => tr('Waiting for the journal to name the commander.'),
    checking => tr('Checking the API key…'),
    match => tr('The key belongs to CMDR {name}.', {'name': journal}),
    mismatch =>
      account == null
          ? tr(
              'The key does not belong to CMDR {name}. Nothing is shared with '
              '{service}.',
              {'name': journal, 'service': service},
            )
          : tr(
              'The key belongs to CMDR {account}, the journal to CMDR {name}. '
              'Nothing is shared with {service}.',
              {'account': account, 'name': journal, 'service': service},
            ),
    unverifiable => tr(
      'No commander name is set in your {service} account, so E.D.N.A. '
      'cannot tell whether the key is yours. Set the name of your commander '
      'in the settings of your account at {service}. Until then nothing is '
      'shared with {service}.',
      {'service': service},
    ),
    unavailable => tr(
      '{service} cannot be reached to check the key. Nothing is shared until '
      'it can.',
      {'service': service},
    ),
  };
}

final _cmdr = RegExp(r'^cmdr\s+', caseSensitive: false);

/// [name] as the game shows it, without the `CMDR` some players type and some
/// journal events write before it.
String bareCommanderName(final String name) =>
    name.trim().replaceFirst(_cmdr, '');

/// The one spelling of [name] commanders are told apart by, and looked up
/// with: the game, EDSM and Inara do not care about case. Everything which
/// compares names, keeps something under one or asks a service about one goes
/// through here. What is shown, and what is uploaded for the player, keeps
/// the spelling of the journal.
String commanderKey(final String name) => bareCommanderName(name).toLowerCase();

/// Whether [a] and [b] name the same commander, see [commanderKey].
bool sameCommander(final String? a, final String? b) =>
    a != null &&
    b != null &&
    commanderKey(a) == commanderKey(b) &&
    commanderKey(a).isNotEmpty;
