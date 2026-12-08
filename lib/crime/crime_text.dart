import 'package:edna/l10n/tr.dart';

/// The game's name of a crime in words; the common ones translated.
String crimeName(final String type) => switch (type.toLowerCase()) {
  'assault' => tr('Assault'),
  'murder' => tr('Murder'),
  'piracy' => tr('Piracy'),
  'interdiction' => tr('Interdiction'),
  'illegalcargo' => tr('Illegal cargo'),
  'disobeypolice' => tr('Disobeying the police'),
  'fireinnofirezone' => tr('Firing in a no-fire zone'),
  'fireinstation' => tr('Firing in a station'),
  'dumpingdangerous' => tr('Dumping dangerous cargo'),
  'dumpingnearstation' => tr('Dumping near a station'),
  'dockingmajorblockingairlock' ||
  'dockingminorblockingairlock' ||
  'dockingmajorblockinglandingpad' ||
  'dockingminorblockinglandingpad' => tr('Blocking a pad or the airlock'),
  'dockingminortresspass' || 'dockingmajortresspass' => tr('Trespassing'),
  'collidedatspeedinnofirezone' => tr('Collision at speed'),
  'recklessweaponsdischarge' => tr('Reckless weapons discharge'),
  'passengerwanted' => tr('Carrying a wanted passenger'),
  _ => type,
};
