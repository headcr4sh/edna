import 'package:edna/l10n/de/debug.dart' show deDebug;
import 'package:edna/l10n/de/app.dart' show deApp;
import 'package:edna/l10n/de/intra.dart' show deIntra;
import 'package:edna/l10n/de/missions.dart' show deMissions;
import 'package:edna/l10n/de/commander.dart' show deCommander;
import 'package:edna/l10n/de/comms.dart' show deComms;
import 'package:edna/l10n/de/feed.dart' show deFeed;
import 'package:edna/l10n/de/eddn.dart' show deEddn;
import 'package:edna/l10n/de/edcas.dart' show deEdcas;
import 'package:edna/l10n/de/edastro.dart' show deEdastro;
import 'package:edna/l10n/de/earnings.dart' show deEarnings;
import 'package:edna/l10n/de/colonisation.dart' show deColonisation;
import 'package:edna/l10n/de/powerplay.dart' show dePowerplay;
import 'package:edna/l10n/de/emergency.dart' show deEmergency;
import 'package:edna/l10n/de/codex.dart' show deCodex;
import 'package:edna/l10n/de/survey.dart' show deSurvey;
import 'package:edna/l10n/de/edsm.dart' show deEdsm;
import 'package:edna/l10n/de/fleet.dart' show deFleet;
import 'package:edna/l10n/de/hostile.dart' show deHostile;
import 'package:edna/l10n/de/route_mining.dart' show deRouteMining;
import 'package:edna/l10n/de/navigation.dart' show deNavigation;
import 'package:edna/l10n/de/network.dart' show deNetwork;
import 'package:edna/l10n/de/settings.dart' show deSettings;
import 'package:edna/l10n/de/status.dart' show deStatus;

/// The German texts of `tr`, keyed by their English original. Every part of the
/// app has a file of its own in this directory.
// Not const: the parts may share a text, the later one wins.
final Map<String, String> germanStrings = {
  ...deCommon,
  ...deNavigation,
  ...deCommander,
  ...deApp,
  ...deNetwork,
  ...deSettings,
  ...deStatus,
  ...deIntra,
  ...deMissions,
  ...deComms,
  ...deFeed,
  ...deEdsm,
  ...deEddn,
  ...deEdcas,
  ...deEdastro,
  ...deFleet,
  ...deHostile,
  ...deRouteMining,
  ...deEarnings,
  ...deColonisation,
  ...dePowerplay,
  ...deEmergency,
  ...deCodex,
  ...deSurvey,
  ...deDebug,
};

const Map<String, String> deCommon = {'Cancel': 'Abbrechen'};
