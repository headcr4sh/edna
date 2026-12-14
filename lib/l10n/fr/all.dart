import 'package:edna/l10n/fr/debug.dart' show frDebug;
import 'package:edna/l10n/fr/app.dart' show frApp;
import 'package:edna/l10n/fr/intra.dart' show frIntra;
import 'package:edna/l10n/fr/missions.dart' show frMissions;
import 'package:edna/l10n/fr/commander.dart' show frCommander;
import 'package:edna/l10n/fr/comms.dart' show frComms;
import 'package:edna/l10n/fr/feed.dart' show frFeed;
import 'package:edna/l10n/fr/eddn.dart' show frEddn;
import 'package:edna/l10n/fr/edcas.dart' show frEdcas;
import 'package:edna/l10n/fr/edastro.dart' show frEdastro;
import 'package:edna/l10n/fr/earnings.dart' show frEarnings;
import 'package:edna/l10n/fr/colonisation.dart' show frColonisation;
import 'package:edna/l10n/fr/powerplay.dart' show frPowerplay;
import 'package:edna/l10n/fr/emergency.dart' show frEmergency;
import 'package:edna/l10n/fr/codex.dart' show frCodex;
import 'package:edna/l10n/fr/survey.dart' show frSurvey;
import 'package:edna/l10n/fr/edsm.dart' show frEdsm;
import 'package:edna/l10n/fr/fleet.dart' show frFleet;
import 'package:edna/l10n/fr/hostile.dart' show frHostile;
import 'package:edna/l10n/fr/route_mining.dart' show frRouteMining;
import 'package:edna/l10n/fr/navigation.dart' show frNavigation;
import 'package:edna/l10n/fr/network.dart' show frNetwork;
import 'package:edna/l10n/fr/settings.dart' show frSettings;
import 'package:edna/l10n/fr/status.dart' show frStatus;

/// The French texts of `tr`, keyed by their English original. Every part of the
/// app has a file of its own in this directory.
// Not const: the parts may share a text, the later one wins.
final Map<String, String> frenchStrings = {
  ...frCommon,
  ...frNavigation,
  ...frCommander,
  ...frApp,
  ...frNetwork,
  ...frSettings,
  ...frStatus,
  ...frIntra,
  ...frMissions,
  ...frComms,
  ...frFeed,
  ...frEdsm,
  ...frEddn,
  ...frEdcas,
  ...frEdastro,
  ...frFleet,
  ...frHostile,
  ...frRouteMining,
  ...frEarnings,
  ...frColonisation,
  ...frPowerplay,
  ...frEmergency,
  ...frCodex,
  ...frSurvey,
  ...frDebug,
};

const Map<String, String> frCommon = {'Cancel': 'Annuler'};
