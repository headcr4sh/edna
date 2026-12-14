import 'package:edna/l10n/it/debug.dart' show itDebug;
import 'package:edna/l10n/it/app.dart' show itApp;
import 'package:edna/l10n/it/intra.dart' show itIntra;
import 'package:edna/l10n/it/missions.dart' show itMissions;
import 'package:edna/l10n/it/commander.dart' show itCommander;
import 'package:edna/l10n/it/comms.dart' show itComms;
import 'package:edna/l10n/it/feed.dart' show itFeed;
import 'package:edna/l10n/it/eddn.dart' show itEddn;
import 'package:edna/l10n/it/edcas.dart' show itEdcas;
import 'package:edna/l10n/it/edastro.dart' show itEdastro;
import 'package:edna/l10n/it/earnings.dart' show itEarnings;
import 'package:edna/l10n/it/colonisation.dart' show itColonisation;
import 'package:edna/l10n/it/powerplay.dart' show itPowerplay;
import 'package:edna/l10n/it/emergency.dart' show itEmergency;
import 'package:edna/l10n/it/codex.dart' show itCodex;
import 'package:edna/l10n/it/survey.dart' show itSurvey;
import 'package:edna/l10n/it/edsm.dart' show itEdsm;
import 'package:edna/l10n/it/fleet.dart' show itFleet;
import 'package:edna/l10n/it/hostile.dart' show itHostile;
import 'package:edna/l10n/it/route_mining.dart' show itRouteMining;
import 'package:edna/l10n/it/navigation.dart' show itNavigation;
import 'package:edna/l10n/it/network.dart' show itNetwork;
import 'package:edna/l10n/it/settings.dart' show itSettings;
import 'package:edna/l10n/it/status.dart' show itStatus;

/// The Italian texts of `tr`, keyed by their English original. Every part of
/// the app has a file of its own in this directory.
// Not const: the parts may share a text, the later one wins.
final Map<String, String> italianStrings = {
  ...itCommon,
  ...itNavigation,
  ...itCommander,
  ...itApp,
  ...itNetwork,
  ...itSettings,
  ...itStatus,
  ...itIntra,
  ...itMissions,
  ...itComms,
  ...itFeed,
  ...itEdsm,
  ...itEddn,
  ...itEdcas,
  ...itEdastro,
  ...itFleet,
  ...itHostile,
  ...itRouteMining,
  ...itEarnings,
  ...itColonisation,
  ...itPowerplay,
  ...itEmergency,
  ...itCodex,
  ...itSurvey,
  ...itDebug,
};

const Map<String, String> itCommon = {'Cancel': 'Annulla'};
