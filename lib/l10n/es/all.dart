import 'package:edna/l10n/es/debug.dart' show esDebug;
import 'package:edna/l10n/es/app.dart' show esApp;
import 'package:edna/l10n/es/intra.dart' show esIntra;
import 'package:edna/l10n/es/missions.dart' show esMissions;
import 'package:edna/l10n/es/commander.dart' show esCommander;
import 'package:edna/l10n/es/comms.dart' show esComms;
import 'package:edna/l10n/es/feed.dart' show esFeed;
import 'package:edna/l10n/es/eddn.dart' show esEddn;
import 'package:edna/l10n/es/edcas.dart' show esEdcas;
import 'package:edna/l10n/es/edastro.dart' show esEdastro;
import 'package:edna/l10n/es/earnings.dart' show esEarnings;
import 'package:edna/l10n/es/colonisation.dart' show esColonisation;
import 'package:edna/l10n/es/powerplay.dart' show esPowerplay;
import 'package:edna/l10n/es/emergency.dart' show esEmergency;
import 'package:edna/l10n/es/codex.dart' show esCodex;
import 'package:edna/l10n/es/survey.dart' show esSurvey;
import 'package:edna/l10n/es/edsm.dart' show esEdsm;
import 'package:edna/l10n/es/fleet.dart' show esFleet;
import 'package:edna/l10n/es/hostile.dart' show esHostile;
import 'package:edna/l10n/es/route_mining.dart' show esRouteMining;
import 'package:edna/l10n/es/navigation.dart' show esNavigation;
import 'package:edna/l10n/es/network.dart' show esNetwork;
import 'package:edna/l10n/es/settings.dart' show esSettings;
import 'package:edna/l10n/es/status.dart' show esStatus;

/// The Spanish texts of `tr`, keyed by their English original. Every part of
/// the app has a file of its own in this directory.
// Not const: the parts may share a text, the later one wins.
final Map<String, String> spanishStrings = {
  ...esCommon,
  ...esNavigation,
  ...esCommander,
  ...esApp,
  ...esNetwork,
  ...esSettings,
  ...esStatus,
  ...esIntra,
  ...esMissions,
  ...esComms,
  ...esFeed,
  ...esEdsm,
  ...esEddn,
  ...esEdcas,
  ...esEdastro,
  ...esFleet,
  ...esHostile,
  ...esRouteMining,
  ...esEarnings,
  ...esColonisation,
  ...esPowerplay,
  ...esEmergency,
  ...esCodex,
  ...esSurvey,
  ...esDebug,
};

const Map<String, String> esCommon = {'Cancel': 'Cancelar'};
